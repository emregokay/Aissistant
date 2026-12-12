# {{PROJECT_NAME}} — Backend AI Context

{{ONE_LINE_DESCRIPTION}}

Read in this order before generating any code.

> Template note (delete on generation): an entry marked *(conditional: key)* is pruned, and the list renumbered with no gaps, when the condition is false.

1. [PROJECT_MAP.md](PROJECT_MAP.md) — repo skeleton: layout, aliases, entry points, domain map
2. [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) — sync triggers, docs not generated, planned-but-absent modules, open drift

### Architecture
3. [architecture/architecture.md](architecture/architecture.md) — chosen style + layer map
4. [architecture/nestjs-mapping.md](architecture/nestjs-mapping.md) — pipeline order, module rules, decorator-metadata runners (SWC, never tsx), shutdown-hook mapping *(conditional: not backend.framework=express)*
5. [architecture/express-mapping.md](architecture/express-mapping.md) — what the docs say on NestJS, on Express: idiom table, per-doc deltas *(conditional: backend.framework=express)*
6. [architecture/request-flow.md](architecture/request-flow.md) — lifecycle of one request
7. [architecture/folder-structure.md](architecture/folder-structure.md) — where every file goes
8. [architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md) — Nest container rules: stateless singletons, one client
9. [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) — must-deliver events after COMMIT; relay backoff, dead letters, stall check
10. [architecture/process-roles.md](architecture/process-roles.md) — `api` and `worker` roles by `PROCESS_ROLE`, what runs where *(conditional: backend.multi_process)*
11. [architecture/multi-tenancy.md](architecture/multi-tenancy.md) — tenant scoping, fail-closed client, per-tenant jobs and consumers *(conditional: modules.multi_tenancy)*
12. [architecture/module-manifest.md](architecture/module-manifest.md) — one codebase, switchable modules, per-customer gating *(conditional: backend.module_manifest)*
13. [architecture/extensibility.md](architecture/extensibility.md) — custom fields, field policy, profiles *(conditional: backend.module_manifest)*

### Standards
14. [standards/api-standards.md](standards/api-standards.md) — URL, verb, status, and wire-format conventions (dates, money, BigInt)
15. [standards/response-format.md](standards/response-format.md) — `success`/`created`/`noContent`/`paginated`
16. [standards/error-handling.md](standards/error-handling.md) — `AppError`, `Errors.*`, error JSON, translation table, production `details` policy
17. [standards/validation.md](standards/validation.md) — Zod schemas, `@Validated` input, shared rules, absent ≠ empty, `forUpdate`, error paths, messages
18. [standards/pagination.md](standards/pagination.md) — six-field pagination envelope
19. [standards/list-query-contract.md](standards/list-query-contract.md) — `q`, `sortBy` allow-list, scope in WHERE, bulk per-id results, `version`
20. [standards/openapi.md](standards/openapi.md) — generated from `@Validated` and `@Returns`, committed spec, CI diff
21. [standards/idempotency.md](standards/idempotency.md) — `Idempotency-Key` semantics, forwarding to a system with its own key
22. [standards/configuration-and-env.md](standards/configuration-and-env.md) — `#config/env`, precedence, hot reload
23. [standards/status-vocabulary.md](standards/status-vocabulary.md) — one vocabulary for anything reporting a state; unmeasured says so
24. [standards/external-clients.md](standards/external-clients.md) — coverage audit before a client team starts, version and maintenance gate, operation docs as a gate *(conditional: backend.external_clients)*
25. [standards/i18n-api.md](standards/i18n-api.md) — locale negotiation *(conditional: i18n.multi)*

