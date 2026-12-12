# Request pipeline components (plugins, hooks, guards, interceptors, decorators, filter)

There are no Express-style middlewares and no `NestMiddleware` classes. The pipeline is built from Fastify plugins and hooks registered in `{{ENTRY_FILE}}`, global guards and interceptors registered by the role's root module, parameter decorators and one filter. This file is the catalog; the narrative of one request is [architecture/request-flow.md](architecture/request-flow.md).

## Execution order

```text
1  Fastify plugins        helmet → cors → cookie → multipart (only where a route declares it); a plugin this product does not need is absent
2  onRequest hook         RequestContext built, AsyncLocalStorage entered, X-Request-Id adopted or minted
3  preValidation hook     U+0000 stripped from every string in body, query, params
4  route match            prefix {{API_BASE}}{{API_VERSION_PREFIX}}; /health, /ready and /metrics excluded
5  guards (APP_GUARD)     RateLimitGuard<!-- IF:auth.enabled --> → AuthGuard<!-- /IF --><!-- IF:auth.transport in (cookie, dual) --> → CsrfGuard<!-- /IF --><!-- IF:auth.rbac --> → PermissionGuard<!-- /IF --><!-- IF:auth.step_up_levels --> → StepUpGuard<!-- /IF --><!-- IF:not auth.step_up_levels --><!-- IF:auth.admin_surface --> → ReauthGuard<!-- /IF --><!-- /IF -->
6  interceptors (pre)     Idempotency → Audit
7  pipe                   ZodValidationPipe, bound per parameter by @Validated
8  handler                controller → service → repository → mapper → envelope helper
9  interceptors (post)    Audit → Idempotency
10 filter (APP_FILTER)    GlobalExceptionFilter: the ONLY place a throw becomes a response
11 onResponse hook        after the reply left: access row (guard refusals included), slow-request warning
```

HARD RULE: the guard order is written in ONE place, `API_GUARD_CHAIN` in `src/core/security/guard-chain.ts`; the role's root module registers exactly `...API_GUARD_CHAIN.map((useClass) => ({ provide: APP_GUARD, useClass }))`, and a unit test pins the list. Registration order IS run order.

## 1. Fastify layer

| # | Component | Config | Doc |
|---|---|---|---|
| 1 | `FastifyAdapter` | `trustProxy` = the hop function of `TRUSTED_PROXY_HOPS` (NestJS 12 does not type a number), `bodyLimit` 1 MiB, `routerOptions.maxParamLength` 256 | [security/http-security.md](security/http-security.md) |
| 2 | `@fastify/helmet` | strict API profile | [security/http-security.md](security/http-security.md) |
| 3 | `@fastify/cors` | the panel origin exactly, `credentials: true`; lists every client header, `X-App-Platform` and `Idempotency-Key` among them | [security/http-security.md](security/http-security.md) |
<!-- IF:auth.transport in (cookie, dual) -->
| 4 | `@fastify/cookie` | parses the auth cookies | [security/auth.md](security/auth.md) |
<!-- /IF -->
<!-- IF:modules.uploads -->
| 5 | `@fastify/multipart` | the routes that declare an upload | [infrastructure/file-storage.md](infrastructure/file-storage.md) |
<!-- /IF -->

## 2. Hooks

| Hook | Contract | Doc |
|---|---|---|
| `onRequest` `registerRequestContextHook` | a Fastify hook, NOT Nest middleware: Nest middleware under Fastify sees the raw Node request, and `@Ctx()` would never see it. Adopts `X-Request-Id` when it matches `^[A-Za-z0-9._-]{8,64}$`, else mints one; builds `RequestContext`, including `ctx.client` from `X-App-Platform`; enters AsyncLocalStorage; echoes the id | [backend/controllers.md](backend/controllers.md) |
| `preValidation` `registerStripNulHook` | removes U+0000 from body, query and params: PostgreSQL cannot store it | [standards/validation.md](standards/validation.md) |
<!-- IF:auth.admin_surface -->
| `onResponse` access log | one row per admin reply, guard refusals and unmatched routes included, written after the reply left and never awaited. An interceptor would never see a refused request | [security/audit-and-reauth.md](security/audit-and-reauth.md) |
<!-- /IF -->
| `onResponse` timing | the slow-request warning | [logging/performance.md](logging/performance.md) |

Jobs, outbox handlers and scripts never adopt an id: `systemContext` mints one ([backend/services.md](backend/services.md)).

## 3. Guards

