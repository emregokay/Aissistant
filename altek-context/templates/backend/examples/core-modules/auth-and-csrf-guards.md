# Core module: `AuthGuard`, `CsrfGuard`, `PermissionGuard` and the step-up guard

Canonical for: the guards of the `api` role, the route markers (`@Public`, `@Authenticated`, `@RequirePermission`), the context decorators (`@Ctx`, `@CurrentActor`) and the kernel ports the guards inject, all under `src/core/`. Rules: [security/auth.md](security/auth.md), [security/session-variants.md](security/session-variants.md), [security/csrf.md](security/csrf.md), [security/rbac.md](security/rbac.md), [backend/middlewares.md](backend/middlewares.md); this is the code. `RequestContext` / `requireContext()`: `#core/context/request-context` ([examples/core-modules/logger-and-time-async.md](examples/core-modules/logger-and-time-async.md)).

## Execution order: `src/core/security/guard-chain.ts`

```ts
// The ONE place the order is written (backend/middlewares.md): registration order IS run order; every stage fails closed.
export const API_GUARD_CHAIN = [RateLimitGuard<!-- IF:auth.enabled -->, AuthGuard<!-- /IF --><!-- IF:auth.transport in (cookie, dual) -->, CsrfGuard<!-- /IF --><!-- IF:auth.rbac -->, PermissionGuard<!-- /IF --><!-- IF:auth.step_up_levels -->, StepUpGuard<!-- /IF --><!-- IF:not auth.step_up_levels --><!-- IF:auth.admin_surface -->, ReauthGuard<!-- /IF --><!-- /IF -->] as const;
```

## Route markers: `src/core/security/decorators.ts`

```ts
import { SetMetadata } from "@nestjs/common";
import type { PermKey } from "#constants/permissions.js";

export const IS_PUBLIC = Symbol("app:public");
export const AUTHENTICATED = Symbol("app:authenticated");
export const REQUIRE_PERMISSION = Symbol("app:require-permission");
export const RATE_LIMIT = Symbol("app:rate-limit");
<!-- IF:not auth.step_up_levels -->
export const REQUIRE_REAUTH = Symbol("app:require-reauth");
<!-- /IF -->
// Every route carries exactly ONE of the first three; a route with none fails at boot (check:endpoint-coverage).
/** No credential: sign-in, refresh, one-time-token flows, inbound webhooks, public lead intake. */
export const Public = () => SetMetadata(IS_PUBLIC, true);
/** A credential, no key: the self-service list (backend/routing-and-validation.md). */
<!-- IF:auth.step_up_levels -->
export interface AuthenticatedOptions { stepUp?: "HIGH" | "FACTOR" }
export const Authenticated = (options: AuthenticatedOptions = {}) => SetMetadata(AUTHENTICATED, options);
<!-- /IF -->
<!-- IF:not auth.step_up_levels -->
export const Authenticated = () => SetMetadata(AUTHENTICATED, true);
<!-- /IF -->
/** One key from the catalog, never a string literal. */
export const RequirePermission = (key: PermKey) => SetMetadata(REQUIRE_PERMISSION, key);
/** A named budget (security/rate-limit.md). A @Public() route under the prefix without one fails at boot. */
export const RateLimit = (budget: string, options?: Record<string, unknown>) => SetMetadata(RATE_LIMIT, { budget, ...options });
<!-- IF:not auth.step_up_levels -->
/** Step-up on a DANGEROUS_PERMS route (security/audit-and-reauth.md). */
export const RequireReauth = (scope?: string) => SetMetadata(REQUIRE_REAUTH, { scope });
<!-- /IF -->
```

## Context decorators: `src/core/context/ctx.decorator.ts`

```ts
import { createParamDecorator } from "@nestjs/common";
import { Errors } from "#core/errors/index.js";
import { getContext, requireContext, type RequestContext } from "./request-context.js";

export const Ctx = createParamDecorator((): RequestContext => requireContext());
/** The authenticated actor; valid only behind AuthGuard. */
export const CurrentActor = createParamDecorator(() => {
  const actor = getContext()?.actor;
  if (!actor) throw Errors.unauthorized("TOKEN_MISSING");
  return actor;
});
```

## Kernel ports: `src/core/security/ports.ts`

