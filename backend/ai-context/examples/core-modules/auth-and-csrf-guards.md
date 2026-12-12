# Core module: `AuthGuard`, `CsrfGuard`, `PermissionGuard` and the step-up guard

Canonical for: the guards of the `api` role, the route markers (`@Public`, `@Authenticated`, `@RequirePermission`), the context decorators (`@Ctx`, `@CurrentActor`) and the kernel ports the guards inject, all under `src/core/`. Rules: [../../security/auth.md](../../security/auth.md), [../../security/session-variants.md](../../security/session-variants.md), [../../security/csrf.md](../../security/csrf.md), `security/rbac.md`, [../../backend/middlewares.md](../../backend/middlewares.md); this is the code. `RequestContext` / `requireContext()`: `#core/context/request-context` ([logger-and-time-async.md](logger-and-time-async.md)).

## Execution order: `src/core/security/guard-chain.ts`

```ts
// The ONE place the order is written (backend/middlewares.md): registration order IS run order; every stage fails closed.
export const API_GUARD_CHAIN = [RateLimitGuard, AuthGuard, CsrfGuard] as const;
```

## Route markers: `src/core/security/decorators.ts`

```ts
import { SetMetadata } from "@nestjs/common";
import type { PermKey } from "#constants/permissions.js";

export const IS_PUBLIC = Symbol("app:public");
export const AUTHENTICATED = Symbol("app:authenticated");
export const REQUIRE_PERMISSION = Symbol("app:require-permission");
export const RATE_LIMIT = Symbol("app:rate-limit");
export const REQUIRE_REAUTH = Symbol("app:require-reauth");
// Every route carries exactly ONE of the first three; a route with none fails at boot (check:endpoint-coverage).
/** No credential: sign-in, refresh, one-time-token flows, inbound webhooks, public lead intake. */
export const Public = () => SetMetadata(IS_PUBLIC, true);
/** A credential, no key: the self-service list (backend/routing-and-validation.md). */
export const Authenticated = () => SetMetadata(AUTHENTICATED, true);
/** One key from the catalog, never a string literal. */
export const RequirePermission = (key: PermKey) => SetMetadata(REQUIRE_PERMISSION, key);
/** A named budget (security/rate-limit.md). A @Public() route under the prefix without one fails at boot. */
export const RateLimit = (budget: string, options?: Record<string, unknown>) => SetMetadata(RATE_LIMIT, { budget, ...options });
/** Step-up on a DANGEROUS_PERMS route (security/audit-and-reauth.md). */
export const RequireReauth = (scope?: string) => SetMetadata(REQUIRE_REAUTH, { scope });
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
/** A caller authenticated by the development API key: an actor with no session row (security/auth.md §Development API key). */
export interface KeyUser { id: string; displayName: string }
export interface SessionResolver {
  /** Reads the session row by `sid` and the user cache: revoked or password-changed → SESSION_REVOKED; inactive → USER_INACTIVE_OR_BANNED. */
  resolve(claims: { sub: string; sid: string; iat: number }, authVia: "cookie" | "bearer"): Promise<ActiveUser>;
  /** Called only after the guard matched DEV_API_KEY: the owner, or USER_INACTIVE_OR_BANNED / TOKEN_INVALID when there is none. */
  resolveDevApiKey(): Promise<KeyUser>;
}
export interface PermissionSource { permissionsOf(ctx: RequestContext): Promise<ReadonlySet<PermKey>> }
```

## `src/core/security/auth.guard.ts`

Dual transport ([../../security/auth.md](../../security/auth.md)): Bearer first, access-cookie fallback. `X-Api-Key` (the development key, refused in production by the env schema) is checked before both; `#core/security/dev-api-key` compares SHA-256 digests with `timingSafeEqual`.

