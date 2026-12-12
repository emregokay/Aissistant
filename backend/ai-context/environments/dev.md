# Development environment

Local setup from clean checkout to a running API. Dev defaults intentionally differ from
prod (verbose logs, relaxed limits, the scheduler only where you start it) — the differences are
listed here, not accidental.

## Prerequisites

- Node.js 26+ (match the `engines` field in `package.json`)
- Docker + Docker Compose (runs PostgreSQL, Redis, Mailpit locally — no host installs)
- Optional: a remote dev `DATABASE_URL` instead of the compose database

## Bootstrap

```bash
cd backend
docker compose -f compose.dev.yml up -d   # postgres + redis + mailpit (see ../operations/docker.md)
cp .env.example .env                      # fill DATABASE_URL + secrets + key files (.dev-keys/, 0400); 5432 taken → PG_HOST_PORT
npm install
set -a && . ./.env && set +a              # scripts read process.env; nothing loads .env for them
npx prisma generate                       # src/generated/prisma is gitignored: first run after a clone
npx prisma migrate deploy                 # = npm run db:deploy
npm run bootstrap:owner                   # idempotent: the one user from OWNER_USERNAME / OWNER_PASSWORD
npm run seed                              # exercise catalog + A/B/C program (idempotent)
npm run dev                               # SWC register, node --watch → http://localhost:3000 (/health, /ready; API /api/v1)
```

`npm run dev` runs the `api` role and `npm run dev:worker` the `worker` role, each with file-watch restart through `node --watch` and the SWC register, never `tsx` ([../architecture/nestjs-mapping.md](../architecture/nestjs-mapping.md)). Prod runs compiled `dist/` only.
Outbound email in dev lands in Mailpit: UI at `http://localhost:8025`, SMTP on `1025`.

## Dev-specific env

| Variable | Suggested | Why |
|----------|-----------|-----|
| `NODE_ENV=development` | required | verbose errors, colored console logs, every-op timing logs |
| `RATE_LIMIT_ADMIN_SKIP_DEV=1` | default on | admin UIs fire many parallel requests |
| `CORS_ORIGINS` | local frontend origin(s) | e.g. `http://localhost:5173` |
| `MAIL_HOST=localhost` / `MAIL_PORT=1025` | default | route email through Mailpit, never a real provider |
| `DEV_API_KEY` | `pdk_` + 43 random URL-safe chars | `X-Api-Key` signs the simulator in as the owner; refused in production (`../security/auth.md`) |

All env is read only through `#config/env` (see `../standards/configuration-and-env.md`).
Risky subsystems (ingestion, outbound email/push) are **off** after bootstrap; enable each
explicitly via the runtime config when needed.

## Database strategy

- Prefer versioned migrations even locally (`migrate deploy` / `migrate dev`).
- Fast schema experiments: `npm run db:sync` (schema push) — throwaway local DBs only, never shared.
- `bootstrap:owner` is idempotent — re-run safely after resets; a changed `OWNER_PASSWORD` re-hashes and revokes every session.
- Demo/analytics seed data is a separate opt-in script, never part of bootstrap
  (`../operations/scripts.md`).

## Seeded data

Document what bootstrap creates: default roles + permissions, one admin user (change the
seeded password immediately), config defaults, and any reference/master data. Anything
else is opt-in seeding.

## Logs & debugging

- Console logs colored; every service op logs duration in dev (`../logging/performance.md`).
- Correlate with the `x-request-id` header echoed on every response.

## Common pitfalls

| Symptom | Fix |
|---------|-----|
| CORS error from frontend | backend `.env` → `CORS_ORIGINS` includes the frontend origin |
| 429s while clicking around admin | dev admin rate-limit skip not enabled |
| Background feature "does nothing" | its runtime config flag is off (bootstrap default) — check config diagnostics |
| Schema drift error | run `migrate status`; reset the local DB rather than editing migrations |
| `ECONNREFUSED 5432` / `6379` | compose stack not up (`docker compose -f compose.dev.yml up -d`) or a host port conflict |

See also: [../operations/docker.md](../operations/docker.md),
[../standards/configuration-and-env.md](../standards/configuration-and-env.md), [prod.md](prod.md).
