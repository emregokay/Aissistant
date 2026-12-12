# Project Map ({{PROJECT_NAME}})

> Repo root: `{{REPO_ROOT}}`. <!-- fill from discovery: monorepo siblings (admin UI, mobile app) if any; on a new project, say there is no code yet -->

## Top-level layout

<!-- fill from discovery: delete rows that don't exist; add project-specific top-level entries -->

| Path | Purpose |
|------|---------|
| `ai-context/` | AI context docs (start at INDEX.md) |
| `{{SCHEMA_DIR}}/` | {{ORM_NAME}} schema, `{{MIGRATIONS_DIR}}`, `prisma/sql/` invariants and roles, seeds |
| `prisma.config.ts` | Prisma 7 config: the datasource URL lives here |
| `src/` | Application source (tree below) |
| `tests/` | Vitest: `unit/`, `integration/`, `fences/`, `factories/`, `helpers/`, Testcontainers globalSetup |
| `openapi/` | Committed `openapi.json`; CI re-exports it and fails on diff |
| `scripts/` | CLI and maintenance scripts (inventory: `operations/scripts.md`) |
| `deploy/` | `env.<role>.example`: placeholders, never values |
| `Dockerfile` | Multi-stage image (deps → build → runtime): `operations/docker.md` |
| `compose.dev.yml` | Dev {{DB_ENGINE}} + Redis services |
| `.nvmrc` | `{{NODE_VERSION}}` |
| `{{ENTRY_FILE}}` | The one process entry; `PROCESS_ROLE` picks the root module |

## `src/` tree

<!-- fill from discovery: one line per folder; delete folders the project doesn't have, add project-specific ones; flag empty or legacy stubs explicitly -->

```text
src/
├── main.ts             # reads PROCESS_ROLE → bootstraps the role's root module, the one signal handler
├── instrument.ts       # OpenTelemetry + Sentry bootstrap (loaded via --import)
├── roles/              # one root module per process role: composes domain modules, nothing else
├── config/             # env.ts, the ONLY process.env reader; config registry
├── constants/          # permissions (PERMS), roles, cache namespaces
├── core/               # kernel, never domain code: errors/, http/, validation/, context/,
│                       # security/ (guards, guard-chain.ts, ports.ts, markers, redact), interceptors/, logging/, hash
├── db/                 # prisma.service.ts (the one client), tx.ts (withTx, advisory locks), query-utils.ts
├── events/             # outbox writer, relay, consumer registry
├── infra/              # redis, cache facade, storage drivers, mail
├── integrations/       # external providers (clients, provider→domain mappers)
<!-- IF:modules.jobs -->
├── jobs/               # scheduler + defineJob registry
<!-- /IF -->
<!-- IF:modules.queues -->
├── queues/             # BullMQ producers and workers
<!-- /IF -->
<!-- IF:modules.realtime -->
├── realtime/           # channels, publishers
<!-- /IF -->
├── generated/prisma/   # Prisma client output (gitignored)
└── modules/            # one folder per domain = one Nest module (domain map below)
```

## Import aliases (`package.json` `imports`)

<!-- fill from discovery: copy the real map from package.json "imports"; keep conditional targets -->

Conditional targets: the `development` condition resolves to `src/`; `default` (compiled prod) resolves to `dist/`. Specifiers always end in `.js`, even in dev where the file on disk is `.ts` (NodeNext resolution).

```ts
import { success } from "#core/http/response.js";
import { PrismaService } from "#db/index.js";
```

| Alias | Dev (`development`) | Prod (`default`) |
|-------|---------------------|------------------|
| `#core/*` | `./src/core/*` | `./dist/core/*` |
| `#config/*` | `./src/config/*` | `./dist/config/*` |
| `#db/*` | `./src/db/*` | `./dist/db/*` |
| `#constants/*` | `./src/constants/*` | `./dist/constants/*` |
| `#modules/*` | `./src/modules/*` | `./dist/modules/*` |
| `#infra/*` | `./src/infra/*` | `./dist/infra/*` |
| `#jobs/*` | `./src/jobs/*` | `./dist/jobs/*` |
| `#integrations/*` | `./src/integrations/*` | `./dist/integrations/*` |
| `#generated/*` | `./src/generated/*` | `./dist/generated/*` |

## Entry points

<!-- fill from discovery: every process entry + what it starts; add worker/scheduler entries if multi-process -->

- `{{ENTRY_FILE}}`: builds the role's app, refuses a route that breaks the contract (`backend/routing-and-validation.md`), listens on `{{HTTP_PORT}}`, holds the one signal handler (`operations/health-and-shutdown.md`)
- `src/instrument.ts`: observability bootstrap; loaded via `node --import` BEFORE any app module; never imported by app code (`logging/observability.md`)

## Request flow (one-liner)

```text
HTTP → helmet → cors → cookie → onRequest context → preValidation NUL strip
     → API_GUARD_CHAIN → interceptors → @Validated → controller
     → any throw → GlobalExceptionFilter
```

Detail: `architecture/request-flow.md` · catalog: `backend/middlewares.md`

## Database summary

<!-- fill from discovery: counts are COUNTED from the schema, never guessed; a new project says no models yet -->

- **{{ORM_NAME}}** on {{DB_ENGINE}}: {{MODEL_COUNT}} models, {{MIGRATION_COUNT}} migrations
- One client: `PrismaService`, composed `softDelete → queryLogging`; tx helpers in `#db/tx`
- Soft delete (`deletedAt`) on: <!-- fill from discovery: list models -->
- `{{PUBLIC_ID_FIELD}}` is the external identity: exposed as `id` in every DTO
- Catalog: `database/orm-models.md`

## Process topology

<!-- fill from discovery: containers/PM2/single process; which process runs scheduler, workers -->

- {{PROCESS_TOPOLOGY}}: detail in `architecture/process-roles.md` (multi-process only)

## Scripts overview

<!-- fill from discovery: script groups (bootstrap/seed/sync/maintenance), one line each -->

- Detail: `operations/scripts.md`

## Domain map

<!-- fill from discovery: one row per business domain -->

| Domain | Module | Notes |
|--------|--------|-------|
| **auth / user** | `identity` | sessions, tokens, account flows |
| **{{DOMAIN_A}}** | … | … |
| **{{DOMAIN_B}}** | … | … |

See also: [architecture/folder-structure.md](architecture/folder-structure.md) · [architecture/request-flow.md](architecture/request-flow.md) · [database/orm-models.md](database/orm-models.md)
