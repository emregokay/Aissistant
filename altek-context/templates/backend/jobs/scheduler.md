# Scheduler (registry-driven cron)

> Template note (delete on generation): generate this doc when `modules.jobs` is active. Discovery fills the catalog in [jobs/background-jobs.md](jobs/background-jobs.md) from the real registry.

All scheduled work is declared in one frozen registry object; the scheduler, the admin
panel, and CLI mirrors all read the same list.

HARD RULE: no ad-hoc `cron.schedule(...)` outside `startSchedulers()` — every scheduled
task is a `JOB_REGISTRY` entry.

## Activation

<!-- IF:backend.multi_process -->
The `worker` role starts the scheduler: its start in `{{ENTRY_FILE}}` calls `startSchedulers()`, and the `api`
never does ([architecture/process-roles.md](architecture/process-roles.md)). No env flag turns it on or off: a
process that must not schedule is another role.
<!-- /IF -->
<!-- IF:not backend.multi_process -->
The one process starts the scheduler: `{{ENTRY_FILE}}` calls `startSchedulers()` after the app listens. No env
flag turns it on or off.
<!-- /IF -->

Optionally run selected jobs once at boot with staggered delays (`triggeredBy: "boot"`).

## JOB_REGISTRY — single source

`src/jobs/registry.ts` (`#jobs/registry`) exports a frozen `JOB_REGISTRY`. Fields per entry:

| Field | Meaning |
|-------|---------|
| `key` | Unique id, `domain.action` style (e.g. `"orders.expire-stale"`) |
| `title`, `description` | Human labels for the admin UI |
| `group` | Domain grouping (e.g. `"maintenance" \| "sync" \| "analytics"`) |
| `cronEnv` | Env var name for the default cron (e.g. `ORDERS_EXPIRE_CRON`) |
| `scKey` | Runtime-config key for hot cron override (optional — see ../standards/configuration-and-env.md) |
| `cron` | Default expression resolved from `env` at import time; `""` = manual trigger only |
| `timezone` | IANA zone the cron fires in; default `env.APP_TIMEZONE` (validated in `#config/env`); a `JobSchedule.timezone` override wins. Never the host's zone |
| `runFn` | `({ triggeredBy, runId }: { triggeredBy: TriggeredBy; runId: string }) => Promise<JobSummary>` — `runId` is the `JobRun` id, the run id of `systemContext` ([backend/services.md](backend/services.md) pattern 6) |
| `dangerous` | Admin UI shows a warning / confirm dialog |
| `schedulerEnabled` | `false` → never installed as cron, manual trigger only |

```ts
export type TriggeredBy = "cron" | "manual" | "boot";
export type JobSummary = Record<string, unknown>; // small JSON, persisted to JobRun.summary
```

Helpers: `listJobs()`, `getJob(key)`, `findJobsByScKey(scKey)`.

Standard rows every project starts with:

| Key | Purpose |
|-----|---------|
| `outbox.relay` | Drain the domain-event outbox (../architecture/domain-events-and-outbox.md) |
| `maintenance.retention-purge` | Hard-delete soft-deleted rows past retention (../database/soft-delete-and-retention.md) |

## Cron resolution + hot reload

Precedence, high to low (`resolveCronExpression`):

1. **`JobSchedule` DB row** — per-job admin override: `cron`, `enabled` (kill switch), `timezone`.
2. **Runtime config** (`scKey`) — if the project has the runtime config registry.
3. **Registry default** (`cron`, i.e. env fallback).

Hot reload: after a config change, `rescheduleByScKey(scKey)` stops and re-installs the
affected cron tasks — no restart.

## runJob — run lifecycle

`runJob(key, { triggeredBy, triggeredById })`:

1. In-flight guard: same key already running in this process → return the existing promise.
2. Persist a `JobRun` row as `RUNNING` (`jobKey`, `status`, `triggeredBy`, `durationMs`,
   `summary` JSON, `errorText`).
3. Execute `runFn({ triggeredBy, runId })` → update to `SUCCESS`/`FAILED` with duration and summary; keep an
   in-memory last-run cache for the admin list.
<!-- IF:modules.realtime -->
4. Publish run status events over realtime so the admin panel can watch live
   (../infrastructure/realtime.md — ephemeral UI ping, direct publish allowed).
<!-- /IF -->

<!-- IF:integrations.healthchecks -->
The wrapper around `runFn` pings start, success and failure; a job file never pings ([integrations/healthchecks.md](integrations/healthchecks.md)).

<!-- /IF -->
Cross-process uniqueness is NOT in `runJob`: jobs claim through `withJobLock` (below).

## Claim and lease

The lock serialises only the claim. A job's work runs with no lock held and no transaction open.