```ts
import type { PermKey } from "#constants/permissions.js";
import type { RequestContext } from "#core/context/request-context.js";

// Bound and exported by the owning module: { provide: SESSION_RESOLVER, useExisting: SessionService }
export const SESSION_RESOLVER = Symbol("app:session-resolver");    // IdentityModule → SessionService
export const PERMISSION_SOURCE = Symbol("app:permission-source");  // AuthorizationModule → AuthorizationService

export interface ActiveUser { id: string; displayName: string; tenantId?: string; sessionId: string; authVia: "cookie" | "bearer"; reauthStampAt?: Date | null }
<!-- IF:not auth.session_model=server_session -->
export interface SessionResolver {
  /** Reads the session row by `sid` and the user cache: revoked or password-changed → SESSION_REVOKED; inactive → USER_INACTIVE_OR_BANNED. */
  resolve(claims: { sub: string; sid: string; iat: number }, authVia: "cookie" | "bearer"): Promise<ActiveUser>;
}
<!-- /IF -->
<!-- IF:auth.session_model=server_session -->
export interface SessionResolver {
  /** sha256(token) lookup in `sessions`: idle, absolute expiry, user active, rotation with reuse detection; null when none of that holds. */
  resolve(token: string): Promise<ActiveUser | null>;
}
<!-- /IF -->
<!-- IF:auth.step_up_levels -->
export const STEP_UP_VERIFIER = Symbol("app:step-up-verifier");    // IdentityModule → CriticalStepUpService
export interface CriticalRequest { action: PermKey; method: string; path: string; body: unknown; assertion: string | string[] | undefined }
export interface StepUpVerifier { verifyCritical(request: CriticalRequest, ctx: RequestContext): Promise<void> }   // security/step-up.md
<!-- /IF -->
export interface PermissionSource { permissionsOf(ctx: RequestContext): Promise<ReadonlySet<PermKey>> }
```

<!-- IF:not auth.session_model=server_session -->
## `src/core/security/auth.guard.ts`

Dual transport ([security/auth.md](security/auth.md)): Bearer first, access-cookie fallback.

```ts
import { Inject, Injectable, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { FastifyRequest } from "fastify";
import { requireContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { IS_PUBLIC } from "./decorators.js";
import { SESSION_RESOLVER, type SessionResolver } from "./ports.js";
import { verifyAccessToken } from "./tokens.js";   // TOKEN_INVALID, TOKEN_EXPIRED

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private readonly reflector: Reflector, @Inject(SESSION_RESOLVER) private readonly sessions: SessionResolver) {}

  async canActivate(execution: ExecutionContext): Promise<boolean> {
    const isPublic = this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, [execution.getHandler(), execution.getClass()]);
    const request = execution.switchToHttp().getRequest<FastifyRequest>();
    const bearer = request.headers.authorization?.startsWith("Bearer ") ? request.headers.authorization.slice(7) : undefined;
    const token = bearer ?? request.cookies?.["__Host-access"];
    if (!token) {
      if (isPublic) return true;
      throw Errors.unauthorized("TOKEN_MISSING");
    }
    // A credential on a @Public() route that fails verification leaves the caller anonymous: public routes never answer 401.
    let claims: { sub: string; sid: string; iat: number };
    try { claims = await verifyAccessToken(token); } catch (error) { if (isPublic) return true; throw error; }

    const user = await this.sessions.resolve(claims, bearer ? "bearer" : "cookie");
    const ctx = requireContext();
    ctx.session = { id: user.sessionId, authVia: user.authVia, reauthStampAt: user.reauthStampAt };
    ctx.actor = { type: "USER", id: user.id, displayName: user.displayName, permissions: new Set() };
    ctx.tenantId = user.tenantId;                      // absent without multi-tenancy
    return true;
  }
}
```
<!-- /IF -->
<!-- IF:auth.session_model=server_session -->
## `src/core/security/cookies.ts`

```ts
import type { FastifyReply } from "fastify";

export const SESSION_COOKIE = "__Host-sid";   // the prefix makes the browser enforce host-only, Secure, Path=/
// HttpOnly, SameSite=Strict, no Domain; Max-Age = the absolute lifetime (security/session-variants.md).
const attributes = { httpOnly: true, secure: true, sameSite: "strict", path: "/" } as const;
export function setSessionCookie(reply: FastifyReply, token: string, maxAgeSec: number): void {
  reply.setCookie(SESSION_COOKIE, token, { ...attributes, maxAge: maxAgeSec });
}
export function clearSessionCookie(reply: FastifyReply): void { reply.clearCookie(SESSION_COOKIE, attributes); }
```

## `src/core/security/auth.guard.ts`

A mobile carrier is picked here, before the cookie read ([security/session-variants.md](security/session-variants.md)); both credentials on one request → 400.

