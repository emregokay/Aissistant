# Background jobs — catalog

> Template note (delete on generation): generate this doc when `modules.jobs` is active. Discovery must enumerate the real registry and emit one table row per job — counted from source, never guessed.

The complete job inventory, grouped by domain. Mechanics live in
[jobs/scheduler.md](jobs/scheduler.md); this doc answers "what runs, when, and where is it
configured".

## Three kinds of "job" — do not mix them up

| Kind | Mechanism | Example |
|------|-----------|---------|
| **Scheduled / triggerable** (`JOB_REGISTRY`) | `startSchedulers()` in the process that schedules → cron ([jobs/scheduler.md](jobs/scheduler.md) §Activation); `POST {{ADMIN_PREFIX}}/jobs/:key/trigger` → dispatch | `orders.expire-stale`, `outbox.relay` |
| **Admin script** (script-runner registry) | Allowlist in `src/admin/scripts/registry.ts` → spawned as a child process from the admin panel | `maintenance.dedupe-records` |
| **Manual / CLI only** | `npm run job:*` / `npm run sync:*` package scripts | long full-sync runs |

Call out exceptions in the catalog, e.g. "job file exists but is NOT
registered — CLI only" or "lives in the script runner, not in `{{ADMIN_PREFIX}}/jobs`".
These mismatches are the #1 source of agent confusion.

## Catalog format

One table per `group`. Columns: default cron is the effective value at registry import
time (env defaults included); empty = no cron, manual trigger only; a filled config key
means the cron can be overridden at runtime without restart.

```markdown
### Maintenance (`group: "maintenance"`)

| Key | Purpose | Default cron | Config key |
|-----|---------|--------------|------------|
| `outbox.relay` | Drain the domain-event outbox | `*/3 * * * * *` (six-field, seconds first) | — |
| `maintenance.retention-purge` | Hard-delete soft-deleted rows past retention | `45 3 * * *` | — |
| `orders.expire-stale` | Cancel unpaid orders older than TTL | `*/10 * * * *` | `jobs.ordersExpireCron` |
```

Conventions inside the table:

- Mark `schedulerEnabled: false` jobs (manual-only) with a "(manual)" note.
- Mark `dangerous: true` jobs — the admin UI shows extra confirmation for them.
- If jobs form a pipeline (A produces rows drained by B), state the flow above the table.
<!-- IF:integrations.healthchecks -->
- Mark a job with a dead-man check with its period and grace ([integrations/healthchecks.md](integrations/healthchecks.md)).
<!-- /IF -->

## Non-registry loops

List interval loops started directly from `{{ENTRY_FILE}}` (health broadcasts,
watchdogs) in a separate section — they are NOT cron jobs, do not appear in
`{{ADMIN_PREFIX}}/jobs`, and write no `JobRun` rows. Name the start function and its
interval env var.

## Admin triggering

- `GET {{API_BASE}}{{ADMIN_PREFIX}}/jobs` — list (registry + effective schedule + last run)
- `POST {{API_BASE}}{{ADMIN_PREFIX}}/jobs/:key/trigger` — reauth required; dispatched to the process that schedules ([jobs/scheduler.md](jobs/scheduler.md))
- `PATCH {{API_BASE}}{{ADMIN_PREFIX}}/jobs/:key/schedule` — cron/enabled/timezone override

## Keep-in-sync rule

HARD RULE: every registry change (new job, renamed key, changed default cron, group
move) updates the matching table row here in the same PR. Stale cron values in this doc
are worse than no doc.

See also: [jobs/scheduler.md](jobs/scheduler.md), [operations/scripts.md](operations/scripts.md),
[queues/architecture.md](queues/architecture.md).
