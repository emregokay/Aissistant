# Production environment

Deploy topology, mandatory boot guards, and operational runbook essentials. Docker is the
default deploy model; PM2-on-VM is the documented alternative at the bottom. Everything
here must match the actual deploy config — update both together.

## Deploy model (Docker — default)

- One immutable image per release, tagged with the git SHA, built by CI
  (`../operations/ci-cd.md`); image conventions live in `../operations/docker.md`.
- One container runs the one process (`PROCESS_ROLE=api`); it also starts the scheduler when the
  backend has scheduled jobs.
- Deploy sequence — **migrate, then swap**:

```bash
# 1. One-shot migration job from the SAME release image — BEFORE any rollout
docker run --rm --env-file /etc/planlayici/prod.env "$IMAGE" npx prisma migrate deploy
# 2. Rolling swap of app containers, each gated on GET /ready returning 200
# 3. Rollback = redeploy the previous SHA tag (schema stays — see ../database/migrations.md)
```

HARD RULE: never `prisma db push` in production — versioned `migrate deploy` only.

## Required env guards at boot

`src/main.ts` fail-fasts (`process.exit(1)`) in production when:

- Required secrets missing or too weak (`JWT_SECRET`, refresh secret, reauth secret —
  minimum length enforced in `#config/env`'s Zod schema).
- `DATABASE_URL` unreachable within the connect timeout.
- Node version below the supported floor (`26`).

Mandatory env: `NODE_ENV=production`, `DATABASE_URL` (with explicit pool params:
`connection_limit`, `pool_timeout`), `CORS_ORIGINS`, and per container `PROCESS_ROLE`, `PORT`
and its role's `FORCE_EXIT_MS`. Full env contract:
`../standards/configuration-and-env.md`.

## Scaling notes

- **DB pool sizing:** every instance opens its own pool — `total = instances ×
  connection_limit`; keep the total well under the database `max_connections` (rule of
  thumb: `connection_limit = (max_conn - 20) / instance_count`).
- The one process stays at 1 instance while it runs the scheduler (advisory locks are the
  backstop, not the plan); it scales horizontally once its jobs move to a `worker` role.
- HARD RULE: Redis is mandatory once the api runs 2+ instances (shared cache
  invalidation + rate-limit counters). `CACHE_DRIVER=memory` at 2+ instances is a bug.
- OS tuning for high connection counts: raise `nofile` limits and TCP backlog before
  they bite.

## Logs & rotation

- Containers log JSON to stdout/stderr; rotation is the log driver's job
  (`--log-opt max-size=50m --log-opt max-file=5`) or the platform's.
- VM/PM2 deployments write `app.log` (info) + `error.log` with size/age rotation
  (pm2-logrotate or logrotate).
- Sensitive fields are auto-redacted by the logger (`../logging/logger.md`).

## Health, readiness & shutdown

Probe endpoints, payload rules, and the canonical graceful-shutdown sequence live in
`../operations/health-and-shutdown.md`. Deploy tooling gates traffic on `/ready`.

## Alternative: PM2 on a VM

One app in `ecosystem.config.cjs`, `PROCESS_ROLE=api`; `pm2 reload planlayici-api` is zero-downtime (`wait_ready`).

PM2 signal semantics (SIGINT, `kill_timeout`, `wait_ready`) are covered in
`../operations/health-and-shutdown.md`. The deploy sequence is unchanged: `npx prisma
migrate deploy` before any restart.

## Go-live checklist

- [ ] Seeded admin password rotated
- [ ] Demo seed scripts never run against prod
- [ ] Risky pipeline/messaging flags enabled deliberately, one by one
- [ ] Exactly one scheduler process/container
- [ ] Migrations applied before rollout; previous image tag kept for rollback
- [ ] Image runs as non-root; no secrets baked into layers (`../operations/docker.md`)
- [ ] HTTPS termination + HSTS; secure cookies; CORS locked to real origins
- [ ] Log rotation active; error alerting wired (Sentry DSN set)
- [ ] Outbox lag alert wired on `outbox_oldest_pending_age_seconds` (`../logging/observability.md`)
- [ ] A static panel's host serves HTTP/2 or 3 (`http2 on;` on nginx ≥ 1.25.1), gzip or brotli on css, js, json and svg, `immutable` on hashed assets, `no-cache` on `index.html`; the protocol column in DevTools confirms it. A wave of about 55 chunks queues on six HTTP/1.1 connections: one cold phone load read 3.1 s over HTTP/1.1 and 1.7 s over HTTP/2

See also: [../operations/docker.md](../operations/docker.md), [../operations/ci-cd.md](../operations/ci-cd.md),
[../operations/health-and-shutdown.md](../operations/health-and-shutdown.md),
[../standards/configuration-and-env.md](../standards/configuration-and-env.md),
[../security/rate-limit.md](../security/rate-limit.md).
