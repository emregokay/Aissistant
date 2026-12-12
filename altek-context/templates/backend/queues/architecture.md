# Queues — architecture posture

This doc states explicitly whether the project has a durable message queue. Agents must
not assume queue infrastructure that doesn't exist, and must not hand-roll async
patterns when one does.

## Current state

<!-- IF:not modules.queues -->
> **There is no durable queue in this project.** Background work runs via the cron
> scheduler (../jobs/scheduler.md) + DB advisory locks; long CLI syncs run as separate
> manually-triggered processes. Fire-and-forget async (email sends, cache invalidation)
> happens in-process.

Misleading leftovers are flagged when found: an unused `#queue/*` or `#infra/queue` import alias, an
empty `src/queue/` folder, or a queue package in `package.json` that nothing imports.

<!-- /IF -->
<!-- IF:modules.queues -->
A durable queue exists.

**Default library: BullMQ** — Redis 7 is already in the stack (`REDIS_URL`), so a
durable queue costs no new infrastructure. **Documented alternative: pg-boss** when
Redis must stay optional — Postgres-only (`FOR UPDATE SKIP LOCKED` polling), and
enqueue is ACID: a job can be inserted in the same `withTx` transaction as the domain
write, which removes the need for an outbox hop on that path.

Where each item lives:

| Item | Where |
|------|-------|
| Broker + library + version | this section |
| Connection config keys (`REDIS_URL`, `QUEUE_PREFIX`, …) | `#config/env` — names only |
| Queue names + per-queue policy | `src/queue/queues.config.ts` (below) |
| Producers | `src/queue/producers/` — called from services, never controllers |
| Workers | `src/queue/workers/` — contract in [queues/workers.md](queues/workers.md) |
| Serialization | JSON payloads carrying ids (see Rules) |
| Dead-letter policy | per queue, in the config module |

```ts
// src/queue/queues.config.ts — the ONLY home for queue names + retry/DLQ policy
export const QUEUES = {
  emailSend: {
    name: "email.send.v1",
    attempts: 5,
    backoff: { type: "exponential", delay: 30_000 },
    removeOnComplete: 1_000,
    removeOnFail: false,            // failed jobs are the DLQ — swept by queues.dlq-sweep
  },
} as const;

export interface EmailSendPayload { emailId: string }   // ids, not fat objects
```

<!-- /IF -->

## Migration triggers — when to adopt a queue

Move from cron-as-worker to a durable queue when any of these holds:

1. **Per-item retry with backoff** is needed (a generic registry job retries whole batches, not
   items; the outbox relay already backs off per row).
2. **Producer/consumer rates diverge** — bursts must be absorbed rather than dropped or
   handled inline.
3. **Work must survive process crashes** mid-item, not just mid-batch (jobs + `RUNNING`
   rows only recover at batch granularity).
4. **Sub-minute latency** is required for event-driven work (a generic registry job's cron floor
   is ~1 min; only the outbox relay runs a six-field 3 s cron).
5. **Horizontal worker scaling** — multiple consumers competing over the same work
   list, beyond what advisory locks handle cleanly.

Until then, prefer the simpler model: a registry cron job draining a status-flagged
table (`NEW → PROCESSED/FAILED`) is a perfectly good durable queue for moderate volume
— the domain-event outbox (../architecture/domain-events-and-outbox.md) is exactly this
pattern.

## Rules if/when a queue is added

- Producers, queue config, and workers live under `src/queue/`, separated per module.
- HARD RULE: retry / backoff / dead-letter policy is declared per queue in
  `queues.config.ts` — never inline at enqueue sites or in handler code.
- HARD RULE: queue names are versioned constants (`domain.action.v1`) from the config
  module; producers never build name strings inline.
- Payloads carry ids; the worker re-reads current state from the DB (stale fat payloads
  are a correctness bug, not just a size problem).
<!-- IF:modules.queues -->
- Update this doc + [queues/workers.md](queues/workers.md) + ../architecture/process-roles.md (a
  worker is a new process role) in the same PR.
<!-- /IF -->

## Anti-patterns

- `new Queue("some-string")` with a literal name at the call site.
- Enqueueing from a controller — producers are called from services.
- Serializing whole entities into payloads instead of ids.
- Retry logic inside handlers when the queue already owns retry/backoff.

See also:
<!-- IF:modules.queues -->
[queues/workers.md](queues/workers.md),
<!-- /IF -->
<!-- IF:modules.jobs -->
[jobs/background-jobs.md](jobs/background-jobs.md),
<!-- /IF -->
<!-- IF:backend.multi_process -->
[architecture/process-roles.md](architecture/process-roles.md),
<!-- /IF -->
[architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md).
