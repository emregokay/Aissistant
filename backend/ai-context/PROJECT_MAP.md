# Project Map (Planlayıcı)

> Repo root: `backend`. Monorepo `planlayici`: the sibling `mobile/` (Flutter) is the only client; what crosses the boundary lives in the root `ai-context/contracts.md`. Scaffolded 2026-12-12: the core modules run (`/health`, `/ready`, the error envelope) and the `identity` module signs the owner in (username + password, JWT pair, dev `X-Api-Key`); six domain modules own the 14 syncable entities and the `sync` module serves them through `GET /sync/pull` and `POST /sync/push`. Rows marked *planned* do not exist on disk.

## Top-level layout

| Path | Purpose |
|------|---------|
| `ai-context/` | AI context docs (start at INDEX.md) |
| `AGENTS.md`, `CLAUDE.md` | agent instructions |
| `package.json`, `package-lock.json`, `tsconfig.json` | pinned stack (Nest 12, Prisma 7, TS 6), `imports` aliases, strict NodeNext |
| `prisma/` | `schema.prisma` and `migrations/` (`20261212154501_init`, `20261212170000_auth`, `20261212190000_domain`); `prisma/sql/` *planned* |
| `prisma.config.ts` | Prisma 7 config: the datasource URL lives here |
| `src/` | Application source (tree below) |
| `scripts/check/endpoint-coverage.ts` | builds the app without listening; fails on a route that breaks the contract |
| `scripts/bootstrap/owner.ts` | `npm run bootstrap:owner`: the one user from `OWNER_USERNAME` / `OWNER_PASSWORD`, idempotent |
| `scripts/seed/` | `npm run seed`: `domain.ts` pushes the exercise catalog + A/B/C program (`workout-program.ts`) as the owner, idempotent |
| `tests/`, `vitest.config.ts` | Vitest: `global-setup.ts` (test database + Redis index 15), `helpers/`, `integration/identity.routes.test.ts`, `integration/sync.routes.test.ts`, `unit/env.test.ts`, `unit/sync/sync-entity.test.ts` |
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
├── constants/          # auth.ts (lockout, refresh race window, touch interval), pagination.ts, permissions.ts (placeholder PERMS),
│                       # sync.ts (entity wire names, push cap 100, pull limit 200/500)
├── core/               # hash.ts (argon2id), ids.ts (UUID v7), sync/ (SyncEntity port + wire codec), context/, errors/, http/, interceptors/ (idempotency, audit stand-in),
│                       # logging/, security/ (guards, rate limit, dev-api-key, guard-chain, endpoint-coverage, tokens, csrf, redact), validation/
├── db/                 # prisma.service.ts, db.module.ts, tx.ts, failure.ts, query-utils.ts, change-seq.ts, syncable.ts (generic syncable table),
│                       # extensions/ (soft-delete, query-logging)
├── events/             # outbox.service.ts (writer only; no relay)
├── infra/              # redis.ts, cache/ (facade + namespaces)
├── generated/prisma/   # Prisma client output (gitignored)
├── types/fastify.d.ts
└── modules/
    ├── identity/       # POST auth/login, POST auth/refresh, DELETE sessions, GET me; binds SESSION_RESOLVER (SessionService),
    │                   # PERMISSION_SOURCE (AuthorizationService: every key), DETACHED_AUDIT (SecurityEventsService); bootstrapOwner
    ├── planning/ tasks/ course/ workouts/ nutrition/ notes/ expenses/
    │                   # one module each: <d>.schema.ts (Zod entity defs), <d>.mapper.ts (record schemas), <d>.repository.ts,
    │                   # <d>.sync.ts (exported *Sync port provider), <d>.module.ts, index.ts; no routes
    ├── sync/           # GET sync/pull, POST sync/push (@Idempotent); SyncRegistry built from the six *Sync providers
    ├── system/         # GET /health, GET /ready (outside /api/v1), migration readiness, shutdown flag
    └── users/          # index.ts + users.mapper.ts (publicUserSchema, meSchema)
```

*Planned, absent:* `instrument.ts`, `jobs/`, `integrations/`, worker role, read-model routes (progress, weekly summary, panel).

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
- `scripts/seed/domain.ts`: `npm run seed`
- `src/instrument.ts`: *planned* (observability bootstrap)

## Request flow (one-liner)

```text
HTTP → helmet → cors → cookie → onRequest context → preValidation NUL strip
     → API_GUARD_CHAIN → interceptors → @Validated → controller
     → any throw → GlobalExceptionFilter
```

Detail: `architecture/request-flow.md` · catalog: `backend/middlewares.md`

## Database summary

- **Prisma** on PostgreSQL: 21 models (identity 4 incl. `UserSettings`, 14 syncable entities, `SyncCounter`, `OutboxEvent`, `SystemConfig`), 18 enums, 3 migrations (`init`, `auth`, `domain`); idempotency, rate-limit and lockout counters live in Redis
- One client: `PrismaService`, composed `softDelete → queryLogging`; tx helpers in `#db/tx`
- Soft delete (`deletedAt`) on: the 14 syncable entities (`SOFT_DELETE_MODELS`); sync reads them with `withDeleted`
- `id` (UUID v7) is the external identity; syncable rows get it from the device, never from the server
- Catalog: `database/orm-models.md`

## Process topology

One container, one process (`api`); no worker and no scheduler yet.

- api: detail in `architecture/process-roles.md` (multi-process only)

## Scripts overview

`package.json` scripts: `dev` (SWC register + `node --watch`, api role), `build` (`prisma generate && tsc`), `start` (`node dist/main.js`), `typecheck`, `db:generate`, `db:migrate` (`prisma migrate dev`), `db:deploy` (`migrate deploy`), `check:endpoint-coverage`, `bootstrap:owner` (idempotent owner account), `seed` (exercise catalog + A/B/C program, idempotent), `test` (`vitest run`; needs `compose.dev.yml` up; 31 tests).

- Detail: `operations/scripts.md`

## Domain map

One Nest module per domain (`modular-monolith`). Domain modules have no routes yet: every write and read goes through `sync`, which reaches them only through their exported `*Sync` providers (`SyncEntity` port).

| Domain | Module | Notes |
|--------|--------|-------|
| **auth / user** | `identity` | **live:** single user, username + password, JWT access + refresh (rotation, reuse detection), dev `X-Api-Key`, `GET /me`; planned: user settings and targets |
| **planning** | `planning` | **live (sync):** weeks (focus + review), time blocks (planned vs done, category), daily check-ins, weekly goals |
| **tasks** | `tasks` | **live (sync):** tasks and projects (status, priority, due date, completion instant) |
| **course** | `course` | **live (sync):** deadlines with weight and score, topic plan; planned: course info, weighted grade read model |
| **workouts** | `workouts` | **live (sync):** exercise catalog, program A/B/C (seeded), workout sets; planned: progress and today's card |
| **nutrition** | `nutrition` | **live (sync):** meals (protein, kcal), body measurements |
| **notes** | `notes` | **live (sync):** notes by area and project, action, tags |
| **expenses** | `expenses` | **live (sync):** spending (date, money amount + currency, category, note) and the owner's own categories |
| **sync** | `sync` | **live:** pull (per-user change cursor, tombstones) and push (per-item transaction, `STALE_VERSION` server wins, `Idempotency-Key`); owns no table |

See also: [architecture/folder-structure.md](architecture/folder-structure.md) · [architecture/request-flow.md](architecture/request-flow.md) · [database/orm-models.md](database/orm-models.md)
