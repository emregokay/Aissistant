# Project Map (Planlayıcı)

> Repo root: `backend`. Monorepo `planlayici`: the sibling `mobile/` (Flutter) is the only client; what crosses the boundary lives in the root `ai-context/contracts.md`. No code yet (2026-12-12): every row below is the target layout, created at scaffold, and this file is corrected to reality in the scaffold task.

## Top-level layout

| Path | Purpose |
|------|---------|
| `ai-context/` | AI context docs (start at INDEX.md) |
| `prisma/` | Prisma schema, `prisma/migrations`, `prisma/sql/` invariants and roles, seeds |
| `prisma.config.ts` | Prisma 7 config: the datasource URL lives here |
| `src/` | Application source (tree below) |
| `tests/` | Vitest: `unit/`, `integration/`, `fences/`, `factories/`, `helpers/`, Testcontainers globalSetup |
| `openapi/` | Committed `openapi.json`; CI re-exports it and fails on diff |
| `scripts/` | CLI and maintenance scripts (inventory: `operations/scripts.md`) |
| `deploy/` | `env.<role>.example`: placeholders, never values |
| `Dockerfile` | Multi-stage image (deps → build → runtime): `operations/docker.md` |
| `compose.dev.yml` | Dev PostgreSQL + Redis services |
| `.nvmrc` | `26` |
| `src/main.ts` | The one process entry; `PROCESS_ROLE` picks the root module |

## `src/` tree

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
├── generated/prisma/   # Prisma client output (gitignored)
└── modules/            # one folder per domain = one Nest module (domain map below)
```

## Import aliases (`package.json` `imports`)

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

- `src/main.ts`: builds the role's app, refuses a route that breaks the contract (`backend/routing-and-validation.md`), listens on `3000`, holds the one signal handler (`operations/health-and-shutdown.md`)
- `src/instrument.ts`: observability bootstrap; loaded via `node --import` BEFORE any app module; never imported by app code (`logging/observability.md`)

## Request flow (one-liner)

```text
HTTP → helmet → cors → cookie → onRequest context → preValidation NUL strip
     → API_GUARD_CHAIN → interceptors → @Validated → controller
     → any throw → GlobalExceptionFilter
```

Detail: `architecture/request-flow.md` · catalog: `backend/middlewares.md`

## Database summary

- **Prisma** on PostgreSQL: 0 models, 0 migrations
- One client: `PrismaService`, composed `softDelete → queryLogging`; tx helpers in `#db/tx`
- Soft delete (`deletedAt`) on: none yet
- `publicId` is the external identity: exposed as `id` in every DTO
- Catalog: `database/orm-models.md`

## Process topology

One container, one process (`api`); no worker and no scheduler yet.

- api: detail in `architecture/process-roles.md` (multi-process only)

## Scripts overview

No scripts yet; the first planned group is `seed` (exercise catalog, a demo week).

- Detail: `operations/scripts.md`

## Domain map

Planned, one Nest module per domain (`modular-monolith`); none exists yet.

| Domain | Module | Notes |
|--------|--------|-------|
| **auth / user** | `identity` | Sign in with Apple, JWT access + refresh, device sessions, user settings and targets |
| **planning** | `planning` | weeks, time blocks (planned vs done, category), daily check-ins (sleep, water, energy, mood), weekly goals and review |
| **tasks** | `tasks` | tasks and projects (status, priority, due date, completion date) |
| **course** | `course` | course info, deadlines with weight and score, topic plan |
| **workouts** | `workouts` | exercise catalog, program A/B/C, sessions and sets, progress read models |
| **nutrition** | `nutrition` | meals (protein, kcal), body measurements |
| **notes** | `notes` | notes by area and project, action flag |
| **sync** | `sync` | offline-first pull/push for the mobile outbox (cursor + idempotency keys) |

See also: [architecture/folder-structure.md](architecture/folder-structure.md) · [architecture/request-flow.md](architecture/request-flow.md) · [database/orm-models.md](database/orm-models.md)
