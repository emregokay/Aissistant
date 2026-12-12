# Express variant

> Template note (delete on generation): emitted only when `backend.framework=express`. The rulebook is written for NestJS on Fastify. On Express, the docs of `express/` and the core modules of `examples/core-modules-express/` replace their Nest twins through MANIFEST, and the generating agent applies the "Per-doc deltas" table below to every other doc while copy-adapting it. Those Express docs are frozen at kit 3.7.0: new rules land in the Nest docs. A new project does not pick Express without a reason; an existing Express repo documents what it finds (ORCHESTRATOR §Mode A).

Stack: Express 5, Prisma, Zod v4, Winston or pino. Every pinned contract of this rulebook is unchanged: response envelope, `Errors.*`, six-field pagination meta, `(input, ctx)` service signature, `db: DbClient` first repository parameter, feature order. Only the idiom changes.

## NestJS idiom → Express (normative)

| The docs say | On Express | Owning doc |
|---|---|---|
| `@Injectable()` providers, default singleton scope — no request scope | Module singletons (exported const objects) | [architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md) |
| global guards → interceptors → param decorators in a documented order | Middleware chain per route | [backend/middlewares.md](backend/middlewares.md) |
| `@Validated(schema, "body" \| "query" \| "params")` param decorator over a Zod pipe | `validate(schema)` + `req.validated` | [standards/validation.md](standards/validation.md) |
| `RequestContext` built in a Fastify `onRequest` hook, stored in AsyncLocalStorage, injected with `@Ctx()` | `req.context` | [backend/controllers.md](backend/controllers.md) |
| the same `#db/tx` helpers over interactive transactions on the injected client | `withTx` / advisory locks | [database/transactions.md](database/transactions.md) |
| `AuthGuard` (+ `@Public()`, `@Authenticated()`), `CsrfGuard`, `PermissionGuard` (+ `@RequirePermission`), `StepUpGuard` by risk level, or `ReauthGuard` (+ `@RequireReauth`) without levels | `requiredAuth` / `csrfProtect` / `requirePermission` / `requireReauth` | [security/auth.md](security/auth.md) |
| `IdempotencyInterceptor` (+ `@Idempotent`), `AuditInterceptor` (+ `@Audit`), an `onResponse` hook for the access row: an interceptor never sees a request a guard refused | `idempotent()` / `withAudit` / `withApiAccessLog` | [security/audit-and-reauth.md](security/audit-and-reauth.md) |
| one `@Catch()` filter registered as `APP_FILTER`; normalises Prisma and Fastify errors to `AppError` | `errorHandler` | [standards/error-handling.md](standards/error-handling.md) |
| helpers RETURN the envelope; the handler returns it; status via `@HttpCode` (Nest defaults POST to 201) | Response helpers writing to `res` | [standards/response-format.md](standards/response-format.md) |
| `@Controller()` classes are the route files; the global prefix is `{{API_BASE}}{{API_VERSION_PREFIX}}` | `src/routes/*.routes.ts` | [backend/routing-and-validation.md](backend/routing-and-validation.md) |
| `@Returns(schema)` on every handler; the spec is exported from a running app (`npm run openapi:export`) | OpenAPI registry | [standards/openapi.md](standards/openapi.md) |
| `app.inject()` (Fastify light-my-request) against the built Nest app | Supertest | [development/testing.md](development/testing.md) |

## Per-doc deltas (apply while generating)

| Doc | Delta |
|---|---|
| `backend/services.md`, `backend/repositories.md`, `backend/mappers.md` | stateless exported `const` objects, module singletons, instead of `@Injectable()` classes; `db` from `#db/client` |
| `standards/validation.md` | one `validate({ body?, query?, params? })` middleware and `req.validated`; schemas as `{ body?, query?, params? }` objects; shared rules from `#validations/rules` |
| `standards/response-format.md`, `standards/pagination.md` | helpers take `res` and write: `success(res, data)`, `paginated(res, { … })` |
| `standards/error-handling.md` | a global `errorHandler` registered last, not a filter; body-parser errors by `type` |
| `standards/idempotency.md` | an `idempotent()` middleware after auth and before `validate` |
| `security/auth.md`, `security/csrf.md`, `security/rbac.md`, `security/audit-and-reauth.md`, `security/rate-limit.md`, `security/http-security.md` | the middlewares of the table above, mounted in the canonical chain of `backend/middlewares.md`; `requireAdmin` on the admin router; `withAudit` and `withApiAccessLog`; `app.use(helmet(…))`, `express.json({ limit })` |
| `infrastructure/file-storage.md`, `integrations/webhooks-inbound.md` | `multer` memory storage; `express.raw()` mounted before the JSON parser on the webhook path |
| `operations/health-and-shutdown.md` | `router.get("/health")` handlers; the signal handler closes the HTTP server itself |
| `architecture/process-roles.md`, `environments/prod.md`, `operations/docker.md`, `operations/health-and-shutdown.md`, `jobs/scheduler.md` | the Express env has no `PROCESS_ROLE`: the repo's own role switch stays, and a process without HTTP serves its probes on `HEALTH_PORT`, as its `#config/env` declares |
| `logging/observability.md`, `logging/logger.md` | `express` instrumentation; `res.on("finish")`; `req.originalUrl` |
| `development/testing.md`, `development/coding-style.md`, `environments/dev.md`, `operations/docker.md`, `operations/scripts.md` | Supertest; `tsx` as the dev and script runner; no decorator flags in `tsconfig` |
| `development/feature-checklist.md`, `development/ai-rules.md`, `INDEX.md` Rules | routes as files with middleware chains, `req.validated`, `req.context` |

See also: [PROJECT_MAP.md](PROJECT_MAP.md) · [backend/middlewares.md](backend/middlewares.md) · [examples/core-modules/README.md](examples/core-modules/README.md)