```ts
import { Inject, Injectable, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { FastifyRequest } from "fastify";
import { requireContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { SESSION_COOKIE } from "./cookies.js";
import { IS_PUBLIC } from "./decorators.js";
import { SESSION_RESOLVER, type SessionResolver } from "./ports.js";

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private readonly reflector: Reflector, @Inject(SESSION_RESOLVER) private readonly sessions: SessionResolver) {}

  async canActivate(execution: ExecutionContext): Promise<boolean> {
    const isPublic = this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, [execution.getHandler(), execution.getClass()]);
    const token = execution.switchToHttp().getRequest<FastifyRequest>().cookies?.[SESSION_COOKIE];
    if (!token) { if (isPublic) return true; throw Errors.unauthorized("TOKEN_MISSING"); }
    const user = await this.sessions.resolve(token);
    // A dead session on a @Public() route leaves the caller anonymous: public routes never answer 401.
    if (!user) { if (isPublic) return true; throw Errors.unauthorized("SESSION_REVOKED"); }
    const ctx = requireContext();
    ctx.session = { id: user.sessionId, authVia: "cookie", reauthStampAt: user.reauthStampAt };
    ctx.actor = { type: "USER", id: user.id, displayName: user.displayName, permissions: new Set() };
    ctx.tenantId = user.tenantId;                      // absent without multi-tenancy
    return true;
  }
}
```
<!-- /IF -->

<!-- IF:auth.transport in (cookie, dual) -->
## `src/core/security/csrf.guard.ts`

```ts
import { verifyCsrfToken } from "./csrf-token.js";   // HMAC over the session id, timingSafeEqual (security/csrf.md)
const UNSAFE = new Set(["POST", "PUT", "PATCH", "DELETE"]);
<!-- IF:not auth.session_model=server_session -->
const hasAuthCookie = (request: FastifyRequest) => Boolean(request.cookies?.["__Host-access"] ?? request.cookies?.["__Secure-refresh"]);
<!-- /IF -->
<!-- IF:auth.session_model=server_session -->
const hasAuthCookie = (request: FastifyRequest) => Boolean(request.cookies?.[SESSION_COOKIE]);   // cookies.ts
<!-- /IF -->

@Injectable()
export class CsrfGuard implements CanActivate {
  constructor(private readonly reflector: Reflector) {}
  canActivate(execution: ExecutionContext): boolean {
    const request = execution.switchToHttp().getRequest<FastifyRequest>();
    // Exactly when: a write method AND an auth cookie present AND no Bearer header.
    const enforce = UNSAFE.has(request.method) && hasAuthCookie(request) && !request.headers.authorization?.startsWith("Bearer ");
    if (!enforce) return true;
    if (request.headers["sec-fetch-site"] === "cross-site") throw Errors.forbidden("CSRF_TOKEN_INVALID");
    if (request.headers.origin !== undefined && request.headers.origin !== env.PANEL_ORIGIN) throw Errors.forbidden("CSRF_TOKEN_INVALID");
    const ctx = requireContext();
    if (!ctx.session?.id) return true;   // no verified session to bind: AuthGuard already answered, or the route is public
    const header = request.headers["x-csrf-token"];
    const presented = Array.isArray(header) ? header[0] : header;
    if (!presented || !verifyCsrfToken(presented, ctx.session.id)) throw Errors.forbidden("CSRF_TOKEN_INVALID");
    return true;
  }
}
```
<!-- /IF -->

## `src/core/security/permission.guard.ts`

```ts
@Injectable()
export class PermissionGuard implements CanActivate {
  constructor(private readonly reflector: Reflector, @Inject(PERMISSION_SOURCE) private readonly authz: PermissionSource) {}

  async canActivate(execution: ExecutionContext): Promise<boolean> {
    const targets = [execution.getHandler(), execution.getClass()];
    if (this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, targets)) return true;
    const ctx = requireContext();
    if (!ctx.actor) throw Errors.unauthorized("TOKEN_MISSING");
    const key = this.reflector.getAllAndOverride<PermKey | undefined>(REQUIRE_PERMISSION, targets);
    if (!key) {   // @Authenticated: the credential suffices. No marker at all: refused here AND at boot.
      if (this.reflector.getAllAndOverride(AUTHENTICATED, targets)) return true;
      throw Errors.forbidden("PERMISSION_DENIED");
    }
    // No bypass on any role name: a super-admin role is a bundle of keys, not a flag.
    ctx.actor.permissions = await this.authz.permissionsOf(ctx);
    if (!ctx.actor.permissions.has(key)) throw Errors.forbidden("PERMISSION_DENIED");   // KEY only; row scope is the service's (404)
    return true;
  }
}
```

<!-- IF:auth.step_up_levels -->
## `src/core/security/step-up.guard.ts`

