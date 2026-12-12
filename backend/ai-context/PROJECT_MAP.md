# Project Map (Planlayıcı)

> Repo root: `backend`. Monorepo `planlayici`: the sibling `mobile/` (Flutter) is the only client; what crosses the boundary lives in the root `ai-context/contracts.md`. Scaffolded 2026-12-12: the core modules run (`/health`, `/ready`, the error envelope) and the `identity` module signs the owner in (username + password, JWT pair, dev `X-Api-Key`); no domain module yet. Rows marked *planned* do not exist on disk.

## Top-level layout

| Path | Purpose |
|------|---------|
| `ai-context/` | AI context docs (start at INDEX.md) |
| `AGENTS.md`, `CLAUDE.md` | agent instructions |
| `package.json`, `package-lock.json`, `tsconfig.json` | pinned stack (Nest 12, Prisma 7, TS 6), `imports` aliases, strict NodeNext |
| `prisma/` | `schema.prisma` and `migrations/` (`20261212154501_init`, `20261212170000_auth`); `prisma/sql/` and seeds *planned* |
| `prisma.config.ts` | Prisma 7 config: the datasource URL lives here |
| `src/` | Application source (tree below) |
| `scripts/check/endpoint-coverage.ts` | builds the app without listening; fails on a route that breaks the contract |
| `scripts/bootstrap/owner.ts` | `npm run bootstrap:owner`: the one user from `OWNER_USERNAME` / `OWNER_PASSWORD`, idempotent |
| `tests/`, `vitest.config.ts` | Vitest: `global-setup.ts` (test database + Redis index 15), `helpers/`, `integration/identity.routes.test.ts`, `unit/env.test.ts` |
| `compose.dev.yml` | Dev PostgreSQL 18 (`127.0.0.1:5432`, named volume `pgdata`) + Redis 8 (`127.0.0.1:6379`) |
| `.env.example`, `.env` | every key `src/config/env.ts` reads; `.env` is gitignored, dev values |
| `.dev-keys/` | dev `AUDIT_CHAIN_KEY_FILE` / `KEK_FILE` (0400, gitignored) |
| `.nvmrc` | `26` |
| `.gitignore` | `node_modules`, `dist`, `src/generated`, `.dev-keys`, `.env*` |
| *planned* | `openapi/`, `deploy/`, `Dockerfile` |

## `src/` tree

```text
src/
├── main.ts             # createApp/buildApp + start(): api role only, the one signal handler
├── roles/api.module.ts # root module: DbModule, ConfigModule, IdentityModule, SystemModule + global filter/guards/interceptors
├── config/             # env.ts (the only process.env reader), secrets.ts, release.ts, config.module.ts (empty global)
├── constants/          # auth.ts (lockout, refresh race window, touch interval), pagination.ts, permissions.ts (placeholder PERMS)
├── core/               # hash.ts (argon2id), context/, errors/, http/ (response, @Returns), interceptors/ (idempotency, audit stand-in),
│                       # logging/, security/ (guards, rate limit, dev-api-key, guard-chain, endpoint-coverage, tokens, csrf, redact), validation/
├── db/                 # prisma.service.ts, db.module.ts, tx.ts, failure.ts, query-utils.ts, extensions/ (soft-delete, query-logging)
├── events/             # outbox.service.ts (writer only; no relay)
├── infra/              # redis.ts, cache/ (facade + namespaces)
├── generated/prisma/   # Prisma client output (gitignored)
├── types/fastify.d.ts
└── modules/
    ├── identity/       # POST auth/login, POST auth/refresh, DELETE sessions, GET me; binds SESSION_RESOLVER (SessionService),
    │                   # PERMISSION_SOURCE (AuthorizationService: every key), DETACHED_AUDIT (SecurityEventsService); bootstrapOwner
    ├── system/         # GET /health, GET /ready (outside /api/v1), migration readiness, shutdown flag
    └── users/          # index.ts + users.mapper.ts (publicUserSchema, meSchema)
```

*Planned, absent:* `instrument.ts`, `jobs/`, `integrations/`, worker role, all domain modules.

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

- `src/main.ts`: builds the api app, refuses a route that breaks the contract (`backend/routing-and-validation.md`), listens on `127.0.0.1:3000` (`PORT`), holds the one signal handler (`operations/health-and-shutdown.md`)
- `scripts/check/endpoint-coverage.ts`: `npm run check:endpoint-coverage`
- `scripts/bootstrap/owner.ts`: `npm run bootstrap:owner`
- `src/instrument.ts`: *planned* (observability bootstrap)

## Request flow (one-liner)

```text
HTTP → helmet → cors → cookie → onRequest context → preValidation NUL strip
     → API_GUARD_CHAIN → interceptors → @Validated → controller
     → any throw → GlobalExceptionFilter
```

Detail: `architecture/request-flow.md` · catalog: `backend/middlewares.md`

## Database summary

- **Prisma** on PostgreSQL: 5 models (`User`, `Session`, `SecurityEvent`, `SystemConfig`, `OutboxEvent`), 3 enums, 2 migrations (`init`, `auth`); idempotency, rate-limit and lockout counters live in Redis
- One client: `PrismaService`, composed `softDelete → queryLogging`; tx helpers in `#db/tx`
- Soft delete (`deletedAt`) on: none (`SOFT_DELETE_MODELS` is empty)
- `publicId` is the external identity: exposed as `id` in every DTO
- Catalog: `database/orm-models.md`

## Process topology

One container, one process (`api`); no worker and no scheduler yet.

- api: detail in `architecture/process-roles.md` (multi-process only)

## Scripts overview

`package.json` scripts: `dev` (SWC register + `node --watch`, api role), `build` (`prisma generate && tsc`), `start` (`node dist/main.js`), `typecheck`, `db:generate`, `db:migrate` (`prisma migrate dev`), `db:deploy` (`migrate deploy`), `check:endpoint-coverage`, `bootstrap:owner` (idempotent owner account), `test` (`vitest run`; needs `compose.dev.yml` up; 16 tests).

- Detail: `operations/scripts.md`

## Domain map

Planned, one Nest module per domain (`modular-monolith`); none exists yet.

| Domain | Module | Notes |
|--------|--------|-------|
| **auth / user** | `identity` | **live:** single user, username + password, JWT access + refresh (rotation, reuse detection), dev `X-Api-Key`, `GET /me`; planned: user settings and targets |
| **planning** | `planning` | weeks, time blocks (planned vs done, category), daily check-ins (sleep, water, energy, mood), weekly goals and review |
| **tasks** | `tasks` | tasks and projects (status, priority, due date, completion date) |
| **course** | `course` | course info, deadlines with weight and score, topic plan |
| **workouts** | `workouts` | exercise catalog, program A/B/C, sessions and sets, progress read models |
| **nutrition** | `nutrition` | meals (protein, kcal), body measurements |
| **notes** | `notes` | notes by area and project, action flag |
| **sync** | `sync` | offline-first pull/push for the mobile outbox (cursor + idempotency keys) |

See also: [architecture/folder-structure.md](architecture/folder-structure.md) · [architecture/request-flow.md](architecture/request-flow.md) · [database/orm-models.md](database/orm-models.md)
