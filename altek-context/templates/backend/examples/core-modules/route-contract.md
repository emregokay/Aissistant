# Core module: the route contract, checked at boot

Canonical for: `#core/security/endpoint-coverage` (one walk over a built app's routes, the contract, the refusal), the `src/main.ts` that runs it, and the `check:endpoint-coverage` script. Rules: [backend/routing-and-validation.md](backend/routing-and-validation.md) §Fail-closed boot check; this is the code.

The call in `src/main.ts` is the point of this doc. A contract that only `openapi:export` reads refuses a route at export and serves it in production.

## `src/core/security/endpoint-coverage.ts`

```ts
import { RequestMethod } from "@nestjs/common";
import { METHOD_METADATA, PATH_METADATA } from "@nestjs/common/constants.js";
import { MetadataScanner, ModulesContainer } from "@nestjs/core";
import type { NestFastifyApplication } from "@nestjs/platform-fastify";
import type { FastifyInstance } from "fastify";
<!-- IF:auth.rbac -->
import { PERMS } from "#constants/permissions.js";
<!-- IF:auth.admin_surface -->
<!-- IF:not auth.step_up_levels -->
import { DANGEROUS_PERMS, type PermKey } from "#constants/permissions.js";
<!-- /IF -->
<!-- /IF -->
<!-- /IF -->
import { RESPONSE_SCHEMA, type ResponseSchemaMeta } from "#core/http/returns.decorator.js";
import { logger } from "#core/logging/index.js";
<!-- IF:not auth.step_up_levels -->
import { REQUIRE_REAUTH } from "./decorators.js";
<!-- /IF -->
import { AUTHENTICATED, IS_PUBLIC, RATE_LIMIT, REQUIRE_PERMISSION } from "./decorators.js";
import { API_GUARD_CHAIN } from "./guard-chain.js";

export const API_PREFIX = "{{API_BASE}}{{API_VERSION_PREFIX}}";
export const UNPREFIXED = ["health", "ready", "metrics"] as const;   // the probes stay outside the prefix

export interface HandlerRoute {
  label: string;
  controller: string;
  handler: string;
  methods: string[];                                                 // "*" for @All()
  urls: string[];
  prefixed: boolean;
  markers: ("public" | "authenticated" | "permission")[];
  permission: unknown;
  reauth: boolean;
  rateLimit: unknown;
  returns: ResponseSchemaMeta | undefined;
}

/** "/" + the non-empty segments: `joinPath("", "health")` → "/health". */
const joinPath = (...parts: string[]): string => "/" + parts.flatMap((p) => p.split("/")).filter(Boolean).join("/");
const asPaths = (value: unknown): string[] => (value === undefined ? [""] : (Array.isArray(value) ? value : [value]).map(String));

/** One walk over the controllers of a built app: the contract below and the OpenAPI builder read the same routes. */
export function walkRoutes(app: NestFastifyApplication): HandlerRoute[] {
  const scanner = new MetadataScanner();
  const routes: HandlerRoute[] = [];
  const excluded = new Set<string>(UNPREFIXED.map((path) => joinPath(path)));
  for (const moduleRef of app.get(ModulesContainer).values()) {
    for (const wrapper of moduleRef.controllers.values()) {
      const controller: unknown = wrapper.metatype;
      if (typeof controller !== "function") continue;
      const prototype = (controller as unknown as { prototype: object }).prototype;
      const bases = asPaths(Reflect.getMetadata(PATH_METADATA, controller));
      for (const name of scanner.getAllMethodNames(prototype)) {
        const handler: unknown = Reflect.get(prototype, name);
        if (typeof handler !== "function") continue;
        const path: unknown = Reflect.getMetadata(PATH_METADATA, handler);
        if (path === undefined) continue;                            // not a route handler
        const method = RequestMethod[Reflect.getMetadata(METHOD_METADATA, handler) as RequestMethod];
        const meta = (key: symbol): unknown => (Reflect.getMetadata(key, handler) as unknown) ?? (Reflect.getMetadata(key, controller) as unknown);
        let prefixed = false;
        const urls = bases.flatMap((base) => asPaths(path).map((sub) => {
          const local = joinPath(base, sub);
          if (excluded.has(local)) return local;
          prefixed = true;
          return joinPath(API_PREFIX, local);
        }));
        routes.push({
          label: `${method} ${urls.join(" | ")} (${controller.name}.${name})`,
          controller: controller.name, handler: name, methods: method === "ALL" ? ["*"] : [method], urls, prefixed,
          markers: [
            ...(meta(IS_PUBLIC) !== undefined ? (["public"] as const) : []),
            ...(meta(AUTHENTICATED) !== undefined ? (["authenticated"] as const) : []),
            ...(meta(REQUIRE_PERMISSION) !== undefined ? (["permission"] as const) : []),
          ],
          permission: meta(REQUIRE_PERMISSION),
<!-- IF:not auth.step_up_levels -->
          reauth: meta(REQUIRE_REAUTH) !== undefined,
<!-- /IF -->
<!-- IF:auth.step_up_levels -->
          reauth: false,                                             // the key's risk level asks: security/step-up.md
<!-- /IF -->
          rateLimit: meta(RATE_LIMIT),
          returns: Reflect.getMetadata(RESPONSE_SCHEMA, prototype, name) as ResponseSchemaMeta | undefined,
        });
      }
    }
  }
  return routes;
}

<!-- IF:auth.rbac -->
const KEYS = new Set<unknown>(Object.values(PERMS));
<!-- IF:auth.admin_surface -->
<!-- IF:not auth.step_up_levels -->
const READS = new Set(["GET", "HEAD", "OPTIONS"]);
<!-- /IF -->
<!-- /IF -->
<!-- /IF -->

function routeViolations(route: HandlerRoute): string[] {
  const rules: string[] = [];
  if (route.markers.length !== 1) rules.push(`carries ${route.markers.length === 0 ? "no" : "more than one"} access marker: exactly one of @Public(), @Authenticated(), @RequirePermission(key)`);
  if (!route.returns) rules.push("declares no @Returns");
  if (route.markers.includes("public") && route.prefixed && route.rateLimit === undefined) rules.push("a @Public() route under the prefix names no @RateLimit budget");
<!-- IF:auth.rbac -->
  if (route.markers.includes("permission") && !KEYS.has(route.permission)) rules.push("names a permission key absent from the catalog");
<!-- IF:auth.admin_surface -->
<!-- IF:not auth.step_up_levels -->
  if (route.methods.some((m) => !READS.has(m)) && DANGEROUS_PERMS.has(route.permission as PermKey) && !route.reauth) rules.push("a write under a dangerous key without @RequireReauth()");
<!-- /IF -->
<!-- /IF -->
<!-- /IF -->
  return rules;
}

interface TableRoute { method: string; url: string }
// Registered by @fastify/cors (`preflight: true`): answers with CORS headers only, runs no handler.
const PLUGIN_ROUTES: readonly TableRoute[] = [{ method: "OPTIONS", url: "*" }];
const tables = new WeakMap<object, TableRoute[]>();

/** Records the Fastify route table as routes are added. Call before any plugin and before `app.init()`. */
export function trackRoutes(fastify: FastifyInstance): void {
  const table: TableRoute[] = [];
  tables.set(fastify, table);
  fastify.addHook("onRoute", (route) => { for (const method of [route.method].flat()) table.push({ method, url: route.url }); });
}

/** The global guards in registration order: Nest keys an APP_GUARD provider `APP_GUARD (UUID: …)`. */
function registeredGuards(app: NestFastifyApplication): unknown[] {
  const guards: unknown[] = [];
  for (const moduleRef of app.get(ModulesContainer).values()) {
    for (const [token, wrapper] of moduleRef.providers) if (typeof token === "string" && token.startsWith("APP_GUARD")) guards.push(wrapper.metatype);
  }
  return guards;
}

export interface EndpointViolation { route: string; rule: string }

/** Every violation of the contract; empty means the process may serve. */
export function findEndpointViolations(app: NestFastifyApplication): EndpointViolation[] {
  const violations: EndpointViolation[] = [];
  const guards = registeredGuards(app);
  if (guards.length !== API_GUARD_CHAIN.length || guards.some((guard, i) => guard !== API_GUARD_CHAIN[i])) violations.push({ route: "*", rule: "the global guards are not exactly API_GUARD_CHAIN, in order" });
  const routes = walkRoutes(app);
  for (const route of routes) for (const rule of routeViolations(route)) violations.push({ route: route.label, rule });
  const table = tables.get(app.getHttpAdapter().getInstance() as object);
  if (!table) return [...violations, { route: "*", rule: "the Fastify route table was not tracked: trackRoutes before app.init()" }];
  const owned = (entry: TableRoute): boolean =>
    PLUGIN_ROUTES.some((p) => p.method === entry.method && p.url === entry.url)
    || routes.some((r) => r.urls.includes(entry.url) && (r.methods.includes("*") || r.methods.includes(entry.method)))
    || (entry.method === "HEAD" && table.some((t) => t.method === "GET" && t.url === entry.url));   // Fastify's automatic HEAD twin of a GET
  for (const entry of table) if (!owned(entry)) violations.push({ route: `${entry.method} ${entry.url}`, rule: "registered outside a controller: no access marker" });
  return violations;
}

/** The boot refusal: a route that fails the contract never serves a request, because the process does not start. */
export function assertEndpointCoverage(app: NestFastifyApplication): void {
  const violations = findEndpointViolations(app);
  if (violations.length === 0) return;
  logger.error("ENDPOINT_COVERAGE_FAILED", { violations });
  // A plain Error on purpose: there is no request to answer.
  throw new Error(`ENDPOINT_COVERAGE_FAILED: ${violations.map((v) => `${v.route}: ${v.rule}`).join("; ")}`);
}
```

The contract reads metadata only: no schema conversion, no document, so a boot does not depend on the docs toolchain ([standards/openapi.md](standards/openapi.md) §Serving).

## `src/main.ts`

```ts
// ESM evaluates imports in order: the Zod locale first, then the env parse (it exits on an invalid environment).
import "#core/validation/zod-locale.js";
import { env } from "#config/env.js";
import "reflect-metadata";
<!-- IF:auth.transport in (cookie, dual) -->
import cookie from "@fastify/cookie";
<!-- /IF -->
import { NestFactory } from "@nestjs/core";
import { FastifyAdapter, type NestFastifyApplication } from "@nestjs/platform-fastify";
import { registerRequestContextHook } from "#core/context/request-context.hook.js";
import { logger } from "#core/logging/index.js";
import { API_PREFIX, UNPREFIXED, assertEndpointCoverage, trackRoutes } from "#core/security/endpoint-coverage.js";
import { registerStripNulHook } from "#core/validation/strip-nul.hook.js";

/** The app with its routes not yet judged. Only a fixture that must hold a route the contract refuses starts here. */
export async function createApp(): Promise<NestFastifyApplication> {
  const { ApiModule } = await import("./roles/api.module.js");
  const app = await NestFactory.create<NestFastifyApplication>(
    ApiModule,
    new FastifyAdapter({ trustProxy: (_address: string, hop: number) => hop < env.TRUSTED_PROXY_HOPS, bodyLimit: 1_048_576, routerOptions: { maxParamLength: 256 }, logger: false }),
    { rawBody: true, logger: false, abortOnError: false },   // a boot failure reaches BOOT_FAILED: Nest's default is process.abort(), silent under `logger: false`
  );
  const fastify = app.getHttpAdapter().getInstance();
  trackRoutes(fastify as never);                             // before any plugin: the contract reads the whole table
  // Plugins and hooks in the order of backend/middlewares.md; helmet, cors and the onResponse hooks join them here.
<!-- IF:auth.transport in (cookie, dual) -->
  await app.register(cookie as never);
<!-- /IF -->
  registerRequestContextHook(fastify as never);
  registerStripNulHook(fastify as never);
  app.setGlobalPrefix(API_PREFIX, { exclude: [...UNPREFIXED] });
  await app.init();
  await fastify.ready();
  return app;
}

/** What serves, what every test builds and what `check:endpoint-coverage` runs. */
export async function buildApp(): Promise<NestFastifyApplication> {
  const app = await createApp();
  assertEndpointCoverage(app);
  return app;
}

async function start(): Promise<void> {
<!-- IF:backend.multi_process -->
  // A worker has no HTTP app and no route table: its root module and probe listener start here. Until they do, it refuses to boot rather than serve the API.
  if (env.PROCESS_ROLE !== "api") throw new Error(`no start for role ${env.PROCESS_ROLE}`);
<!-- /IF -->
  const app = await buildApp();
  await app.listen({ port: env.PORT, host: "127.0.0.1" });
  logger.info("API_LISTENING", { port: env.PORT });          // the signal handler: operations/health-and-shutdown.md
}

// A test or a script imports buildApp and boots nothing else.
const isEntry = process.argv[1]?.endsWith("/main.ts") || process.argv[1]?.endsWith("/main.js");
if (isEntry) {
  await start().catch((error: unknown) => {
    logger.error("BOOT_FAILED", { error });
    process.exit(1);
  });
}
```

## `scripts/check/endpoint-coverage.ts`

`"check:endpoint-coverage": "node --conditions=development --import @swc-node/register/esm-register scripts/check/endpoint-coverage.ts"`, in the `verify` chain.

```ts
import { buildApp } from "../../src/main.js";

// Builds the api without listening: the contract's throw is the failure, and an uncaught throw exits 1.
const app = await buildApp();
await app.close();
process.exit(0);   // open clients keep the event loop alive
```

## Proving it

Each rule has a violating controller that must be refused and a compliant twin that must pass, built like `createApp`: `trackRoutes` before `app.init()`. The test that matters most is not a fixture: the real entry booted over a violating route must exit non-zero and never listen, because a check nothing calls passes every fixture.

## Anti-patterns (greppable)

- `assertEndpointCoverage` absent from `src/main.ts`; `listen(` before it.
- A second walker: `getAllMethodNames(` outside `endpoint-coverage.ts`. The builder of `src/core/http/openapi.ts` takes `walkRoutes`.
- A route check that lives only in `scripts/` or only in the export.
- `fastify.get(`, `fastify.route(` under `src/`: the route carries no marker, and the table check refuses it.

See also: [backend/routing-and-validation.md](backend/routing-and-validation.md) · [standards/openapi.md](standards/openapi.md) · [development/fence-tests.md](development/fence-tests.md) · [examples/core-modules/auth-and-csrf-guards.md](examples/core-modules/auth-and-csrf-guards.md)
