# Feature implementation checklist

Execute in order when adding an API feature (e.g. "{{RESOURCE}} CRUD"). Skip steps
marked *(if applicable)* only when they genuinely don't apply.

## Ordered steps

- [ ] **1. Migration / schema** *(if data model changes)*
  - New model/columns + indexes on filtered/sorted fields; run migration (`../database/migrations.md`).
  - Update the model catalog (`../database/orm-models.md`).
- [ ] **2. Validation schema**
  - `src/modules/<domain>/<domain>.schema.ts`: one schema per input part.
  - Bodies `z.strictObject()`; query via `z.coerce`, booleans via `zQueryBool` (never `z.coerce.boolean()`); normalization (trim/casing) in `.transform()`.
  - Reuse `#core/validation/rules`; new reusable rules go there, not inline.
  - List endpoints extend `zListQuery(sortFields)`; `sortFields` is the allow-list (`../standards/list-query-contract.md`).
  - Update body = `forUpdate(create…Schema.body)`; `npm run check:update-defaults` passes (`../standards/validation.md`).
  - Export input types: `export type Create{{RESOURCE_CLASS}}Input = z.infer<...>` (`../standards/validation.md`).
- [ ] **3. OpenAPI contract**
  - `@Returns` on the handler with a named response schema (`.meta({ id })`); regenerate `openapi/openapi.json` with `npm run openapi:export` (`../standards/openapi.md`).
- [ ] **4. Route markers + rate-limit budget**
  - The controller is registered in its module, the module in every root module that resolves it (`../architecture/nestjs-mapping.md`).
  - Decorator order per handler (`../backend/routing-and-validation.md`); exactly one of `@Public()`, `@Authenticated()`, `@RequirePermission(key)`.
  - Pick the tier deliberately: public read → base; writes → write tier; auth endpoints → auth/login tier; admin → admin tier (`../security/rate-limit.md`).
- [ ] **5. Idempotency decision**
  - Retry-unsafe writes (create-on-submit, payment-ish) get `@Idempotent()` (`../standards/idempotency.md`). Record the decision either way.
  - Forwarded to a system with its own key: derive it from the HTTP key. An answer that is a plaintext secret stores nothing (`../standards/idempotency.md`).
- [ ] **6. Controller**
  - Thin: extract `@Validated` input + `@Ctx()`, call `service.method(input, ctx)`, **mapper in controller**, respond via `success`/`created`/`paginated`/`noContent`.
  - No try/catch: anything thrown reaches the filter (`../backend/controllers.md`).
- [ ] **7. Service**
  - Wrap in `timeAsync("SERVICE:domain.method", ...)`; `withTx` only for atomic multi-writes or reads that feed a write decision; a list page's `count` + `findMany` runs with `Promise.all` on `db`. Inside `fn`: `tx` to every repository call, no HTTP/SMTP/storage/Redis-queue call (`../database/transactions.md`).
  - Must-deliver event? Write it to the outbox inside the same transaction (`../architecture/domain-events-and-outbox.md`).
    - New event type? Extend `DomainEvent` and give it at least one consumer in the relay route map (typecheck enforces it); handlers throw on failure, `PermanentDeliveryError` only when no retry can ever succeed (`../architecture/domain-events-and-outbox.md`).
  - Failures only via `Errors.*`; return raw/domain data (`../backend/services.md`).
  - A refusal that leaves evidence returns out of `withTx` and throws after the commit; a lock on a parent row is `FOR NO KEY UPDATE`; a write of money or a state decided from a read takes that lock first (`../database/transactions.md`).
- [ ] **8. Repository (+ index review)**
  - `db: DbClient` first parameter; shared filters (`alive`/`published`); queries only, no business rules.
  - Every new query pattern gets an index check (`../database/indexing-and-performance.md`).
- [ ] **9. Mapper DTO**
  - Explicit `{{RESOURCE_CLASS}}ResponseDto` interface; `{{PUBLIC_ID_FIELD}}` exposed as `id`; no secrets; Date/date-only/Decimal/BigInt serialized per `../standards/api-standards.md` §Wire formats.