1. One short transaction (`retry: false`, 10 s): a transaction-scoped try-lock on `job:<key>`.
2. Close expired leases as `timed_out`. Skip while a live lease exists.
3. Insert the lease row: `lease_expires_at` = start + `timeoutSec` + 60 s; `scheduled_for` unique per key, so a tick runs once.
4. Commit, then run the work.

Overrun is reported, not killed. Definitions are pure and validated at import: key shape, IANA zone,
`timeoutSec` 1..3600, `touches`.

## After a failure

| Run | Calendar |
|---|---|
| Scheduled, failed | `next_run_at = min(next cron, now + backoff)`; backoff 5, 15, 60 minutes by consecutive failures |
| Manual, failed | Never moves the calendar |
| Unparsable cron | Postpones one hour and logs; never nulls the schedule |

A failure that does not advance re-runs every 20 s; a failure that jumps to the next cron skips a day.

## Silent drops

A job or consumer file nothing imports is dropped from the build, its schedule row is never created,
and nothing errors. One registry-index file imports them all, a wiring test asserts reachability, and
the process that starts the scheduler refuses to boot when a job key does not have exactly one handler.

## Manual trigger (admin) + cross-process dispatch

- `GET {{API_BASE}}{{ADMIN_PREFIX}}/jobs` — registry + effective schedule + last run.
- `POST {{API_BASE}}{{ADMIN_PREFIX}}/jobs/:key/trigger` — a dangerous key, so the step-up gate applies, + `@Audit`.
- `PATCH {{API_BASE}}{{ADMIN_PREFIX}}/jobs/:key/schedule` — `JobSchedule` override (reauth).

<!-- IF:backend.multi_process -->
The api does not run the job itself: the trigger publishes `{ key }` to Redis
pub/sub channel `jobs:trigger`; the worker subscribes, validates the key against
the registry, and calls `runJob`. Heavy work never blocks the api's event loop.
<!-- /IF -->
<!-- IF:not backend.multi_process -->
The one process runs the job: the trigger validates the key against the registry and calls `runJob` in the same
process.
<!-- /IF -->

## Time zone and the business day

- Every registry entry resolves an explicit `timezone` at import; a missing or non-IANA value
  fails the boot. A cron left in the host's zone moves silently when the host's zone or
  daylight-saving offset changes.
- The cron's zone decides only WHEN a job fires. A handler that needs "today" computes it in
  the business zone — `startOfBusinessDay(now, env.APP_TIMEZONE)` — never from `new Date()`,
  `toISOString().slice(0, 10)` or the host's local date. Whenever the local and UTC dates
  differ (after local midnight east of UTC, before it west of UTC), a run in that gap counts
  every deadline one day off — a manual run, which can start at any hour, and a scheduled one
  too: at UTC+3 a `30 2 1 * *` monthly job runs on the previous month's last UTC day.
- The handler counts days through the same day-boundary helper the API and write-time
  validation use for that rule, so the job's query bound and the `daysLeft` a client sees
  cannot disagree.
- Test day-boundary logic at fixed instants on both sides of local midnight, under at least
  two process `TZ` values (`UTC` and the business zone).

## Adding a new job

1. `src/jobs/<domain>/<name>.job.ts` — `export async function run<X>Job(...)` following
   the handler contract in ../queues/workers.md.
2. Registry entry (`key`, `group`, `cronEnv`, `scKey` if runtime-tunable, `timezone` when it
   differs from `APP_TIMEZONE`).
3. `.env.example` — the `*_CRON` variable, parsed in `#config/env`; register the config
   key if applicable.
4. Every job claims through `withJobLock`; add the file to the registry index.
5. Add a row to the catalog in [jobs/background-jobs.md](jobs/background-jobs.md).
<!-- IF:modules.multi_tenancy -->
6. Pick the handler's tenant shape — [architecture/multi-tenancy.md](architecture/multi-tenancy.md)
   §Work outside a request.
<!-- /IF -->

## Anti-patterns

- `cron.schedule(` anywhere outside `startSchedulers()`.
- `setInterval` for scheduled business work (interval loops are for watchdogs only —
  see background-jobs.md "Non-registry loops").
- Running job logic inside the admin trigger controller instead of dispatching.
- Fat `JobRun.summary` blobs — counts and failure ids only.
- A cron installed without a `timezone`.
- A handler deriving "today" from `new Date()` or a UTC date instead of the business-day helper.

See also: [jobs/background-jobs.md](jobs/background-jobs.md), [queues/architecture.md](queues/architecture.md),
[database/transactions.md](database/transactions.md),
<!-- IF:backend.multi_process -->
[architecture/process-roles.md](architecture/process-roles.md),
<!-- /IF -->
[architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md).
