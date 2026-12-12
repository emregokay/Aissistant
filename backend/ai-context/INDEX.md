# Planlayıcı — Backend AI Context

Single-user personal weekly planner: time blocks (plan vs done), tasks and projects, a university course, a gym log with progression, nutrition and notes.

Read in this order before generating any code.

1. [PROJECT_MAP.md](PROJECT_MAP.md) — repo skeleton: layout, aliases, entry points, domain map
2. [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) — sync triggers, docs not generated, planned-but-absent modules, open drift

### Architecture
3. [architecture/architecture.md](architecture/architecture.md) — chosen style + layer map
4. [architecture/nestjs-mapping.md](architecture/nestjs-mapping.md) — pipeline order, module rules, decorator-metadata runners (SWC, never tsx), shutdown-hook mapping
5. [architecture/request-flow.md](architecture/request-flow.md) — lifecycle of one request
6. [architecture/folder-structure.md](architecture/folder-structure.md) — where every file goes
7. [architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md) — Nest container rules: stateless singletons, one client
8. [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) — must-deliver events after COMMIT; relay backoff, dead letters, stall check

### Standards
9. [standards/api-standards.md](standards/api-standards.md) — URL, verb, status, and wire-format conventions (dates, money, BigInt)
10. [standards/response-format.md](standards/response-format.md) — `success`/`created`/`noContent`/`paginated`
11. [standards/error-handling.md](standards/error-handling.md) — `AppError`, `Errors.*`, error JSON, translation table, production `details` policy
12. [standards/validation.md](standards/validation.md) — Zod schemas, `@Validated` input, shared rules, absent ≠ empty, `forUpdate`, error paths, messages
13. [standards/pagination.md](standards/pagination.md) — six-field pagination envelope
14. [standards/list-query-contract.md](standards/list-query-contract.md) — `q`, `sortBy` allow-list, scope in WHERE, bulk per-id results, `version`
15. [standards/openapi.md](standards/openapi.md) — generated from `@Validated` and `@Returns`, committed spec, CI diff
16. [standards/idempotency.md](standards/idempotency.md) — `Idempotency-Key` semantics, forwarding to a system with its own key
17. [standards/configuration-and-env.md](standards/configuration-and-env.md) — `#config/env`, precedence, hot reload
18. [standards/status-vocabulary.md](standards/status-vocabulary.md) — one vocabulary for anything reporting a state; unmeasured says so
19. [standards/external-clients.md](standards/external-clients.md) — coverage audit before a client team starts, version and maintenance gate, operation docs as a gate

### Backend layers
20. [backend/routing-and-validation.md](backend/routing-and-validation.md) — controllers as route files, decorator order, the boot check
21. [backend/controllers.md](backend/controllers.md) — thin handlers, no try/catch
22. [backend/services.md](backend/services.md) — business logic, `timeAsync`, `(input, ctx)`, fetch → reach → state → act, `systemContext` for headless callers
23. [backend/repositories.md](backend/repositories.md) — `db: DbClient` first param, shared filters
24. [backend/mappers.md](backend/mappers.md) — explicit DTO interfaces, secret stripping
25. [backend/middlewares.md](backend/middlewares.md) — plugins, hooks, guards, interceptors, filter: the order and the catalog

### Patterns
26. [patterns/state-machines.md](patterns/state-machines.md) — status key, its timestamp, guarded writes, exits, a status another system owns, no future date posing as a status

### Database
27. [database/data-access.md](database/data-access.md) — one `PrismaService`, `$extends` order
28. [database/orm-models.md](database/orm-models.md) — model catalog; schema is the source of truth
29. [database/transactions.md](database/transactions.md) — `withTx` (when to open one, refusals that leave evidence, anti-patterns), row locks, `withRetry`, advisory locks
30. [database/migrations.md](database/migrations.md) — migration workflow + review rules
31. [database/indexing-and-performance.md](database/indexing-and-performance.md) — index policy, slow queries
32. [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md) — `deletedAt`, purge windows
33. [database/roles-and-probes.md](database/roles-and-probes.md) — one non-superuser role per process, append-only proven by asking it to refuse

### Security
34. [security/auth.md](security/auth.md) — this project's login routes, carriers, rotation, reuse classes, the semantic 401 codes, the development API key
35. [security/session-variants.md](security/session-variants.md) — server-side session, DPoP for mobile, picking one
36. [security/csrf.md](security/csrf.md) — signed double-submit, enforcement predicate, no-session pass, login/refresh exact-path exemptions
37. [security/rate-limit.md](security/rate-limit.md) — tiers + shared store
38. [security/http-security.md](security/http-security.md) — helmet, CORS headers, parser limits, rich-text and CSV export encoding
39. [security/account-flows.md](security/account-flows.md) — reset, verification, lockout
40. [security/session-and-device-tracking.md](security/session-and-device-tracking.md) — client signal, devices, security events, detections, retention
41. [security/secrets-management.md](security/secrets-management.md) — env var names only, rotation