- [ ] **10. Cache invalidation** *(if domain is cached)*
  - Namespaced `cache.wrap` on reads; every mutation path invalidates the namespace or bumps the version key (`../infrastructure/cache.md`).
- [ ] **11. Permissions** *(if admin route, or any effect beyond the caller's own rows)*
  - `@RequirePermission(PERMS.X)` with a registered permission constant (`../security/rbac.md`).
  - A global effect needs a platform permission, also without RBAC: an env allow-list or CLI only; a test asserts 403 and no downstream command (`../backend/services.md`).
<!-- IF:auth.rbac -->
  - Grant/revoke path publishes `authz:invalidate` after commit (`../security/rbac.md` §Permission cache).
<!-- /IF -->
- [ ] **12. Audit** *(if admin mutation or sensitive read)*
<!-- IF:not auth.step_up_levels -->
  - `@Audit({ action, entity })`; dangerous actions add `@RequireReauth()`, and the boot refuses a write that misses it (`../security/audit-and-reauth.md`).
<!-- /IF -->
<!-- IF:auth.step_up_levels -->
  - `@Audit({ action, entity })`; a dangerous action is a HIGH or CRITICAL key (`../security/step-up.md`).
<!-- /IF -->
  - `bodyFields` allow-list only; no classified value in `metadata`; jobs audit as `system`.
  - Sensitive read (returns a `SENSITIVE_FIELDS` field, exports personal data, or downloads a higher-class file): `recordSensitiveRead` after the 404 check — awaited, fail-closed, one row per record.
<!-- IF:modules.jobs -->
- [ ] **13. Job** *(if scheduled/deferred work)*
  - Register in the job registry, never ad-hoc `setInterval` (`../jobs/scheduler.md`); update the catalog (`../jobs/background-jobs.md`).
  - Explicit IANA `timezone` (default `APP_TIMEZONE`); "today" computed with the business-day helper and tested at instants on both sides of local midnight under TZ=UTC and the business zone (`../jobs/scheduler.md` §Time zone and the business day).
  - The job mints its own request id and never adopts one (`../backend/middlewares.md`).
  - Longest run fits the jobs role's `FORCE_EXIT_MS`; otherwise raise it and the service grace period together (`../operations/health-and-shutdown.md`).
<!-- IF:modules.multi_tenancy -->
  - Tenant shape declared; leak test runs the handler with no tenant in context (`../architecture/multi-tenancy.md`).
<!-- /IF -->
<!-- /IF -->
- [ ] **14. Lifecycle and reporting** *(if the record has a status or reports a state)*
  - Status key and its timestamp, guarded transition, no future date as a status (`../patterns/state-machines.md`); a state nobody measured says so (`../standards/status-vocabulary.md`).
  - Every non-terminal status has an exit and an actor; an `actions` flag runs the command's own rule; a status another system owns comes from its events (`../patterns/state-machines.md`).
- [ ] **15. Tests**
  - Service unit tests + **one happy-path + one auth-failure integration test** — the hard minimum ([development/testing.md](development/testing.md)).
  - A new invariant gets a fence with a violating fixture and a compliant twin; a race fence is run once with its lock out and goes red (`../development/fence-tests.md`).
  - Auth-sensitive endpoints: both cookie and bearer transports.
<!-- IF:auth.transport in (cookie, dual) -->
  - Cookie-mode auth routes: the CSRF test-matrix rows run as integration tests through the real guard chain (`../security/csrf.md`).
<!-- /IF -->
- [ ] **16. Docs sync**
  - New doc → `../INDEX.md`; catalogs (models, jobs, permissions, config keys) match the code.
<!-- IF:backend.runtime_db_config -->
  - Runtime key: `schema` + a `defaultValue` passing it (`../standards/configuration-and-env.md`).
<!-- /IF -->

## Final verification

- [ ] Decorator order matches on every new route, and `check:endpoint-coverage` passes (`../backend/routing-and-validation.md`)?
- [ ] No layer bypass (controller → ORM, service → HTTP response)?
- [ ] Paginated responses: `data` is the array + six-field `meta.pagination` (`page`, `limit`, `total`, `totalPages`, `hasNext`, `hasPrev`) — nothing added, nothing renamed?
- [ ] Input read only through `@Validated`: grep `@Body(` in `src/modules` returns zero?
- [ ] Errors only via `Errors.*`; grep `reply.send(` returns zero outside the filter?
- [ ] Grep `new PrismaClient` returns exactly one hit (`#db/index`)?
- [ ] Sensitive fields absent from the DTO; OpenAPI regenerated and `git diff --exit-code openapi/openapi.json` clean; route-coverage test green and the response-coverage command prints nothing (`../standards/openapi.md`)?
- [ ] Cache invalidation wired on every mutation path of a cached domain?
- [ ] Lists: scope filter inside the query, `sortBy` from the allow-list, out-of-scope id → 404?
- [ ] Command methods run fetch → reach → state → act; transitions via `<domain>.transitions.ts`; headless callers use `systemContext` (`../backend/services.md`)?
- [ ] A code added to `DETAILS_EXPOSED_IN_PROD` was reviewed as data exposure (field names, numbers, machine tokens only), 5xx responses carry no `details` in production, and the client sentence for every new code reads correctly without `details` (`../standards/error-handling.md`)?
- [ ] Logs carry `path` only — every `originalUrl` in a log call is `.split("?")[0]`; no `query`/`body` in `meta` (`../logging/logger.md`)?
- [ ] Rich-text field sanitised on write? Export cells through `csvCell`, with no `.join(",")` over raw values (`../security/http-security.md`)?
- [ ] New client-sent or client-read header listed in CORS `allowedHeaders` / `exposedHeaders` (`../security/http-security.md`)?
<!-- IF:auth.enabled -->
- [ ] A flow that must not reveal existence catches the unique violation in its service instead of relying on the global `DUPLICATE_KEY` (`../standards/error-handling.md`)?
- [ ] An emailed one-time token is minted by its outbox handler, and the payload holds ids only (`../security/account-flows.md`)?
<!-- /IF -->
<!-- IF:modules.uploads -->
- [ ] Presigned uploads: PUT to `incoming/` only; verify and scan the server-side quarantine copy (`../infrastructure/file-storage.md`)?
- [ ] Every body file id passes `assertLinkableFile`; downloads check reach before type/size (`../infrastructure/file-storage.md`)?
<!-- /IF -->
<!-- IF:modules.multi_tenancy -->
- [ ] Tenant-owned data: no raw `db` on a `TENANT_OWNED` model outside `#db/tenancy`; jobs and consumers run per tenant (`forEachTenant` / `systemContext(source, runId, { tenantId })`) with `withJobLock` outside the loop; leak tests cover both the request path and the handler invoked with no tenant (`../architecture/multi-tenancy.md`)?
<!-- /IF -->
<!-- IF:integrations.healthchecks -->
- [ ] A new job whose silence nobody else would notice has a dead-man check, with a grace longer than its `timeoutSec` (`../integrations/healthchecks.md`)?
<!-- /IF -->
<!-- IF:modules.ops -->
- [ ] A new path to a host goes through the agent's envelope and asks `isForbiddenHost()` first; nothing contacts a host from a test or a demo database (`domain/registry.md`)?
<!-- /IF -->
<!-- IF:not backend.framework=express -->
- [ ] NestJS: no `import type` of a constructor-injected class; new providers registered in every root module that resolves them; the per-root-module boot smoke test passes (`../architecture/nestjs-mapping.md`)?
<!-- /IF -->

See also: [development/ai-rules.md](development/ai-rules.md) · [development/testing.md](development/testing.md) ·
[examples/feature-example.md](examples/feature-example.md)
