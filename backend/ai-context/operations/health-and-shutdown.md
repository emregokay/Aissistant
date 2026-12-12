# Health & shutdown

Canonical home of probe endpoints and the graceful-shutdown sequence. Every process role
implements this identically; other docs (`../architecture/process-roles.md`,
`../environments/prod.md`) link here and never restate it.

## Probe endpoints

| Endpoint | Kind | Checks | Consumer |
|----------|------|--------|----------|
| `GET /health` | liveness | process up, event loop responsive — **zero dependency calls** | load balancer, Docker `HEALTHCHECK`, K8s livenessProbe |
| `GET /ready` | readiness | DB ping (`SELECT 1`), Redis ping (when configured), no pending migrations | deploy tooling, K8s readinessProbe |

- HARD RULE: `/health` never touches the DB, Redis, or any dependency — a dead DB must
  not make the orchestrator kill an otherwise healthy process (restart loops fix nothing).
- HARD RULE: both endpoints sit outside the global prefix, `RateLimitGuard` skips them, and they require no auth.
- HARD RULE: payloads are non-secret — status booleans, uptime, release SHA. Never
  config values, connection strings, or hostnames.

```ts
// src/modules/system/system.controller.ts
@Get("health") @Public() @HttpCode(200) @Returns(healthSchema)
health() { return success({ status: "ok", uptime: process.uptime() }); }

@Get("ready") @Public() @Returns(readySchema) @UseInterceptors(ProbeStatusInterceptor)   // the one status derived from a body: 503 when not ready
async ready() {
  const checks = { db: await pingDb(), redis: await pingRedis(), migrations: await migrationState() };
  const ok = checks.db && checks.redis && checks.migrations !== "pending" && !shuttingDown;
  return success({ status: ok ? "ready" : "unavailable", checks });
}
```

## Migration readiness

`migrationState()` compares the migrations applied in the database with those shipped in
`prisma/migrations` inside the image:

| State | Returns | `/ready` | Meaning |
|---|---|---|---|
| applied == shipped | `"ok"` | 200 | normal |
| image ships migrations not yet applied | `"pending"` | 503 | the migration job has not run — the rollout waits |
| database has migrations this image does not ship | `"ahead"` | 200; `MIGRATIONS_AHEAD` warn logged once | previous image after a rollback — expand/contract ([../database/migrations.md](../database/migrations.md)) keeps it valid for one release |

- Cache only an `"ok"` or `"ahead"` verdict. Re-evaluate `"pending"` at most every 10 s. A
  verdict computed once at boot leaves an instance that started before the migration job
  finished unready forever.
- HARD RULE: `"ahead"` never fails readiness. Failing it makes "rollback = redeploy the
  previous SHA" ([ci-cd.md](ci-cd.md)) abort at the readiness gate.


## Graceful shutdown sequence

The entry file keeps the single signal handler and its `env.FORCE_EXIT_MS` force-exit timer; after `/ready` → 503 it awaits `app.close()`, which runs `onModuleDestroy` → `beforeApplicationShutdown` → HTTP adapter close → `onApplicationShutdown`. Stop workers and schedulers in `onModuleDestroy`; flush and disconnect clients in `onApplicationShutdown`. Never also call `app.enableShutdownHooks()`: it adds a second listener that re-runs the same hooks concurrently. The steps below say what those hooks do, and all of them share the `FORCE_EXIT_MS` budget.

On `SIGTERM`/`SIGINT`, execute in this exact order:

1. Set `shuttingDown = true` → `/ready` returns 503 (balancer drains traffic).
2. `server.close()` — stop accepting; after a short drain window, `server.closeAllConnections()`
   to cut idle keep-alives and stuck sockets.
3. Stop schedulers and queue workers — `await worker.close()` waits for in-flight jobs.
4. Flush buffers: logger transports, OpenTelemetry exporter, `Sentry.close(2000)`.
5. Release session-level advisory locks explicitly (transaction-level ones die with
   their connection — `../database/transactions.md`).
6. Disconnect clients: `await db.$disconnect()`, `await redis.quit()`.
7. Arm the force-exit timer **before** step 2:
   `setTimeout(() => process.exit(1), env.FORCE_EXIT_MS).unref()`.

```ts
// src/main.ts — wiring
let shuttingDown = false;
async function shutdown(signal: string): Promise<void> {
  if (shuttingDown) return;
  shuttingDown = true;
  setTimeout(() => process.exit(1), env.FORCE_EXIT_MS).unref(); // hard stop < orchestrator grace (per-role table below)
  logger.info("SHUTDOWN_STARTED", { signal });
  server.close(() => logger.info("HTTP_CLOSED"));
  setTimeout(() => server.closeAllConnections(), 2_000).unref();
  await stopSchedulers();
  await stopWorkers();
  await flushTelemetry();
  await db.$disconnect();
  await redis.quit();
  process.exit(0);
}
process.on("SIGTERM", () => void shutdown("SIGTERM"));
process.on("SIGINT", () => void shutdown("SIGINT"));
```

## Force-exit timer and grace period — per role

| Role | `FORCE_EXIT_MS` | Orchestrator grace (`stop_grace_period` / `terminationGracePeriodSeconds` / PM2 `kill_timeout`) |
|---|---|---|
| `api` | 15 000 (env schema default) | 20 s |
| `worker`, and single-process deployments that run jobs or queue workers | the longest job's drain budget, ≥ 30 000 | `FORCE_EXIT_MS` + 5 s (e.g. 60 s) |

HARD RULE: every service sets its grace period explicitly and never relies on Docker's 10 s
default, and that grace period exceeds the role's `FORCE_EXIT_MS`. The process always exits
before it is SIGKILLed. A timer shorter than the drain budget kills the in-flight job that
`await worker.close()` is waiting for.

## SIGTERM semantics by platform

| Platform | Stop signal | Grace, then | Notes |
|----------|-------------|-------------|-------|
| Docker / K8s | `SIGTERM` | `SIGKILL` after grace | exec-form `CMD` required so node is PID 1 and receives the signal (`docker.md`); K8s endpoint removal races the signal — a `preStop` sleep of 3–5s closes the gap and counts against `terminationGracePeriodSeconds`, so add it to the grace above |
| PM2 | `SIGINT` (default) | `SIGKILL` after `kill_timeout` | handle **both** signals; set `kill_timeout` per role from the table above; `wait_ready: true` + `process.send("ready")` after `/ready` would pass makes `pm2 reload` zero-downtime |

## Anti-patterns

- Dependency pings inside `/health` — liveness must be dependency-free.
- `process.exit(0)` at the top of the signal handler — skips the drain and flush.
- No force-exit timer — a hung `$disconnect` leaves the container to be SIGKILLed
  mid-flush.
- Registering the handler per-role differently — the sequence is identical everywhere;
  roles only differ in which steps are no-ops.
- A migration check that requires applied == shipped exactly — a rollback to the previous
  SHA never becomes ready.

See also: [docker.md](docker.md), [ci-cd.md](ci-cd.md),
[../environments/prod.md](../environments/prod.md), [../database/migrations.md](../database/migrations.md),
[../database/transactions.md](../database/transactions.md).