| Guard | Reads | Rejects with | Doc |
|---|---|---|---|
| `RateLimitGuard` | `@RateLimit(name)`, else the default budget | `429` + `Retry-After`. Never an unverified identity as the key | [security/rate-limit.md](security/rate-limit.md) |
<!-- IF:auth.enabled -->
| `AuthGuard` | `@Public()` | transport by `X-App-Platform`; resolves the credential; `401 TOKEN_MISSING` / `TOKEN_EXPIRED` / `TOKEN_INVALID` / `SESSION_REVOKED`, `403 USER_INACTIVE_OR_BANNED`. Sets `ctx.actor`, `ctx.session`, `ctx.tenantId` | [security/auth.md](security/auth.md) |
<!-- /IF -->
<!-- IF:auth.transport in (cookie, dual) -->
| `CsrfGuard` | `@Public()` | `403 CSRF_TOKEN_INVALID` on a write that carries an auth cookie and no Bearer header | [security/csrf.md](security/csrf.md) |
<!-- /IF -->
<!-- IF:auth.rbac -->
| `PermissionGuard` | `@RequirePermission(key)`, `@Authenticated()` | `403 PERMISSION_DENIED`. Fail-closed; no bypass on any role name | [security/rbac.md](security/rbac.md) |
<!-- /IF -->
<!-- IF:auth.step_up_levels -->
| `StepUpGuard` | the key's `riskLevel`, `@Authenticated({ stepUp })` | `403 STEP_UP_REQUIRED`: a stamp for HIGH, an assertion over the request for CRITICAL | [security/step-up.md](security/step-up.md) |
<!-- /IF -->
<!-- IF:not auth.step_up_levels -->
<!-- IF:auth.admin_surface -->
| `ReauthGuard` | `@RequireReauth(scope?)` | `403 REAUTH_*`: step-up on the routes of `DANGEROUS_PERMS` | [security/audit-and-reauth.md](security/audit-and-reauth.md) |
<!-- /IF -->
<!-- /IF -->

HARD RULE: guards check possession (session, token, key, budget), never row ownership and never business state. Scope and record rules are asserted in the service after the fetch ([backend/services.md](backend/services.md)).

## 4. Interceptors

| Interceptor | Trigger | Contract | Doc |
|---|---|---|---|
| `IdempotencyInterceptor` | `@Idempotent()` | claims `Idempotency-Key` in Redis over the actor, method, path and raw body; a replay returns the stored answer with `Idempotency-Replayed: true`; it sits before the pipe so the raw body is hashed | [standards/idempotency.md](standards/idempotency.md) |
<!-- IF:auth.admin_surface -->
| `AuditInterceptor` | `@Audit({ action, entity, entityIdFrom })` | writes the row of an admin write; a replay writes no second row, because it never reaches this interceptor | [security/audit-and-reauth.md](security/audit-and-reauth.md) |
<!-- /IF -->

## 5. Metadata and parameter decorators

| Decorator | File | Effect |
|---|---|---|
| `@Public()` | `src/core/security/decorators.ts` | no credential required; always paired with an explicit `@RateLimit`, except the unprefixed probes |
| `@Authenticated()` | same | a credential, no permission key: the self-service list only ([backend/routing-and-validation.md](backend/routing-and-validation.md)) |
| `@RequirePermission(key)` | same | one key from the catalog, never a string literal |
<!-- IF:not auth.step_up_levels -->
| `@RequireReauth(scope?)` | same | step-up |
<!-- /IF -->
| `@RateLimit(name)` | same | names a budget of the code-defined table, never inline numbers |
| `@Idempotent()`, `@Audit({ … })` | `src/core/interceptors/decorators.ts` | see above |
| `@Validated(schema, source)` | `src/core/validation/validated.decorator.ts` | binds `ZodValidationPipe` to that parameter |
| `@Returns(schema \| null, opts)` | `src/core/http/returns.decorator.ts` | the OpenAPI contract |
| `@Ctx()`, `@CurrentActor()` | `src/core/context/ctx.decorator.ts` | [backend/controllers.md](backend/controllers.md) |

## 6. Filter

`GlobalExceptionFilter` (`@Catch()`, `APP_FILTER`) maps `AppError`, Nest's own `HttpException`s (unmatched route, payload too large) and Prisma codes to `{ error: { code, message, details?, requestId? } }` and writes `Retry-After` ([standards/error-handling.md](standards/error-handling.md)).

<!-- IF:backend.multi_process -->
## Which role registers what

| Component | `api` | `worker` |
|---|---|---|
| Fastify plugins, hooks, filter | yes | no Fastify app: an application context plus a plain loopback listener for `/health`, `/ready`, `/metrics` |
| Guards, interceptors | yes | none: job and outbox handlers build their context with `systemContext` |
<!-- /IF -->

## Rules

1. A new cross-cutting concern takes the right mechanism: request-shaped data or a record of every reply → hook; allow or deny → guard; wrap or side effect on success → interceptor; input shape → the existing pipe. Never one provider doing two.
2. A guard or interceptor throws `Errors.*`; it never writes a response body.
3. Anything reading the caller below step 5 reads `ctx`, never a header or cookie.
4. A new global provider = a row in the tables above + an entry in the chain constant, same change.

## Anti-patterns

- `app.use(…)`, `implements NestMiddleware`, or `@UseGuards(AuthGuard)` on a route: guards are global.
- A hand-written `{ provide: APP_GUARD, … }` beside the chain spread.
- `request.headers.cookie` or `request.headers["x-csrf-token"]` read outside `AuthGuard` and `CsrfGuard`.
- `throw new ForbiddenException(…)` from a guard: `Errors.forbidden("PERMISSION_DENIED")`.
- An access log, or any record of every reply, in an interceptor.
- Business logic in a guard: state machines, ownership, DB writes.

See also: [architecture/request-flow.md](architecture/request-flow.md) · [backend/routing-and-validation.md](backend/routing-and-validation.md) · [backend/controllers.md](backend/controllers.md) · [security/auth.md](security/auth.md) · [security/csrf.md](security/csrf.md) · [security/rate-limit.md](security/rate-limit.md) · [security/audit-and-reauth.md](security/audit-and-reauth.md) · [standards/idempotency.md](standards/idempotency.md) · [standards/error-handling.md](standards/error-handling.md)