```ts
import { Inject, Injectable, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { FastifyRequest } from "fastify";
import { requireContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { IS_PUBLIC } from "./decorators.js";
import { devApiKeyMatches } from "./dev-api-key.js";   // constant-time; false for every input when DEV_API_KEY is unset
import { SESSION_RESOLVER, type SessionResolver } from "./ports.js";
import { verifyAccessToken } from "./tokens.js";   // TOKEN_INVALID, TOKEN_EXPIRED

const header = (request: FastifyRequest, name: string): string | undefined => {
  const value = request.headers[name];
  return Array.isArray(value) ? value[0] : value;
};

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private readonly reflector: Reflector, @Inject(SESSION_RESOLVER) private readonly sessions: SessionResolver) {}

  async canActivate(execution: ExecutionContext): Promise<boolean> {
    const isPublic = this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, [execution.getHandler(), execution.getClass()]);
    const request = execution.switchToHttp().getRequest<FastifyRequest>();
    const bearer = request.headers.authorization?.startsWith("Bearer ") ? request.headers.authorization.slice(7) : undefined;
    const apiKey = header(request, "x-api-key");
    if (apiKey !== undefined) return this.viaDevApiKey(apiKey, bearer !== undefined, isPublic);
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
    ctx.authVia = user.authVia;
    ctx.actor = { type: "USER", id: user.id, displayName: user.displayName, permissions: new Set() };
    ctx.tenantId = user.tenantId;                      // absent without multi-tenancy
    return true;
  }

  /** X-Api-Key (development only: env.ts refuses DEV_API_KEY in production). Two credentials on one request → 400. */
  private async viaDevApiKey(presented: string, alsoBearer: boolean, isPublic: boolean): Promise<boolean> {
    if (alsoBearer) throw Errors.badRequest();
    if (!devApiKeyMatches(presented)) {
      if (isPublic) return true;
      throw Errors.unauthorized("TOKEN_INVALID");
    }
    const user = await this.sessions.resolveDevApiKey();
    const ctx = requireContext();
    ctx.authVia = "api_key";                           // no session row: CSRF has nothing to bind, logout revokes nothing
    ctx.actor = { type: "USER", id: user.id, displayName: user.displayName, permissions: new Set() };
    return true;
  }
}
```

## `src/core/security/csrf.guard.ts`

```ts
import { verifyCsrfToken } from "./csrf-token.js";   // HMAC over the session id, timingSafeEqual (security/csrf.md)
const UNSAFE = new Set(["POST", "PUT", "PATCH", "DELETE"]);
const hasAuthCookie = (request: FastifyRequest) => Boolean(request.cookies?.["__Host-access"] ?? request.cookies?.["__Secure-refresh"]);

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


## Controller usage

```ts
@Post(":id/merge") @RequirePermission(PERMS.TASK_MERGE) @RequireReauth() @HttpCode(200) @Returns(taskDetailSchema)
async merge(@Validated(zIdParams, "params") params: IdParams, @Validated(mergeSchema) body: MergeInput, @Ctx() ctx: RequestContext) {
  return success(taskMapper.toDetail(await this.service.merge({ id: params.id, ...body }, ctx)));
}
```

## Rules

- A guard holds no business logic and injects only kernel ports that the owning modules bind, never a `#modules/*` import ([../../architecture/folder-structure.md](../../architecture/folder-structure.md)). Guards read `ctx` through `requireContext()`: request state is never a property on the Fastify request.
- Login, refresh and lockout are services, not guards ([../../security/account-flows.md](../../security/account-flows.md)).

## Anti-patterns (greppable)

- `@UseGuards(` on a domain controller (guards are global); `roles.includes(` in guard code; `#modules/` under `src/core/`.
- `request.cookies` read outside `auth.guard.ts` and the refresh and logout handlers.
- `@RequirePermission("` with a string literal.
- A token in a JS-readable cookie; a refresh cookie with `Path=/`; on a server-side session, the cookie without its `__Host-` prefix.

See also: [../../security/auth.md](../../security/auth.md) · [../../security/session-variants.md](../../security/session-variants.md) · [../../security/csrf.md](../../security/csrf.md) · [../../backend/middlewares.md](../../backend/middlewares.md) · [../../security/rate-limit.md](../../security/rate-limit.md) · [tokens-and-reauth.md](tokens-and-reauth.md) (`ReauthGuard` and its token) · [route-contract.md](route-contract.md) · [errors-and-response.md](errors-and-response.md) · [idempotency-interceptor.md](idempotency-interceptor.md)
