# Workers

What "worker" means in this project and the contract every background handler follows. Pair
with [queues/architecture.md](queues/architecture.md) (queue posture) — no durable queue means the forms below.

## Worker forms

1. **Cron job handler** — `run*Job()` functions under `src/jobs/**/*.job.ts`, installed
   by the scheduler (../jobs/scheduler.md).
2. **CLI process** — long-running syncs started via `npm run job:*` / `npm run sync:*`,
   throttled with concurrency env vars.
3. **In-process async** — rare fire-and-forget (email, cache invalidation); must never
   be used for work that has to survive a crash.
4. **Admin script runner** — maintenance scripts spawned as child processes from the admin
   panel, logged to a `ScriptRun` table, allowlisted in a registry (../jobs/background-jobs.md).

## Handler contract

```ts
// src/jobs/orders/expire-stale.job.ts
import { withJobLock } from "#db/tx.js";
import { env } from "#config/env.js";
import { systemContext } from "#core/context/request-context.js";
import { orderService } from "#services/orders/order.service.js";
import type { TriggeredBy, JobSummary } from "#jobs/registry.js";

export async function runExpireStaleOrdersJob(
  { triggeredBy, runId }: { triggeredBy: TriggeredBy; runId: string },
): Promise<JobSummary> {
  return withJobLock("orders.expire-stale", async () => {
    // feature-flag / kill-switch check first (runtime config registry)
    const summary = await orderService.expireStaleBatch(
      { batchSize: env.ORDERS_EXPIRE_BATCH_SIZE }, systemContext("job:orders.expire-stale", runId),
    );
    return summary;                 // small JSON — persisted to JobRun.summary
  });
}
```

<!-- IF:modules.multi_tenancy -->
Over tenant-owned data the same handler runs one tenant per slice, with the lock around the whole
loop ([architecture/multi-tenancy.md](architecture/multi-tenancy.md) §Work outside a request):

```ts
import { forEachTenant } from "#db/tenancy.js";

return withJobLock("orders.expire-stale", () =>
  forEachTenant("job:orders.expire-stale", runId, (ctx) =>   // ctx = systemContext(…, { tenantId })
    orderService.expireStaleBatch({ batchSize: env.ORDERS_EXPIRE_BATCH_SIZE }, ctx)));
```
<!-- /IF -->

- The handler receives `runId` (the `JobRun` id) and builds its `ctx` with
  `systemContext(source, runId)` — never by hand ([backend/services.md](backend/services.md) pattern 6).
- Handler returns a compact summary object (counts, ids of failures) — persisted with the run record.
- Handler throws on fatal error; the runner records `FAILED` + `errorText`. Per-item
  errors are caught, counted, and reported in the summary instead of aborting the batch.

## Idempotency

HARD RULE: every handler must be safe to run twice — upserts over inserts,
status-guarded updates (`WHERE status = 'NEW'`), deterministic batch selection. Assume
the previous run may have died mid-batch.

## Locking

Cross-process uniqueness via DB advisory lock (`withJobLock(key, fn)` — see
../database/transactions.md):

- Lock not acquired → return `{ skipped: "locked" }`, do not queue behind it.
- A watchdog releases stale locks held by dead processes (idle > 5 min).

## Retry semantics

- Cron model retries at **schedule granularity**: failed items get a status (`FAILED`)
  + retry counter + cooldown, and a dedicated retry job moves them back to `NEW` up to
  a max attempt count.
- Never retry inside a tight loop within the handler; let the schedule provide backoff.
- Queue-based workers: per-message retry/backoff/dead-letter is configured on the queue
  ([queues/architecture.md](queues/architecture.md)), not in handler code.

<!-- IF:modules.queues -->
## BullMQ worker contract

```ts
// src/queue/workers/email.worker.ts
import { Worker } from "bullmq";
import { QUEUES } from "../queues.config.js";

export const emailWorker = new Worker(QUEUES.emailSend.name, processEmailJob, {
  connection, concurrency: env.EMAIL_WORKER_CONCURRENCY,   // default 5
});
```

- Concurrency comes from an env var per worker — never a hardcoded number.
- Retry/backoff is declared with the queue in `queues.config.ts`; the handler only
  throws or returns.
- HARD RULE: `await worker.close()` is registered in the graceful-shutdown sequence
  (../operations/health-and-shutdown.md) so in-flight jobs drain before exit.
- DLQ: jobs failed beyond `attempts` stay in the failed set (`removeOnFail: false`); a
  registry job (`queues.dlq-sweep`) inspects them, emits an alert, and requeues or
  archives. A silent DLQ is an outage you find weeks later.
<!-- /IF -->

## Observability

- Every run persists a run record (status, duration, summary, error) — the admin panel
  and alerts read from it.
- Long batch runs write a heartbeat (timestamp on the run row) so an orphan-recovery
  watchdog can detect and reset runs whose process died.
- Wrap the inner service calls with `timeAsync` (../logging/performance.md); log with
  the job key as a stable op name.

## Anti-patterns

- Fire-and-forget (`void somePromise`) for work that must survive a crash.
- Retry loops with `setTimeout` inside a handler.
- `new Worker(` outside `src/queue/workers/`.
- Handlers that read a request or import HTTP shapes — workers are headless.

See also: [queues/architecture.md](queues/architecture.md),
<!-- IF:modules.jobs -->
[jobs/scheduler.md](jobs/scheduler.md),
<!-- /IF -->
[operations/scripts.md](operations/scripts.md), [operations/health-and-shutdown.md](operations/health-and-shutdown.md).
