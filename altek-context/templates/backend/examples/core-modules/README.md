# Core modules — canonical reference implementations

Canonical for: the eleven shared-kernel modules every feature depends on, on NestJS + Fastify. The
standards state the rules; these files are the code the rules describe, and the only place a full
implementation lives.

HARD RULE: copy these into `src/` and adapt names (permission keys, namespaces, config keys, event
tags) — never re-design, re-order or re-invent them. A backend that hand-rolls its own error
class, validation pipe, transaction wrapper, config reader, masker, cache facade, guard or
idempotency store is defective.

Everything here compiled against the pinned stack: TypeScript 6.0 strict, Node {{NODE_VERSION}}, NestJS 12 on
Fastify 5, Zod 4, Prisma 7 (`@prisma/adapter-pg`), PostgreSQL, Redis, ioredis 6, pino 10; NestJS 11 and TypeScript 7 compile the same. It ran against PostgreSQL and Redis. A block after a doc's first may leave out its imports to stay readable. Import
specifiers use the `#core/*`-style aliases from [PROJECT_MAP.md](PROJECT_MAP.md) and
end in `.js` (NodeNext), even in dev, where the file on disk is `.ts`.

## Inventory

| Doc | Copies to | Provides |
|---|---|---|
| [examples/core-modules/errors-and-response.md](examples/core-modules/errors-and-response.md) | `src/core/errors`, `src/core/http` | `AppError`, `Errors.*`, `GlobalExceptionFilter`, envelope helpers, `@Returns` |
| [examples/core-modules/validate-decorator.md](examples/core-modules/validate-decorator.md) | `src/core/validation` | `@Validated`, Zod pipe, `flattenIssues`, NUL strip, shared rules |
| [examples/core-modules/db-client-tx-and-locks.md](examples/core-modules/db-client-tx-and-locks.md) | `src/db` | `PrismaService`, `DbClient`, `dbFailure`, `withTx`, `withRetry`, advisory locks |
| [examples/core-modules/db-extensions.md](examples/core-modules/db-extensions.md) | `src/db/extensions` | soft delete, `withDeleted`, query logging |
| [examples/core-modules/config-env-and-registry.md](examples/core-modules/config-env-and-registry.md) | `src/config` | frozen `env`, `*_FILE` reader, `ConfigRegistry`, `writeLocks` |
| [examples/core-modules/logger-and-time-async.md](examples/core-modules/logger-and-time-async.md) | `src/core/logging`, `src/core/context`, `src/core/security` | the one masker, `RequestContext` in AsyncLocalStorage, pino facade, `timeAsync` |
| [examples/core-modules/cache-facade.md](examples/core-modules/cache-facade.md) | `src/infra` | one Redis client and its state, `cache.withNamespace`, in-process LRU while degraded |
| [examples/core-modules/auth-and-csrf-guards.md](examples/core-modules/auth-and-csrf-guards.md) | `src/core/security`, `src/core/context` | guard chain, route markers, session cookie, kernel ports |
| [examples/core-modules/idempotency-interceptor.md](examples/core-modules/idempotency-interceptor.md) | `src/core/interceptors` | `@Idempotent()` and the atomic Redis claim |
| [examples/core-modules/tokens-and-reauth.md](examples/core-modules/tokens-and-reauth.md) | `src/core/security` | signed tokens through `jose`, `ReauthGuard` and its token, per-account attempt counters |
| [examples/core-modules/route-contract.md](examples/core-modules/route-contract.md) | `src/core/security`, `src/main.ts`, `scripts/check` | the route walk, the contract, the boot refusal, the entry that runs it |

## Wiring per role root module

Global providers are registered once per root module; per-route behaviour comes from decorators,
never from a second registration. The guard order is written once, in `API_GUARD_CHAIN`;
registration order IS run order ([backend/middlewares.md](backend/middlewares.md)).

```ts
// src/roles/api.module.ts (excerpt)
providers: [
  { provide: APP_FILTER, useClass: GlobalExceptionFilter },
  ...API_GUARD_CHAIN.map((useClass) => ({ provide: APP_GUARD, useClass })),
  { provide: APP_INTERCEPTOR, useClass: IdempotencyInterceptor },
  { provide: APP_INTERCEPTOR, useClass: AuditInterceptor },
]
```

| Root module | Filter | Guards (in order) | Interceptors (in order) |
|---|---|---|---|
| `ApiModule` | `GlobalExceptionFilter` | `API_GUARD_CHAIN`, in its order | `Idempotency` → `Audit` |
| `WorkerModule` | none: no Fastify app, a plain loopback listener for `/health`, `/ready`, `/metrics` | none | none |

Every route carries exactly one of `@Public()`, `@Authenticated(...)`, `@RequirePermission(key)`;
a route with none fails at boot ([examples/core-modules/route-contract.md](examples/core-modules/route-contract.md)). `src/main.ts` imports
`#core/validation/zod-locale.js` first and `#config/env.js` second, then registers the hooks
(`registerRequestContextHook`, `registerStripNulHook`, the `onResponse` request timing and access row)
before the app listens; the `DbModule`, `ConfigModule` and `CacheModule` globals are imported by every root module.

## Named here, written with the first feature

These have a contract and no code yet; a first build writes them to it, and nothing here stands in for them:
`RateLimitGuard` ([security/rate-limit.md](security/rate-limit.md)), `AuditInterceptor` ([security/audit-and-reauth.md](security/audit-and-reauth.md)),
`src/db/query-utils.ts` ([backend/repositories.md](backend/repositories.md)), `src/constants/` ([standards/pagination.md](standards/pagination.md), [security/rbac.md](security/rbac.md)),
`buildOpenApiDocument` in `src/core/http/openapi.ts` ([standards/openapi.md](standards/openapi.md)), the worker's start in `src/main.ts`,
`src/config/release.ts` (the build's git SHA) and the `index.ts` files that re-export a folder.

## When an example and a standard disagree

The standard wins. Fix the example in the same task, and add the missing rule row to the standard
if the code was right and the doc silent.

See also: [examples/README.md](examples/README.md) · [examples/feature-example.md](examples/feature-example.md) · [architecture/nestjs-mapping.md](architecture/nestjs-mapping.md) · [architecture/request-flow.md](architecture/request-flow.md) · [backend/middlewares.md](backend/middlewares.md)
