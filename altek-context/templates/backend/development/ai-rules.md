# AI rules — adding a feature

Contract for agent-executed tasks ("add X API", "complete Y flow"). Follow the layer
order; never skip a layer.

## 0. Pre-flight reading (in order)

1. `../INDEX.md` → `../PROJECT_MAP.md` — where things live.
2. [development/feature-checklist.md](development/feature-checklist.md) — the ordered steps you are about to execute.
3. The layer doc for whatever you touch (`../backend/controllers.md`,
   `../backend/services.md`, `../backend/repositories.md`, `../backend/mappers.md`).
4. `../standards/response-format.md` + `../standards/error-handling.md` — output contracts.
5. `../examples/feature-example.md` — full end-to-end reference.

## 1. Discover existing building blocks first

Search before writing — these already exist; reinventing them is a defect:

- Shared Zod rules: `zEmail`, `zPassword`, `zId`, `zIdParams`, `zSlugParam`, `zListQuery`,
  `zCursorQuery`, `zQueryBool`, `zDateRange`, `zDateOnly`, `zDecimal`, `zMoney`, `forUpdate` in
  `#core/validation/rules` (`../standards/validation.md`).
- ZodError → `details` only via `flattenIssues` (`#core/validation/issues`), including in services
  (`../standards/validation.md`).
- Zod messages come from the boot-time map in `src/validations/messages.ts`; never pass `{ error }`
  to `safeParse` (`../standards/validation.md`).
- List queries: `zListQuery(sortFields)` — `q`, `sortBy` allow-list, `includeDeleted`, `from`/`to`
  (`../standards/list-query-contract.md`); never a per-screen filter language.
- Query utils: `alive()`, `published()`, `buildPagination`, `buildOrder` (`../backend/repositories.md`).
- `Errors.*` factory + `success`/`created`/`paginated`/`noContent` helpers
  (`../standards/error-handling.md`, `../standards/response-format.md`).
- `withTx`, `withRetry`, advisory locks (`../database/transactions.md`): `withTx` only for atomic
  multi-writes or reads that feed a write decision, never for a single write or a list page's
  `count` + `findMany`; inside `fn` pass `tx` (never the module `db`) to every repository call and
  make no HTTP, SMTP, object-storage or Redis-queue `queue.add` call.
- Cache facade: `cache.wrap`, `withNamespace` (`../infrastructure/cache.md`).
- `env` from `#config/env` for any new config key (`../standards/configuration-and-env.md`).
- Outbox: `outboxRepository.append(tx, …)`, the relay route map, `PermanentDeliveryError`; consumer
  handlers throw on failure and never retry or sleep — the relay owns backoff
  (`../architecture/domain-events-and-outbox.md`).
- Rich-text fields go through `sanitize-rich-text` on write; exports only through `csvCell`
  (`../security/http-security.md`).

## 2. Implement in this order

1. Migration/schema → 2. Zod schemas → 3. OpenAPI registration → 4. Route →
5. Controller → 6. Service → 7. Repository → 8. Mapper → 9. Cache invalidation →
10. Tests → 11. Docs sync.

Full checkboxes with per-step detail: [development/feature-checklist.md](development/feature-checklist.md).

## 3. Hard rules

HARD RULE: never bypass layers — controllers never import the ORM or repositories; services never touch the request, the reply or HTTP shapes; repositories never contain business rules; integrations are called only from services/jobs.
HARD RULE: input enters a handler only through `@Validated`: never `@Body()` or `@Query()` in a controller (`../standards/validation.md`).
HARD RULE: never `new PrismaClient()`: inject `PrismaService` (`../database/data-access.md`).
HARD RULE: writes that clients may retry (payment-ish, create-on-submit) get `@Idempotent()` (`../standards/idempotency.md`).
HARD RULE: must-deliver events go through the outbox — never fire-and-forget publish inside a transaction (`../architecture/domain-events-and-outbox.md`).
HARD RULE: failures only via `Errors.*`; responses only via the response helpers: no `reply.send`, no `reply.status`.
HARD RULE: a route without an OpenAPI registration does not exist, and the boot refuses it (`../standards/openapi.md`, `../backend/routing-and-validation.md`).
HARD RULE: a list restricts rows to the caller's reach inside the query and accepts `sortBy` only from its allow-list (`../standards/list-query-contract.md`).
HARD RULE: command methods run fetch → reach → state → act; transitions go through `assertTransition` over `<domain>.transitions.ts`; headless callers use `systemContext(source, runId)` (`../backend/services.md`).
HARD RULE: log lines carry `path` only — never `request.url`, `request.query` or a request body (`../logging/logger.md`).
HARD RULE: every name in code is English ASCII — files, routes, fields, DB names, enum values, keys; only content (seed data, e-mail templates, message catalogs) is localized (`coding-style.md`).
HARD RULE: a command whose effect reaches beyond the caller's own rows requires a platform permission; without RBAC, an env allow-list or CLI only (`../backend/services.md`).
<!-- IF:modules.uploads -->
HARD RULE: presigned uploads PUT to `incoming/` only; verify and scan the server-side quarantine copy (`../infrastructure/file-storage.md`).
HARD RULE: every request-body file id passes `assertLinkableFile` (uploader + `status=READY`, else 404); downloads check reach before type/size (`../infrastructure/file-storage.md`).
<!-- /IF -->
<!-- IF:modules.multi_tenancy -->
HARD RULE: tenant-owned rows are read and written only through `tenantDb(ctx.tenantId)`, which fails closed when the tenant is missing; jobs and consumers run one tenant at a time (`forEachTenant`, or `systemContext(source, row.id, { tenantId: row.tenantId })` per row), and the only cross-tenant read is `acrossAllTenants` (`../architecture/multi-tenancy.md`).
<!-- /IF -->

