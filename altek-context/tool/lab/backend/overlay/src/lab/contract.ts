import "reflect-metadata";
import { Controller, Get, Module, Post, type Provider, type Type } from "@nestjs/common";
import { APP_GUARD, NestFactory } from "@nestjs/core";
import { FastifyAdapter, type NestFastifyApplication } from "@nestjs/platform-fastify";
import { z } from "zod";
import { PERMS } from "#constants/permissions.js";
import { Returns } from "#core/http/returns.decorator.js";
import { Authenticated, Public, RateLimit, RequirePermission, RequireReauth } from "#core/security/decorators.js";
import { API_PREFIX, UNPREFIXED, assertEndpointCoverage, findEndpointViolations, trackRoutes, walkRoutes } from "#core/security/endpoint-coverage.js";
import { API_GUARD_CHAIN } from "#core/security/guard-chain.js";
import { PERMISSION_SOURCE, SESSION_RESOLVER } from "#core/security/ports.js";
import { createApp } from "../main.js";

// Every rule of the route contract: a violating controller that must be refused, a compliant twin that must pass.
let fails = 0, passes = 0;
const check = (name: string, ok: boolean, got?: unknown) => {
  if (ok) passes += 1; else fails += 1;
  console.log(`${ok ? "PASS" : "FAIL"} [contract] ${name}${ok ? "" : "  ::  " + JSON.stringify(got)?.slice(0, 500)}`);
};
const ok = z.strictObject({ ok: z.boolean() });

@Controller("fence")
class Compliant {
  @Get() @Authenticated() @Returns(ok) read() { return { ok: true }; }
  @Post("merge") @RequirePermission(PERMS.CONTACT_MERGE) @RequireReauth() @Returns(ok) merge() { return { ok: true }; }
  @Get("merge") @RequirePermission(PERMS.CONTACT_MERGE) @Returns(ok) readMerge() { return { ok: true }; }   // a read under a dangerous key asks for no step-up
  @Post("login") @Public() @RateLimit("login") @Returns(ok) login() { return { ok: true }; }
}
@Controller()
class Probe { @Get("health") @Public() @Returns(ok) health() { return { ok: true }; } }   // outside the prefix: no budget needed
@Controller("fence")
class NoMarker { @Get() @Returns(ok) read() { return { ok: true }; } }
@Controller("fence")
class TwoMarkers { @Get() @Public() @Authenticated() @RateLimit("base") @Returns(ok) read() { return { ok: true }; } }
@Controller("fence")
class NoReturns { @Get() @Authenticated() read() { return { ok: true }; } }
@Controller("fence")
class UnknownKey { @Get() @RequirePermission("nobody.declared.this" as never) @Returns(ok) read() { return { ok: true }; } }
@Controller("fence")
class PublicNoBudget { @Post() @Public() @Returns(ok) write() { return { ok: true }; } }
@Controller("fence")
class DangerousNoStepUp { @Post("merge") @RequirePermission(PERMS.CONTACT_MERGE) @Returns(ok) merge() { return { ok: true }; } }

const PORTS: Provider[] = [
  { provide: SESSION_RESOLVER, useValue: { resolve: async () => null } },
  { provide: PERMISSION_SOURCE, useValue: { permissionsOf: async () => new Set() } },
];
const chain = (guards: readonly Type[]): Provider[] => [...PORTS, ...guards.map((useClass) => ({ provide: APP_GUARD, useClass }))];

/** Built as src/main.ts builds it: the table tracked before init, the prefix set. */
async function appOf(controllers: Type[], o: { guards?: readonly Type[]; raw?: boolean; untracked?: boolean } = {}) {
  @Module({ controllers, providers: chain(o.guards ?? API_GUARD_CHAIN) })
  class Fixture {}
  const app = await NestFactory.create<NestFastifyApplication>(Fixture, new FastifyAdapter(), { logger: false, abortOnError: false });
  const fastify = app.getHttpAdapter().getInstance();
  if (!o.untracked) trackRoutes(fastify as never);
  if (o.raw) fastify.get("/raw", async () => "open");
  app.setGlobalPrefix(API_PREFIX, { exclude: [...UNPREFIXED] });
  await app.init();
  return app;
}
const rulesOf = async (controllers: Type[], o: Parameters<typeof appOf>[1] = {}) => {
  const app = await appOf(controllers, o);
  try { return findEndpointViolations(app).map((v) => v.rule); } finally { await app.close(); }
};
const refuses = (name: string, rules: string[], word: string) => check(name, rules.length === 1 && Boolean(rules[0]?.includes(word)), rules);

const twin = await rulesOf([Compliant, Probe]);
check("the compliant twin passes: every marker, a budget, a step-up, a probe, a read under a dangerous key", twin.length === 0, twin);
refuses("no access marker", await rulesOf([NoMarker]), "no access marker");
refuses("two access markers", await rulesOf([TwoMarkers]), "more than one access marker");
refuses("no @Returns", await rulesOf([NoReturns]), "@Returns");
refuses("a key the catalog does not have", await rulesOf([UnknownKey]), "absent from the catalog");
refuses("@Public under the prefix with no budget", await rulesOf([PublicNoBudget]), "@RateLimit");
refuses("a write under a dangerous key with no step-up", await rulesOf([DangerousNoStepUp]), "@RequireReauth");
refuses("a route outside any controller", await rulesOf([Probe], { raw: true }), "outside a controller");
refuses("a table nobody tracked", await rulesOf([Probe], { untracked: true }), "not tracked");
refuses("the guards in another order", await rulesOf([Probe], { guards: [...API_GUARD_CHAIN].reverse() }), "API_GUARD_CHAIN");
refuses("a guard missing from the chain", await rulesOf([Probe], { guards: API_GUARD_CHAIN.slice(1) }), "API_GUARD_CHAIN");

const walked = await appOf([Compliant]);
const merge = walkRoutes(walked).find((r) => r.handler === "merge");
check("the walk gives the builder its marks: x-permission, x-reauth, the schema", merge?.permission === PERMS.CONTACT_MERGE && merge.reauth === true && Boolean(merge.returns) && merge.urls[0] === `${API_PREFIX}/fence/merge`, merge);
check("a read under the same key carries no x-reauth", walkRoutes(walked).find((r) => r.handler === "readMerge")?.reauth === false);
await walked.close();

// The lab's own app holds a route with no marker: the guard's runtime refusal is checked on it (behaviour.ts).
const real = await createApp();
const violations = findEndpointViolations(real);
check("the real app: the lab's unmarked route is found", violations.some((v) => v.route.includes("/api/v1/lab/unmarked") && v.rule.includes("no access marker")), violations.slice(0, 3));
check("the real app: the feature example's routes pass", !violations.some((v) => v.route.includes("CommentsController")), violations.filter((v) => v.route.includes("CommentsController")));
check("the real app: plugins and hooks add no route of their own", !violations.some((v) => v.rule.includes("outside a controller")), violations.filter((v) => v.rule.includes("outside a controller")));
let thrown = "";
try { assertEndpointCoverage(real); } catch (error) { thrown = (error as Error).message; }
check("the refusal names the route", thrown.startsWith("ENDPOINT_COVERAGE_FAILED") && thrown.includes("/api/v1/lab/unmarked"), thrown.slice(0, 300));
await real.close();

console.log(`[contract] ${passes} passed, ${fails} failed`);
process.exit(fails ? 1 : 0);
