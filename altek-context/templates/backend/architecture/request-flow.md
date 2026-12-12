# Request flow

The lifecycle of one request, in execution order. This doc is the narrative; each step links to the doc that owns its rule. Catalog: [backend/middlewares.md](backend/middlewares.md).

HARD RULE: the `APP_GUARD` order is the one written in `API_GUARD_CHAIN` ([backend/middlewares.md](backend/middlewares.md)), nothing else, in no other order.

## Lifecycle: a staff write on a dangerous route (the maximal path)

Example: `POST {{API_BASE}}{{API_VERSION_PREFIX}}{{ADMIN_PREFIX}}/{{RESOURCES}}/:id/merge`.

- **nginx** terminates TLS and forwards to the `api` process on loopback; `TRUSTED_PROXY_HOPS` tells Fastify how many `X-Forwarded-For` hops to trust ([security/http-security.md](security/http-security.md)).
- **Fastify plugins**, in registration order: helmet → cors → cookie; JSON `bodyLimit` 1 MiB.
- **`onRequest` hook** builds `RequestContext` (`requestId`, `ip`, `userAgent`, `client`), stores it in AsyncLocalStorage and echoes `X-Request-Id`. A `preValidation` hook strips NUL characters from body, query and params.
- **Route match** under the global prefix `{{API_BASE}}{{API_VERSION_PREFIX}}`; `/health`, `/ready` and `/metrics` are unprefixed. Every route carries exactly ONE access marker: `@Public()`, `@Authenticated()` or `@RequirePermission(key)`. A route with none never boots (`check:endpoint-coverage`).
- **`RateLimitGuard`**: budget from `@RateLimit`, else the default; Redis counters, in-process counters while Redis is down ([security/rate-limit.md](security/rate-limit.md)).
<!-- IF:auth.enabled -->
- **`AuthGuard`**: `X-App-Platform` picks the transport. Resolves the credential, checks the session is live and the user active, sets `ctx.actor`, `ctx.session` and `ctx.tenantId` ([security/auth.md](security/auth.md), [architecture/multi-tenancy.md](architecture/multi-tenancy.md)).
<!-- /IF -->
<!-- IF:auth.transport in (cookie, dual) -->
- **`CsrfGuard`**: on a write that carries an auth cookie and no Bearer header, checks fetch metadata, Origin, then `x-csrf-token` ([security/csrf.md](security/csrf.md)).
<!-- /IF -->
<!-- IF:auth.rbac -->
- **`PermissionGuard`**: `@RequirePermission(PERMS.X)`, key possession, fail-closed, no role-name bypass (403 `PERMISSION_DENIED`). Row scope is asserted in the service after the fetch: out of scope is 404 `NOT_FOUND` ([security/rbac.md](security/rbac.md), [security/scoped-role-assignments.md](security/scoped-role-assignments.md)).
<!-- /IF -->
<!-- IF:auth.step_up_levels -->
- **`StepUpGuard`**: the level is the key's `riskLevel`: a recent stamp for HIGH, an assertion over this very request for CRITICAL ([security/step-up.md](security/step-up.md)).
<!-- /IF -->
<!-- IF:not auth.step_up_levels -->
<!-- IF:auth.admin_surface -->
- **`ReauthGuard`**: only on `@RequireReauth()`, the step-up of `DANGEROUS_PERMS` ([security/audit-and-reauth.md](security/audit-and-reauth.md)).
<!-- /IF -->
<!-- /IF -->
- **Interceptors, pre-handler**: `IdempotencyInterceptor` on `@Idempotent` routes, then `AuditInterceptor` ([standards/idempotency.md](standards/idempotency.md)).
- **Parameter decorators**: each `@Validated(schema, source)` parses with Zod (`z.strictObject` bodies; 400 `VALIDATION_ERROR`); `@Ctx()` injects the context ([standards/validation.md](standards/validation.md)).
- **Controller**: one service call, then `created(mapper.toDto(result))`; `@HttpCode` set explicitly ([backend/controllers.md](backend/controllers.md)).
- **Service**: `timeAsync("SERVICE:{{RESOURCES}}.merge", …)`; fetch → reach → state → act; then one `withTx`: domain writes, then `outbox.enqueue(topic, payload, tx)` ([backend/services.md](backend/services.md), [database/transactions.md](database/transactions.md), [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)).
- **Repository**: receives `db: DbClient` (the `tx` handle inside `withTx`); every query lives here and carries the tenant scope ([backend/repositories.md](backend/repositories.md)).
- **Response**: Nest serialises `{ data }`; the status comes from `@HttpCode` ([standards/response-format.md](standards/response-format.md)).
- **After the reply**: `AuditInterceptor` writes the row; `IdempotencyInterceptor` stores the answer; the `onResponse` hook writes the access row; the worker's relay claims the outbox row on its next tick and fans out.

A read passes the step-up stage as a no-op, opens no transaction and ends in `paginated(…)` ([standards/pagination.md](standards/pagination.md)).

## Error path

Any throw (hook, guard, decorator, handler, service, Prisma, Fastify parser) lands in the `@Catch()` `GlobalExceptionFilter`: normalise to `AppError`, log it with `requestId`, copy `AppError.headers` (`Retry-After`), send `{ error: { code, message, details?, requestId? } }` ([standards/error-handling.md](standards/error-handling.md)).

## requestId propagation

Born in the `onRequest` hook, adopted from `X-Request-Id` when it matches `^[A-Za-z0-9._-]{8,64}$`, else minted. It lives on `ctx` and in AsyncLocalStorage; the logger and the filter read it with `getContext()`, and it is never threaded as a separate parameter. Outbox handlers and scheduled jobs run outside any request and carry their own ids ([logging/logger.md](logging/logger.md)).

## Sequence

```mermaid
sequenceDiagram
  participant C as Client
  participant F as Fastify (plugins + hooks)
  participant G as Guards
  participant H as Controller
  participant S as Service
  participant DB as {{DB_ENGINE}}
  participant W as Worker
  C->>F: POST {{API_BASE}}{{API_VERSION_PREFIX}}/… (cookie + x-csrf-token, or Bearer)
  F->>G: RequestContext → API_GUARD_CHAIN
  G->>H: interceptors → @Validated body, @Ctx()
  H->>S: merge(input, ctx)
  S->>DB: withTx: domain rows + outbox_events
  DB-->>S: committed
  S-->>H: raw row
  H-->>C: 201 { data }
  W->>DB: claim outbox rows (FOR UPDATE SKIP LOCKED)
  Note over F,S: any throw → GlobalExceptionFilter → { error: { code, message, requestId } }
```

## Anti-patterns

- A guard that reads `request.body` to make a business decision.
- `outbox.enqueue` called without the `tx` handle on a multi-row write.
- A step-up rule checked inside a handler instead of the guard.

See also: [architecture/architecture.md](architecture/architecture.md) · [architecture/nestjs-mapping.md](architecture/nestjs-mapping.md) · [backend/middlewares.md](backend/middlewares.md)