### Backend layers
26. [backend/routing-and-validation.md](backend/routing-and-validation.md) — controllers as route files, decorator order, the boot check
27. [backend/controllers.md](backend/controllers.md) — thin handlers, no try/catch
28. [backend/services.md](backend/services.md) — business logic, `timeAsync`, `(input, ctx)`, fetch → reach → state → act, `systemContext` for headless callers
29. [backend/repositories.md](backend/repositories.md) — `db: DbClient` first param, shared filters
30. [backend/mappers.md](backend/mappers.md) — explicit DTO interfaces, secret stripping
31. [backend/middlewares.md](backend/middlewares.md) — plugins, hooks, guards, interceptors, filter: the order and the catalog
32. [backend/identity-and-context.md](backend/identity-and-context.md) — `@Ctx()`, device identity *(conditional: backend.device_identity)*

### Patterns
33. [patterns/resource-pattern.md](patterns/resource-pattern.md) — definition-driven generic CRUD *(conditional: backend.generic_crud)*
34. [patterns/state-machines.md](patterns/state-machines.md) — status key, its timestamp, guarded writes, exits, a status another system owns, no future date posing as a status
35. [patterns/approval-chain.md](patterns/approval-chain.md) — chain as data, people from org units, snapshots, self-approval guard *(conditional: backend.approvals)*
36. [patterns/public-lead-intake.md](patterns/public-lead-intake.md) — traps before the paid check, the check before the write, attribution *(conditional: frontend.lead_capture)*
37. [patterns/section-registry.md](patterns/section-registry.md) — page sections declared once, re-validated on read; UI copy keys as an enum *(conditional: frontend.cms)*
38. [patterns/feed-ingestion.md](patterns/feed-ingestion.md) — adapters that never write, one entry point, dedupe, oldest first *(conditional: backend.domain_pipeline)*

### Database
39. [database/data-access.md](database/data-access.md) — one `PrismaService`, `$extends` order
40. [database/orm-models.md](database/orm-models.md) — model catalog; schema is the source of truth
41. [database/transactions.md](database/transactions.md) — `withTx` (when to open one, refusals that leave evidence, anti-patterns), row locks, `withRetry`, advisory locks
42. [database/migrations.md](database/migrations.md) — migration workflow + review rules
43. [database/indexing-and-performance.md](database/indexing-and-performance.md) — index policy, slow queries
44. [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md) — `deletedAt`, purge windows
45. [database/roles-and-probes.md](database/roles-and-probes.md) — one non-superuser role per process, append-only proven by asking it to refuse
46. [database/period-close-and-integrity.md](database/period-close-and-integrity.md) — locked periods, reversals, integrity reports that recompute today *(conditional: backend.ledgers)*

### Security
47. [security/auth.md](security/auth.md) — carriers, rotation, reuse classes, the semantic 401 codes *(conditional: auth.enabled)*
48. [security/session-variants.md](security/session-variants.md) — server-side session, DPoP for mobile, picking one *(conditional: auth.enabled)*
49. [security/csrf.md](security/csrf.md) — signed double-submit, enforcement predicate, no-session pass, login/refresh exact-path exemptions *(conditional: auth.transport in (cookie, dual))*
50. [security/rbac.md](security/rbac.md) — roles, `PERMS`, `@RequirePermission` *(conditional: auth.rbac)*
51. [security/scoped-role-assignments.md](security/scoped-role-assignments.md) — dated, scoped assignments, reach dimensions, the decision order *(conditional: auth.scoped_roles)*
52. [security/step-up.md](security/step-up.md) — HIGH stamp, CRITICAL assertion over the request envelope, acceptance tests *(conditional: auth.step_up_levels)*
53. [security/rate-limit.md](security/rate-limit.md) — tiers + shared store
54. [security/http-security.md](security/http-security.md) — helmet, CORS headers, parser limits, rich-text and CSV export encoding
55. [security/account-flows.md](security/account-flows.md) — reset, verification, lockout *(conditional: auth.enabled)*
56. [security/session-and-device-tracking.md](security/session-and-device-tracking.md) — client signal, devices, security events, detections, retention *(conditional: auth.enabled)*
57. [security/audit-and-reauth.md](security/audit-and-reauth.md) — `@Audit` row contract (actor type, `bodyFields` allow-list), access log, sensitive-read log, reauth *(conditional: auth.admin_surface)*
58. [security/audit-chain.md](security/audit-chain.md) — tamper-evident chain, one writer, external anchor *(conditional: auth.admin_surface)*
59. [security/internal-controls.md](security/internal-controls.md) — separation of duties, four-eyes, reason codes, anomaly reports *(conditional: auth.admin_surface)*
60. [security/secrets-management.md](security/secrets-management.md) — env var names only, rotation
61. [security/data-classification.md](security/data-classification.md) — four classes, per-field reads, credentials stored as references *(conditional: modules.data_classification or modules.secrets_ref)*
62. [security/consent-gates.md](security/consent-gates.md) — rows per purpose and text version, the gate's place in a read *(conditional: modules.consent)*