Also checked on every feature:

- A code added to `DETAILS_EXPOSED_IN_PROD` is reviewed as data exposure; 5xx `details` never reach
  production (`../standards/error-handling.md`).
- A refusal that must leave evidence returns its verdict out of `withTx` and throws after the commit; a
  lock on a parent row is `FOR NO KEY UPDATE`; a path that writes money or a state from what it read
  reads under that lock, and its fence went red with the lock out (`../database/transactions.md`).
- Every non-terminal status has an exit and an actor; an `actions` flag runs the command's own rule; a
  status another system owns is written from its events (`../patterns/state-machines.md`).
- A write forwarded to a system with its own key derives that key from the HTTP key
  (`../standards/idempotency.md`).
<!-- IF:auth.enabled -->
- Existence-hiding flows (register, email change) catch the unique violation in their service and
  return the uniform success; they never rely on the global `DUPLICATE_KEY`
  (`../standards/error-handling.md`, `../security/account-flows.md`).
- A one-time token's verify takes the expected flow as a required parameter; the outbox handler mints the token, a payload never holds it; a lockout or a mail cooldown goes through `#core/security/attempts` (`../security/account-flows.md`).
<!-- /IF -->
<!-- IF:modules.consent -->
- A read of consent-gated data runs permission → reach → consent → data; the gate is the service's first
  call (`../security/consent-gates.md`).
<!-- /IF -->
<!-- IF:integrations.llm -->
- A model's answer is filtered against the catalog before any write; the LLM folder imports nothing that
  changes state (`../integrations/llm-calls.md`).
<!-- /IF -->
<!-- IF:auth.transport in (cookie, dual) -->
- A new write route that runs before a session exists (sign-in style) gets an exact-path CSRF
  exemption, checked after fetch metadata and Origin, never a path regex (`../security/csrf.md`).
<!-- /IF -->
<!-- IF:auth.rbac -->
- Role/permission/user-status write → publishes `authz:invalidate` (`../security/rbac.md`
  §Permission cache).
<!-- /IF -->
<!-- IF:auth.admin_surface -->
- A read returning a `SENSITIVE_FIELDS` field or exporting personal data → `recordSensitiveRead`
  after the 404 check (`../security/audit-and-reauth.md`).
<!-- IF:not auth.step_up_levels -->
- A write under a `DANGEROUS_PERMS` key carries `@RequireReauth()`: the boot refuses a miss
  (`../security/audit-and-reauth.md`).
<!-- /IF -->
<!-- /IF -->
<!-- IF:modules.multi_tenancy -->
- A headless handler (cron, queue worker, outbox consumer) declares its tenant shape and never reads
  by natural key or writes a tenant-owned row without a tenant (`../architecture/multi-tenancy.md`
  §Work outside a request).
<!-- /IF -->
<!-- IF:modules.jobs -->
- Every job has an explicit IANA `timezone` (default `APP_TIMEZONE`); job handlers compute "today"
  with the business-day helper, never from `new Date()` or a UTC date (`../jobs/scheduler.md`
  §Time zone and the business day).
<!-- /IF -->
<!-- IF:integrations.gitlab or integrations.hetzner -->
- A provider read is a GET through its client; a write to that provider stays a person's action (`../integrations/README.md`).
<!-- /IF -->
<!-- IF:modules.ops -->
- A host is reached only through the agent's envelope: no `ssh`, no `child_process`, no command text, and `isForbiddenHost()` first (`domain/registry.md`, `domain/agent-protocol.md`).
<!-- /IF -->
<!-- IF:not backend.framework=express -->
- NestJS: import injected classes as values (never `import type`), register every new provider in
  each root module that resolves it, never run TypeScript through tsx
  (`../architecture/nestjs-mapping.md`).
<!-- /IF -->

No try/catch boilerplate in controllers: anything thrown reaches the filter (`../backend/controllers.md`).

## 4. What an agent never does

- Invents infrastructure: no WebSocket, queue or inbound webhook the docs do not name.
- Builds a module marked planned ahead of its phase without a written decision. "This phase does not do that" is a valid answer.
- Works around a HARD RULE: a requirement that breaks one stops the task and is reported.
- Commits, pushes or deploys without being asked.
- Runs beside another agent without the round table, or migrates or seeds a database it did not name literally (`../development/parallel-rounds.md`).

## 5. Keep the docs in sync (same task, never afterthought)

- New doc → `../INDEX.md` numbering + routing table.
- Data model change → `../database/orm-models.md` catalog.
- New job → job registry + `../jobs/background-jobs.md`.
- New permission, config key, or cache namespace → its catalog doc.
<!-- IF:backend.runtime_db_config -->
- New runtime config key → registry entry with `schema` + a `defaultValue` that passes it
  (`../standards/configuration-and-env.md`).
<!-- /IF -->
<!-- IF:modules.jobs or modules.queues -->
- A job or queue worker whose drain can outlast its role's `FORCE_EXIT_MS` → raise `FORCE_EXIT_MS`
  and that service's grace period together (`../operations/health-and-shutdown.md`).
<!-- /IF -->
- A "later" module landed, or a template doc was skipped on purpose → `../MAINTENANCE_NOTES.md`.
- A live doc holds the current rule, never a dated narration; a slice's record goes to `history/` (`../MAINTENANCE_NOTES.md`).
- Changed a contract described in `ai-context/` → update that doc in the SAME task
  (see the maintenance digest in the repo root `CLAUDE.md`).

Catalog docs are only useful when they match the code — updating them is part of the
feature.

See also: [development/feature-checklist.md](development/feature-checklist.md) ·
[development/testing.md](development/testing.md) ·
[examples/feature-example.md](examples/feature-example.md)