### Observability
42. [logging/logger.md](logging/logger.md) — event tags, categories, redaction
43. [logging/performance.md](logging/performance.md) — `timeAsync`, slow-op thresholds
44. [logging/observability.md](logging/observability.md) — OpenTelemetry, metrics, Sentry, alert starter set

### Infrastructure
45. [infrastructure/cache.md](infrastructure/cache.md) — facade, namespaces, invalidation map



### Environments & operations
46. [environments/dev.md](environments/dev.md) — dev runner, compose services
47. [environments/prod.md](environments/prod.md) — compiled `dist/`, deploy shape
48. [operations/docker.md](operations/docker.md) — multi-stage image, compose files
49. [operations/ci-cd.md](operations/ci-cd.md) — pipeline gates incl. OpenAPI diff; on GitLab, CI never deploys
50. [operations/health-and-shutdown.md](operations/health-and-shutdown.md) — probes (the worker's loopback `PORT`), migration readiness states, graceful shutdown + per-role force-exit/grace
51. [operations/scripts.md](operations/scripts.md) — CLI/maintenance script inventory
52. [operations/backups.md](operations/backups.md) — dump job and script, off-host copy, verified copies, restore rehearsal
53. [operations/security-operations.md](operations/security-operations.md) — perimeter, rotation calendar, vulnerabilities, incidents

### Development
54. [development/coding-style.md](development/coding-style.md) — TS strict flags, naming
55. [development/clean-code-and-structure.md](development/clean-code-and-structure.md) — size/shape limits
56. [development/testing.md](development/testing.md) — Vitest + `app.inject()` + Testcontainers
57. [development/fence-tests.md](development/fence-tests.md) — a deliberate violation must turn CI red; every fence inside `npm run verify`
58. [development/parallel-rounds.md](development/parallel-rounds.md) — several agents at once: the round table, literal database URLs, who commits
59. [development/ai-rules.md](development/ai-rules.md) — per-feature contract for agents
60. [development/feature-checklist.md](development/feature-checklist.md) — definition of done

### Examples
61. [examples/README.md](examples/README.md) — how to use the examples; replace with real-domain docs over time
62. [examples/feature-example.md](examples/feature-example.md) — end-to-end walkthrough in feature order
63. [examples/core-modules/README.md](examples/core-modules/README.md) — the canonical implementations: copy, don't invent

## Rules (summary)

- Input enters a handler only through `@Validated(schema, source)`; `@Body`, `@Query`, `@Param`, `@Req` are banned in domain controllers; bodies are `z.strictObject()`
- Controllers thin; services business-logic only (`method(input, ctx)`, no HTTP/ORM); repositories own ALL DB access; DTO mapping happens in the controller via mappers
- Throw `Errors.*` only; respond via `success`/`created`/`noContent`/`paginated`; pagination meta is exactly `{ page, limit, total, totalPages, hasNext, hasPrev }`
- Auth is dual-transport: `X-App-Platform` vs `AUTH_WEB_PLATFORMS` picks cookie or Bearer; CSRF enforced only when write method AND auth cookie present AND no Bearer header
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
| Auth or permission change | `security/auth.md`, `security/csrf.md`, `security/account-flows.md`, `security/session-and-device-tracking.md` |
| New job or channel | `architecture/domain-events-and-outbox.md`, `backend/services.md` |
| Config or env key | `standards/configuration-and-env.md`, `examples/core-modules/config-env-and-registry.md` |
| Performance issue | `logging/performance.md`, `database/indexing-and-performance.md`, `infrastructure/cache.md` |
| List endpoint, filter or bulk action | `standards/list-query-contract.md`, `standards/pagination.md`, `backend/repositories.md` |
| Release, backup or incident | `environments/prod.md`, `operations/backups.md`, `operations/security-operations.md`, `operations/health-and-shutdown.md` |
| New status or lifecycle | `patterns/state-machines.md`, `standards/status-vocabulary.md`, `backend/services.md` |
| New table holding history or money | `database/roles-and-probes.md`, `development/fence-tests.md` |
| Phone app or another team on this API | `standards/external-clients.md`, `standards/openapi.md`, `standards/idempotency.md` |
| Several agents at once | `development/parallel-rounds.md`, `development/testing.md`, `database/migrations.md` |

---

Generated with altek-context v3.12.0 on 2026-12-12