### Observability
63. [logging/logger.md](logging/logger.md) — event tags, categories, redaction
64. [logging/performance.md](logging/performance.md) — `timeAsync`, slow-op thresholds
65. [logging/observability.md](logging/observability.md) — OpenTelemetry, metrics, Sentry, alert starter set

### Infrastructure
66. [infrastructure/cache.md](infrastructure/cache.md) — facade, namespaces, invalidation map
67. [infrastructure/realtime.md](infrastructure/realtime.md) — WS channels or SSE hints, publish-after-COMMIT *(conditional: modules.realtime)*
68. [infrastructure/file-storage.md](infrastructure/file-storage.md) — upload pipeline (incoming → quarantine → permanent), bucket lifecycle rules, file reach *(conditional: modules.uploads)*
69. [infrastructure/attachments.md](infrastructure/attachments.md) — many files on one record, subjects decide both directions *(conditional: modules.uploads)*
70. [infrastructure/email.md](infrastructure/email.md) — SMTP through the outbox, catalog, templates *(conditional: modules.email)*
71. [infrastructure/push.md](infrastructure/push.md) — content-free Web Push, subscriptions, providers *(conditional: modules.push)*
72. [infrastructure/notifications.md](infrastructure/notifications.md) — inbox, who hears what, settling *(conditional: modules.notifications)*

### Jobs & queues
73. [jobs/scheduler.md](jobs/scheduler.md) — registry-driven cron *(conditional: modules.jobs)*
74. [jobs/background-jobs.md](jobs/background-jobs.md) — job catalog *(conditional: modules.jobs)*
75. [queues/architecture.md](queues/architecture.md) — queue posture: cron-as-worker or BullMQ *(conditional: modules.jobs or modules.queues)*
76. [queues/workers.md](queues/workers.md) — worker contracts *(conditional: modules.queues)*

### Integrations
77. [integrations/README.md](integrations/README.md) — one doc per provider *(conditional: any integrations.\*)*
78. [integrations/outbound-client.md](integrations/outbound-client.md) — one client contract: timeout, typed result, no raw logging *(conditional: modules.integrations or modules.payments)*
79. [integrations/webhooks-inbound.md](integrations/webhooks-inbound.md) — verify, dedupe, ack *(conditional: integrations.webhooks_inbound)*
80. [integrations/webhooks-outbound.md](integrations/webhooks-outbound.md) — delivery, signature, retry, resend without duplicates *(conditional: integrations.webhooks_outbound)*
81. [integrations/payments.md](integrations/payments.md) — hosted checkout, server-side amount, refund once *(conditional: modules.payments)*
82. [integrations/site-revalidation.md](integrations/site-revalidation.md) — tags through the outbox, one request per site *(conditional: integrations.site_revalidation)*
83. [integrations/gitlab.md](integrations/gitlab.md) — read-only pipelines and deploy keys, a three-state reading *(conditional: integrations.gitlab)*
84. [integrations/hetzner-cloud.md](integrations/hetzner-cloud.md) — read-only servers, firewalls and snapshots, seen from outside the hosts *(conditional: integrations.hetzner)*
85. [integrations/healthchecks.md](integrations/healthchecks.md) — dead-man pings around every scheduled run, on another host *(conditional: integrations.healthchecks)*
86. [integrations/llm-calls.md](integrations/llm-calls.md) — the answer is untrusted, spend on a ledger, no authority, no personal data *(conditional: integrations.llm)*
87. [integrations/engine-bridge.md](integrations/engine-bridge.md) — one gRPC client, deadlines, rejects as values, events, restart reconcile *(conditional: backend.engine_bridge)*

