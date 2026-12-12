# Process roles

> Template note (delete on generation): generate this doc only when the project runs more than one process type in production (`backend.multi_process`): the api and the worker, or a dedicated `ws` role. Single-process deployments: state that explicitly in [environments/prod.md](environments/prod.md) and skip this doc.

One codebase, one image, one entry `{{ENTRY_FILE}}`, one role per process ({{PROCESS_TOPOLOGY}}). `PROCESS_ROLE` in
the process's env file says what it is: `src/config/env.ts` parses it with no default and refuses a process without
one, and `{{ENTRY_FILE}}` boots that role's root module. Nothing else decides what runs, and no subsystem has a flag.

## Roles

| `PROCESS_ROLE` | Process and container | Instances | Port | Root module | Runs |
|---|---|---|---|---|---|
| `api` | `{{PROJECT_SLUG}}-api` | N, per CPU budget | `PORT`, default {{HTTP_PORT}} | `ApiModule` | The REST API: the guard chain and every route |
| `worker` | `{{PROJECT_SLUG}}-worker` | 1 | `PORT`, default {{HTTP_PORT}} + 2, loopback probes only | `WorkerModule` | The scheduler, the outbox relay, mail, backups, queue consumers |
<!-- IF:modules.realtime=ws -->
| `ws` | `{{PROJECT_SLUG}}-ws` | 1; more need the Redis adapter and sticky sessions | {{WS_PORT}} | its own | WebSocket and realtime bridging ([infrastructure/realtime.md](infrastructure/realtime.md)) |
<!-- /IF -->
<!-- IF:modules.ops.agent -->
| `agent-gateway` | `{{PROJECT_SLUG}}-agent-gateway` | 1 | loopback, behind the reverse proxy | its own | The agent's routes only, under its own OS user and database role (`domain/agent-protocol.md`) |
<!-- /IF -->

- `PROCESS_ROLES` in `src/config/env.ts` lists exactly these rows; the core modules ship `api` and `worker`. A new role
  adds its entry there, its `REQUIRED` keys, its root module and its start in `{{ENTRY_FILE}}`, in one change.
- Each role has its own env file (`deploy/env.<role>.example`), its own database user
  ([database/roles-and-probes.md](database/roles-and-probes.md)) and its own required keys: a secret the role does not
  need is absent ([examples/core-modules/config-env-and-registry.md](examples/core-modules/config-env-and-registry.md)).
- Every role's env file sets `PORT`, so a probe never guesses the role's default.
- Dev runs the same roles: `npm run dev` is the api, `npm run dev:worker` the worker. No `mixed` role exists.

## Reading the role

`env.PROCESS_ROLE` from `#config/env` is the only read. The logger stamps it as `role` on every line, and the pool
names its connections `{{PROJECT_SLUG}}-<role>` in `pg_stat_activity`. Optionally give each process a boot identity
(`pid`, random `bootId`, monotonic `seq`): a dedup key for cross-process event buses.

HARD RULE: no code path branches on hostname, container name, instance count or a per-subsystem env flag to decide what runs; `env.PROCESS_ROLE` decides.

## What runs where

1. The api runs N instances: work that must not run N times belongs in the worker or claims through `withJobLock`
   ([database/transactions.md](database/transactions.md)).
2. The scheduler, the outbox relay and every background loop start only in the worker; the api never installs a cron.
   A process that must not schedule is another role, never a worker with a flag.
3. The worker has no Fastify app and no route table: its loopback listener on `PORT` serves the probes
   ([operations/health-and-shutdown.md](operations/health-and-shutdown.md) §Probes on non-HTTP roles). Until its start
   is written in `{{ENTRY_FILE}}`, `PROCESS_ROLE=worker` refuses to boot rather than serve the API.

## A role that omits a module has empty registries

A worker root module that leaves out business modules leaves every registry those modules fill on load
empty there: jobs, ledger sources, approval summarizers, declared context fields, event consumers. Four
silent failures shared this cause. Feed such a registry from a constant imported by both roles, or call an
explicit loader at the start of each worker run; a boot smoke test per role asserts the registries are not empty.

## Zero-downtime reload

- Process manager config: `wait_ready: true` + a listen timeout. The api calls `process.send("ready")` after it
  listens; the worker sends it at the end of its bootstrap (otherwise the manager times out).
- `pm2 reload {{PROJECT_SLUG}}-api` (or equivalent) keeps the old instance serving until the new one signals ready.

## Docker mode

Default deploy: one role per container, same image. `PROCESS_ROLE` in each service's env file selects the role: scale
the `api` service horizontally, keep `worker` at `replicas: 1`. PM2-on-VM (the documented alternative) expresses the
same table as one ecosystem app entry per role. See [operations/docker.md](operations/docker.md).

## Shutdown — multi-role notes only

The graceful-shutdown sequence (signal handling, close order, force-exit timer) is normative in
[operations/health-and-shutdown.md](operations/health-and-shutdown.md) — do not restate it. Role-specific additions:

- Worker: hand off or checkpoint long-running work FIRST (mark running jobs as paused/resumable so a watchdog
  recovers them after restart), then stop schedulers and release job locks.
<!-- IF:modules.realtime=ws -->
- `ws`: close the WS server after HTTP stops accepting, so clients get a clean close frame and reconnect against the
  new instance.
<!-- /IF -->
- Roll roles one at a time — worker first, api last — so schedulers never run twice and the API stays up throughout.
- Process manager `kill_timeout` per role: [operations/health-and-shutdown.md](operations/health-and-shutdown.md)
  §Force-exit timer and grace period — per role.

See also: [operations/health-and-shutdown.md](operations/health-and-shutdown.md), [operations/docker.md](operations/docker.md),
<!-- IF:modules.jobs -->
[jobs/scheduler.md](jobs/scheduler.md),
<!-- /IF -->
<!-- IF:modules.realtime -->
[infrastructure/realtime.md](infrastructure/realtime.md),
<!-- /IF -->
[environments/prod.md](environments/prod.md).
