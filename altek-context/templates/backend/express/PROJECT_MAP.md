# Project Map ({{PROJECT_NAME}})

> Repo root: `{{REPO_ROOT}}`. <!-- fill from discovery: monorepo siblings (admin UI, mobile app) if any -->

## Top-level layout

<!-- fill from discovery: delete rows that don't exist; add project-specific top-level entries -->

| Path | Purpose |
|------|---------|
| `ai-context/` | AI context docs (start at INDEX.md) |
| `{{SCHEMA_DIR}}/` | {{ORM_NAME}} schema + `{{MIGRATIONS_DIR}}` + seeds |
| `src/` | Application source (tree below) |
| `tests/` | Vitest: `integration/`, `factories/`, `helpers/`, Testcontainers globalSetup |
| `openapi/` | Committed `openapi.json`; CI regenerates it and fails on diff |
| `scripts/` | CLI / maintenance scripts (inventory: `operations/scripts.md`) |
| `docs/` | Operational / client-integration docs <!-- fill from discovery: list key docs --> |
| `Dockerfile` | Multi-stage image (deps → build → runtime) — `operations/docker.md` |
| `compose.dev.yml` | Dev {{DB_ENGINE}} + Redis services |
| `.github/workflows/` | CI pipelines — `operations/ci-cd.md` |
| `{{ENTRY_FILE}}` | HTTP process entry point |

## `src/` layer tree

<!-- fill from discovery: one line per folder; delete folders the project doesn't have, add project-specific ones; flag empty/legacy stubs explicitly -->

```text
src/
├── app.ts              # Express 5 app assembly (global chain + route mounts + health)
├── server.ts           # HTTP entry: listen on {{HTTP_PORT}}, graceful-shutdown hooks
├── instrument.ts       # OpenTelemetry + Sentry bootstrap (loaded via --import)
├── config/             # env.ts (#config/env — sole process.env reader), config registry
├── constants/          # PERMS, roles, cache namespaces, enums
├── controllers/        # thin HTTP handlers — domain subfolders
├── core/               # errors, http/response, logging, context, hash, middleware/validate
├── db/                 # client.ts (the PrismaClient singleton) + tx.ts (withTx, locks)
├── docs/               # OpenAPI registry + per-route registrations
├── events/             # domain events + outbox (writer, relay)
├── infra/              # cache facade, redis client, storage drivers
├── integrations/       # external providers (SDK clients, provider→domain mappers)
<!-- IF:modules.jobs -->
├── jobs/               # scheduler + job registry + domain jobs
<!-- /IF -->
├── mappers/            # domain → API DTO (explicit DTO interfaces)
├── middlewares/        # auth, csrf, rbac, rate-limit, audit, idempotency, extractClient
<!-- IF:modules.queues -->
├── queues/             # BullMQ producers/workers
<!-- /IF -->
<!-- IF:modules.realtime -->
├── realtime/           # WS channels, publishers, bus
<!-- /IF -->
├── repositories/       # ALL data access ({{ORM_NAME}}); db: DbClient first param
├── routes/             # versioned route files ({{API_VERSION_PREFIX}}/…)
├── services/           # business logic (+ <domain>.queries.ts parse helpers)
├── utils/              # shared pure helpers (formatters used inside Zod transforms)
└── validations/        # Zod schemas per domain + shared rules/
```

## Import aliases (`package.json` `imports`)

<!-- fill from discovery: copy the real map from package.json "imports"; keep conditional targets -->

Conditional targets: the `development` condition (dev, `tsx watch`) resolves to `src/`;
`default` (compiled prod) resolves to `dist/`. Specifiers always end in `.js`, even in
dev where the file on disk is `.ts` (NodeNext resolution).

```ts
import { success } from "#core/http/response.js";
import { db } from "#db/client.js";
```

| Alias | Dev (`development`) | Prod (`default`) |
|-------|---------------------|------------------|
| `#core/*` | `./src/core/*` | `./dist/core/*` |
| `#config/*` | `./src/config/*` | `./dist/config/*` |
| `#db/*` | `./src/db/*` | `./dist/db/*` |
| `#services/*` | `./src/services/*` | `./dist/services/*` |
| `#repositories/*` | `./src/repositories/*` | `./dist/repositories/*` |
| `#mappers/*` | `./src/mappers/*` | `./dist/mappers/*` |
| `#validations/*` | `./src/validations/*` | `./dist/validations/*` |
| `#infra/*` | `./src/infra/*` | `./dist/infra/*` |
| `#jobs/*` | `./src/jobs/*` | `./dist/jobs/*` |
| `#integrations/*` | `./src/integrations/*` | `./dist/integrations/*` |

## Entry points

<!-- fill from discovery: every process entry + what it starts; add worker/scheduler entries if multi-process -->

- `{{ENTRY_FILE}}` — HTTP server: builds the app, listens on `{{HTTP_PORT}}`, wires
  graceful shutdown (`operations/health-and-shutdown.md`)
- `src/instrument.ts` — observability bootstrap; loaded via `node --import` BEFORE any
  app module; never imported by app code (`logging/observability.md`)
- `src/app.ts` — Express app assembly; imported by the server and by Supertest in tests

## Request flow (one-liner)

```text
HTTP → helmet → cors → compression → parsers(limits) → requestLogger → requestContext
     → extractClient → csrfProtect → baseRateLimit → {{API_BASE}}{{API_VERSION_PREFIX}} routes
     → notFound → errorHandler
```

Detail: `architecture/request-flow.md` · chain catalog: `backend/middlewares.md`

## Database summary

<!-- fill from discovery: counts are COUNTED from the schema, never guessed -->

- **{{ORM_NAME}}** on {{DB_ENGINE}} — {{MODEL_COUNT}} models, {{MIGRATION_COUNT}} migrations
- One client: `#db/client` (composed `$extends`: softDelete → queryLogging); tx helpers in `#db/tx`
- Soft delete (`deletedAt`) on: <!-- fill from discovery: list models -->
- `{{PUBLIC_ID_FIELD}}` is the external identity — exposed as `id` in every DTO
- Catalog: `database/orm-models.md`

## Process topology

<!-- fill from discovery: containers/PM2/single process; which process runs scheduler, WS, workers -->

- {{PROCESS_TOPOLOGY}} — detail: `architecture/process-roles.md` (multi-process only)

## Scripts overview

<!-- fill from discovery: script groups (bootstrap/seed/sync/maintenance), one line each -->

- Detail: `operations/scripts.md`

## Domain map

<!-- fill from discovery: one row per business domain -->

| Domain | Routes | Services | Notes |
|--------|--------|----------|-------|
| **auth / user** | `auth/`, `user/` | `auth/`, `user/` | sessions, tokens, account flows |
| **{{DOMAIN_A}}** | … | … | … |
| **{{DOMAIN_B}}** | … | … | … |

See also: [architecture/folder-structure.md](architecture/folder-structure.md) ·
[architecture/request-flow.md](architecture/request-flow.md) ·
[database/orm-models.md](database/orm-models.md)
