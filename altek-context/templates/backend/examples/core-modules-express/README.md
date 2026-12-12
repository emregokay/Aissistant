# Core modules — canonical reference implementations

Full implementations of the infrastructure every feature depends on. The layer/standard
docs show only contracts; the complete code lives here and ONLY here.

HARD RULE: copy these modules into `src/` and adapt names (categories, namespaces, env
keys) to the project — never re-invent, re-order, or re-design them. A generated backend
that hand-rolls its own error class, validate middleware, or cache facade is defective.

All implementations compile against the pinned stack: TypeScript strict, Node {{NODE_VERSION}},
Express 5, Zod v4, Prisma, PostgreSQL, Redis. Import specifiers use the `#core/*`-style
aliases from `../../PROJECT_MAP.md` and end in `.js` (NodeNext).

## Inventory

| Doc | Module | Copies to | Provides |
|---|---|---|---|
| [examples/core-modules/errors-and-response.md](examples/core-modules/errors-and-response.md) | `#core/errors` + `#core/http/response` | `src/core/errors`, `src/core/http` | `AppError`, `Errors.*`, `success/created/noContent/paginated` |
| [examples/core-modules/validate-middleware.md](examples/core-modules/validate-middleware.md) | `#core/middleware/validate` | `src/core/middleware` | `validate({ body, query, params })` → typed `req.validated` |
| [examples/core-modules/db-client-tx-and-locks.md](examples/core-modules/db-client-tx-and-locks.md) | `#db` | `src/db` | `db` singleton, `withTx`, `withRetry`, advisory locks |
| [examples/core-modules/config-env-and-registry.md](examples/core-modules/config-env-and-registry.md) | `#config/env` | `src/config` | Zod-parsed frozen `env`, runtime config registry |
| [examples/core-modules/logger-and-time-async.md](examples/core-modules/logger-and-time-async.md) | `#core/logging` | `src/core/logging` | logger facade, redaction walker, `timeAsync` |
| [examples/core-modules/cache-facade.md](examples/core-modules/cache-facade.md) | `#infra/cache` | `src/infra/cache` | driver resolution, single-flight `wrap`, namespaces, `invalidatePrefix` |
| [examples/core-modules/auth-and-csrf-middlewares.md](examples/core-modules/auth-and-csrf-middlewares.md) | `#core/middleware/auth` + `csrf` | `src/core/middleware` | dual-transport auth, signed double-submit CSRF |
| [examples/core-modules/idempotency-middleware.md](examples/core-modules/idempotency-middleware.md) | `#core/middleware/idempotency` | `src/core/middleware` | `idempotent()` per the IETF Idempotency-Key draft |

See also: [examples/README.md](examples/README.md) · [examples/feature-example.md](examples/feature-example.md) ·
[architecture/folder-structure.md](architecture/folder-structure.md)