### Environments & operations
88. [environments/dev.md](environments/dev.md) — dev runner, compose services
89. [environments/prod.md](environments/prod.md) — compiled `dist/`, deploy shape
90. [operations/docker.md](operations/docker.md) — multi-stage image, compose files
91. [operations/ci-cd.md](operations/ci-cd.md) — pipeline gates incl. OpenAPI diff; on GitLab, CI never deploys
92. [operations/health-and-shutdown.md](operations/health-and-shutdown.md) — probes (the worker's loopback `PORT`), migration readiness states, graceful shutdown + per-role force-exit/grace
93. [operations/scripts.md](operations/scripts.md) — CLI/maintenance script inventory
94. [operations/backups.md](operations/backups.md) — dump job and script, off-host copy, verified copies, restore rehearsal
95. [operations/security-operations.md](operations/security-operations.md) — perimeter, rotation calendar, vulnerabilities, incidents

### Development
96. [development/coding-style.md](development/coding-style.md) — TS strict flags, naming
97. [development/clean-code-and-structure.md](development/clean-code-and-structure.md) — size/shape limits
98. [development/testing.md](development/testing.md) — Vitest + `app.inject()` + Testcontainers
99. [development/fence-tests.md](development/fence-tests.md) — a deliberate violation must turn CI red; every fence inside `npm run verify`
100. [development/parallel-rounds.md](development/parallel-rounds.md) — several agents at once: the round table, literal database URLs, who commits
101. [development/ai-rules.md](development/ai-rules.md) — per-feature contract for agents
102. [development/feature-checklist.md](development/feature-checklist.md) — definition of done

### Examples
103. [examples/README.md](examples/README.md) — how to use the examples; replace with real-domain docs over time
104. [examples/feature-example.md](examples/feature-example.md) — end-to-end walkthrough in feature order
105. [examples/core-modules/README.md](examples/core-modules/README.md) — the canonical implementations: copy, don't invent

## Rules (summary)

- Input enters a handler only through `@Validated(schema, source)`; `@Body`, `@Query`, `@Param`, `@Req` are banned in domain controllers; bodies are `z.strictObject()`
- Controllers thin; services business-logic only (`method(input, ctx)`, no HTTP/ORM); repositories own ALL DB access; DTO mapping happens in the controller via mappers
- Throw `Errors.*` only; respond via `success`/`created`/`noContent`/`paginated`; pagination meta is exactly `{ page, limit, total, totalPages, hasNext, hasPrev }`
<!-- IF:auth.enabled -->
<!-- IF:not auth.session_model=server_session -->
- Auth is dual-transport: `X-App-Platform` vs `AUTH_WEB_PLATFORMS` picks cookie or Bearer; CSRF enforced only when write method AND auth cookie present AND no Bearer header
<!-- /IF -->
<!-- IF:auth.session_model=server_session -->
- Auth is a server-side session in a `__Host-` cookie: `sha256(token)` on the row, idle and absolute expiry, rotation with reuse detection; CSRF on every cookie write
<!-- /IF -->
<!-- /IF -->
<!-- IF:auth.admin_surface -->
- Global guards run in the one order of `API_GUARD_CHAIN`; every route carries exactly one of `@Public()`, `@Authenticated()`, `@RequirePermission(key)`, or boot fails
<!-- /IF -->
- Multi-step writes run inside `withTx`; cross-process singleness via `tryAdvisoryXactLock`/`withJobLock`
- HARD RULE: a route without `@Returns` does not exist: it is absent from the spec, and the boot check fails
- Writes flagged non-idempotent-safe require `Idempotency-Key` (`@Idempotent()`); must-deliver events go through the outbox — direct publish only for ephemeral UI pings
- Exactly one `new PrismaClient` in the codebase (`src/db/prisma.service.ts`); services and repositories are stateless `@Injectable()` singletons
- Definition of done: tests per [development/feature-checklist.md](development/feature-checklist.md), and every cached read has a named invalidation trigger
- A rule that matters has a fence that goes red on a deliberate violation ([development/fence-tests.md](development/fence-tests.md)); an append-only table is proven by a refused statement, never by the trigger's existence ([database/roles-and-probes.md](database/roles-and-probes.md))
- A state nobody measured says so: no green, no zero ([standards/status-vocabulary.md](standards/status-vocabulary.md))

## Task routing (read-what-when)

Rows reference file paths, never list numbers — safe across renumbering.

| Task | Read first |
|------|-----------|
| First task in this repo | `PROJECT_MAP.md` → `architecture/architecture.md` → `development/ai-rules.md` → `examples/feature-example.md` |
| Add endpoint to existing resource | `backend/routing-and-validation.md`, `backend/controllers.md`, `standards/openapi.md`, `development/feature-checklist.md` |
| New resource (model + CRUD) | `examples/feature-example.md`, `database/orm-models.md`, `database/migrations.md`, `backend/services.md`, `backend/repositories.md` |
| Auth or permission change | `security/auth.md`, `security/rbac.md`, `security/csrf.md`, `security/account-flows.md` |
| New job or channel | `jobs/scheduler.md`, `queues/architecture.md`, `infrastructure/realtime.md`, `architecture/domain-events-and-outbox.md`, `backend/services.md`, `architecture/multi-tenancy.md` |
| Config or env key | `standards/configuration-and-env.md`, `examples/core-modules/config-env-and-registry.md` |
| Performance issue | `logging/performance.md`, `database/indexing-and-performance.md`, `infrastructure/cache.md` |
| List endpoint, filter or bulk action | `standards/list-query-contract.md`, `standards/pagination.md`, `backend/repositories.md` |
| Release, backup or incident | `environments/prod.md`, `operations/backups.md`, `operations/security-operations.md`, `operations/health-and-shutdown.md` |
| New status or lifecycle | `patterns/state-machines.md`, `standards/status-vocabulary.md`, `backend/services.md` |
| New table holding history or money | `database/roles-and-probes.md`, `database/period-close-and-integrity.md`, `development/fence-tests.md` |
| Outbound call, webhook or payment | `integrations/outbound-client.md`, `integrations/webhooks-outbound.md`, `integrations/payments.md` |
| Read a provider, or a dead-man ping | `integrations/outbound-client.md`, `integrations/gitlab.md`, `integrations/hetzner-cloud.md`, `integrations/healthchecks.md` |
| Scope, approvals, step-up | `security/scoped-role-assignments.md`, `patterns/approval-chain.md`, `security/step-up.md` |
| Phone app or another team on this API | `standards/external-clients.md`, `standards/openapi.md`, `standards/idempotency.md` |
| Several agents at once | `development/parallel-rounds.md`, `development/testing.md`, `database/migrations.md` |
| Public content or copy | `patterns/section-registry.md`, `integrations/site-revalidation.md`, `patterns/public-lead-intake.md` |
| Language model, feed or engine | `integrations/llm-calls.md`, `patterns/feed-ingestion.md`, `integrations/engine-bridge.md` |

---

Generated with altek-context v{{KIT_VERSION}} on {{GENERATED_DATE}}
