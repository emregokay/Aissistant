import { RequestMethod } from "@nestjs/common";
import { METHOD_METADATA, PATH_METADATA } from "@nestjs/common/constants.js";
import { MetadataScanner, ModulesContainer } from "@nestjs/core";
import type { NestFastifyApplication } from "@nestjs/platform-fastify";
import type { FastifyInstance } from "fastify";
import { RESPONSE_SCHEMA, type ResponseSchemaMeta } from "#core/http/returns.decorator.js";
import { logger } from "#core/logging/index.js";
import { REQUIRE_REAUTH } from "./decorators.js";
import { AUTHENTICATED, IS_PUBLIC, RATE_LIMIT, REQUIRE_PERMISSION } from "./decorators.js";
import { API_GUARD_CHAIN } from "./guard-chain.js";

export const API_PREFIX = "/api/v1";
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
          reauth: meta(REQUIRE_REAUTH) !== undefined,
          rateLimit: meta(RATE_LIMIT),
          returns: Reflect.getMetadata(RESPONSE_SCHEMA, prototype, name) as ResponseSchemaMeta | undefined,
        });
      }
    }
  }
  return routes;
}


function routeViolations(route: HandlerRoute): string[] {
  const rules: string[] = [];
  if (route.markers.length !== 1) rules.push(`carries ${route.markers.length === 0 ? "no" : "more than one"} access marker: exactly one of @Public(), @Authenticated(), @RequirePermission(key)`);
  if (!route.returns) rules.push("declares no @Returns");
  if (route.markers.includes("public") && route.prefixed && route.rateLimit === undefined) rules.push("a @Public() route under the prefix names no @RateLimit budget");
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