```ts
import { MIN_REASON_LENGTH, riskLevelOf, type PermKey } from "#constants/permissions.js";
import { STEP_UP_VERIFIER, type StepUpVerifier } from "./ports.js";

const ACTION_ASSERTION_HEADER = "x-action-assertion";

export const HIGH_STAMP_MAX_AGE_MS = 5 * 60_000;

@Injectable()
export class StepUpGuard implements CanActivate {
  constructor(private readonly reflector: Reflector, @Optional() @Inject(STEP_UP_VERIFIER) private readonly verifier?: StepUpVerifier) {}

  async canActivate(execution: ExecutionContext): Promise<boolean> {
    const targets = [execution.getHandler(), execution.getClass()];
    const key = this.reflector.getAllAndOverride<PermKey | undefined>(REQUIRE_PERMISSION, targets);
    const marker = this.reflector.getAllAndOverride<AuthenticatedOptions | undefined>(AUTHENTICATED, targets);
    // The level is the key's riskLevel, or the @Authenticated({ stepUp: "HIGH" | "FACTOR" }) marker. Nothing else.
    const level = key ? riskLevelOf(key) : marker?.stepUp;
    if (level !== "HIGH" && level !== "FACTOR" && level !== "CRITICAL") return true;   // LOW, MEDIUM, @Public
    const ctx = requireContext();
    if (!ctx.session || ctx.actor?.type !== "USER") throw Errors.forbidden("PERMISSION_DENIED");   // before any step-up question
    if (level === "CRITICAL" && key) return this.critical(execution, key, ctx);
    // HIGH, and FACTOR (adding or removing a security key), ask for the same recent stamp.
    const stamp = ctx.session.reauthStampAt?.getTime() ?? 0;                          // set by POST /auth/step-up/totp
    if (Date.now() - stamp > HIGH_STAMP_MAX_AGE_MS) throw Errors.stepUpRequired("HIGH");
    return true;
  }

  // CRITICAL: a reason ≥ 10 BEFORE any challenge, then the verifier: the assertion bound to the RFC 8785 envelope of THIS request.
  private async critical(execution: ExecutionContext, key: PermKey, ctx: RequestContext): Promise<boolean> {
    const request = execution.switchToHttp().getRequest<FastifyRequest>();
    if (ctx.session?.authVia !== "cookie") throw Errors.forbidden("PERMISSION_DENIED");   // a bearer carrier has no ceremony here
    const body: unknown = request.body ?? null;
    const reason = typeof body === "object" && body !== null ? (body as { reason?: unknown }).reason : undefined;
    if (typeof reason !== "string" || reason.trim().length < MIN_REASON_LENGTH) throw Errors.reasonTooShort(MIN_REASON_LENGTH);
    if (!this.verifier) throw Errors.stepUpRequired("CRITICAL");                        // fixture app: fail closed
    await this.verifier.verifyCritical({ action: key, method: request.method, path: request.url, body,
      assertion: request.headers[ACTION_ASSERTION_HEADER] }, ctx);
    return true;
  }
}
```
<!-- /IF -->

## Controller usage

```ts
<!-- IF:not auth.step_up_levels -->
@Post(":id/merge") @RequirePermission(PERMS.{{RESOURCE_UPPER}}_MERGE) @RequireReauth() @HttpCode(200) @Returns({{RESOURCE}}DetailSchema)
<!-- /IF -->
<!-- IF:auth.step_up_levels -->
@Post(":id/merge") @RequirePermission(PERMS.{{RESOURCE_UPPER}}_MERGE) @HttpCode(200) @Returns({{RESOURCE}}DetailSchema)   // a HIGH or CRITICAL key: the guard asks
<!-- /IF -->
async merge(@Validated(zIdParams, "params") params: IdParams, @Validated(mergeSchema) body: MergeInput, @Ctx() ctx: RequestContext) {
  return success({{RESOURCE}}Mapper.toDetail(await this.service.merge({ id: params.id, ...body }, ctx)));
}
```

## Rules

- A guard holds no business logic and injects only kernel ports that the owning modules bind, never a `#modules/*` import ([architecture/folder-structure.md](architecture/folder-structure.md)). Guards read `ctx` through `requireContext()`: request state is never a property on the Fastify request.
- Login, refresh and lockout are services, not guards ([security/account-flows.md](security/account-flows.md)).

## Anti-patterns (greppable)

- `@UseGuards(` on a domain controller (guards are global); `roles.includes(` in guard code; `#modules/` under `src/core/`.
- `request.cookies` read outside `auth.guard.ts` and the refresh and logout handlers.
- `@RequirePermission("` with a string literal.
- A token in a JS-readable cookie; a refresh cookie with `Path=/`; on a server-side session, the cookie without its `__Host-` prefix.

See also: [security/auth.md](security/auth.md) · [security/session-variants.md](security/session-variants.md) · [security/csrf.md](security/csrf.md) · [security/rbac.md](security/rbac.md) · [backend/middlewares.md](backend/middlewares.md) · [security/rate-limit.md](security/rate-limit.md) · [examples/core-modules/tokens-and-reauth.md](examples/core-modules/tokens-and-reauth.md) (`ReauthGuard` and its token) · [examples/core-modules/route-contract.md](examples/core-modules/route-contract.md) · [examples/core-modules/errors-and-response.md](examples/core-modules/errors-and-response.md) · [examples/core-modules/idempotency-interceptor.md](examples/core-modules/idempotency-interceptor.md)
