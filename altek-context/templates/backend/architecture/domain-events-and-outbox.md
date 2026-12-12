# Domain events & transactional outbox

A domain write and the event announcing it must commit or fail together. The outbox
table bridges the DB transaction and every downstream consumer: realtime bus, queue,
outbound webhooks. Publishing directly from a service can lose events (crash after
commit, before publish) or leak uncommitted state (publish before rollback).

## Decision table — which publisher

| Situation | Mechanism |
|---|---|
| Ephemeral UI ping — losing it harms nobody (typing indicator, presence, live counter nudge) | Direct fire-and-forget publish to `#infra/realtime`, AFTER the transaction resolves |
| Anything a consumer must not miss — state changes, billing, notifications, outbound webhooks, queue triggers, cache-bust fan-out with no TTL bound | Transactional outbox — no exceptions |
<!-- IF:auth.rbac -->
| Per-process cache invalidation that a TTL bounds (`authz:invalidate`) — a lost message costs at most one TTL | Direct publish after COMMIT ([security/rbac.md](security/rbac.md) §Permission cache) |
<!-- /IF -->

HARD RULE: an event a consumer must not miss is never published directly from a service; it is written to the outbox inside the same `withTx` as the domain write.

## Event naming and type union

`domain.action`, past tense: `order.paid`, `user.registered`, `{{RESOURCE}}.created`.
Domain = aggregate name, singular. Every event type lives in one union:

```ts
// #core/events/types
export type DomainEvent =
  | { type: "order.paid"; aggregateType: "order"; aggregateId: string;
      payload: { orderId: string; amount: string; currency: string } } // money: decimal string (standards/api-standards.md)
  | { type: "{{RESOURCE}}.created"; aggregateType: "{{RESOURCE}}"; aggregateId: string;
      payload: { {{RESOURCE}}Id: string } };
// Adding an event = extend this union AND wire a consumer. Unknown types fail typecheck.
```

Payload carries IDs plus the minimal facts consumers need — never full entity dumps,
never secrets. Consumers refetch current state through repositories.
<!-- IF:auth.enabled -->
A one-time token is a secret: the handler mints it at delivery ([security/account-flows.md](security/account-flows.md)).
<!-- /IF -->

## OutboxEvent model

```prisma
model OutboxEvent {
  id            String    @id @default(uuid())
<!-- IF:modules.multi_tenancy -->
  tenantId      String              // the consumer builds ctx from it (architecture/multi-tenancy.md)
<!-- /IF -->
  type          String              // "order.paid"
  aggregateType String              // "order"
  aggregateId   String              // {{PUBLIC_ID_FIELD}} of the aggregate — the ordering key
  payload       Json
  status        OutboxStatus @default(PENDING) // PENDING | PUBLISHED | DEAD_LETTER
  createdAt     DateTime  @default(now())
  publishedAt   DateTime?           // stamped by the relay on successful publish
  attempts      Int       @default(0)
  availableAt   DateTime  @default(now()) // next attempt not before
  lastError     String?

  @@index([status, availableAt])
  @@index([aggregateId, createdAt])
}
```

## Writing events — inside the transaction

```ts
// order.service.ts — event row written next to the domain write, same tx
await withTx(this.prisma.db, async (tx) => {
  const order = await orderRepository.markPaid(tx, orderId);
  await outboxRepository.append(tx, {
    type: "order.paid",
    aggregateType: "order",
    aggregateId: order.{{PUBLIC_ID_FIELD}},
    payload: { orderId: order.{{PUBLIC_ID_FIELD}}, amount: order.amount.toFixed(2), currency: order.currency },
  });
}, undefined, ctx);
```

## Relay (poller)

One relay job, registered in the scheduler registry, polling every 3 s (2–5 s range),
wrapped in `withJobLock` so exactly one instance runs cluster-wide.
<!-- IF:backend.multi_process -->
It runs in the `worker` role — see [architecture/process-roles.md](architecture/process-roles.md).
<!-- /IF -->

Per tick:

1. Fetch up to 100 rows `WHERE status = 'PENDING' AND availableAt <= now()
   AND NOT EXISTS (an older PENDING row of the same aggregateId with availableAt > now())`,
   ordered by `createdAt, id`; "older" compares that same key. The NOT EXISTS sits in the
   query, not in app code, so parked aggregates cannot fill the batch. A backing-off head
   parks the rest of its aggregate; other aggregates continue.
2. Group by `aggregateId`; within a group publish strictly in `createdAt, id` order. The
   first failure stops that group for this tick.
3. Route by type to consumers: realtime bus, queue, outbound webhook dispatcher.
4. Success → stamp `publishedAt`, set `status = PUBLISHED`.
5. Failure → `attempts + 1`, record `lastError`,
   `availableAt = now() + min(30 s × 2^(attempts − 1), 6 h)`; the row stays PENDING.
6. `PermanentDeliveryError` (no retry can ever succeed: receiver 4xx other than 408/429,
   unknown recipient) or `attempts >= 10` → `status = DEAD_LETTER` + Sentry alert +
   `logger.error("OUTBOX_DEAD_LETTER", …)`.

A row that fails every time dead-letters about 4 h 15 min after its first attempt
(30 s + 1 + 2 + 4 + … + 128 min; the 6 h cap guards a raised attempt limit). Without a
backoff, 10 attempts at a 3 s tick dead-letter an event within 30 s, and a receiver deploy
or a Redis restart becomes a manual incident.

HARD RULE: per-aggregate ordering is guaranteed until a row dead-letters; cross-aggregate ordering is not — consumers must never assume it.

An operator-requeued dead letter republishes after later events of its aggregate;
consumers refetch current state, so they tolerate it.

Delivery is at-least-once (crash between publish and stamp = redelivery). Consumers
dedupe on the event `id` and must be idempotent.

## Health — detect a silent stall

A stalled relay raises no error. Rows stop moving while every process still looks healthy.
Causes: no running process that starts the scheduler, a relay whose `withJobLock` logs
`JOB_LOCK_SKIPPED` on every tick, or an event type that no consumer handles.

| Check | Rule | Signal |
|---|---|---|
| Relay lag | a row matching relay step 1 has waited more than 10 min past its `availableAt` (the relay ticks every 3 s; backing-off and parked rows never match step 1) | `OUTBOX_STALLED` alert |
| Wiring | the relay's route map is `satisfies Record<DomainEvent["type"], readonly [Consumer, ...Consumer[]]>`, so a type with no consumer, or a key outside the union, fails typecheck | CI failure |

Measure lag OUTSIDE the relay: `GET /metrics` exposes the gauge
`outbox_oldest_pending_age_seconds` = `now() − min(availableAt)` over the rows that satisfy
step 1's `WHERE` (0 when none), computed from the table at scrape time (served by
`@@index([status, availableAt])`), and the monitoring stack alerts on it
([logging/observability.md](logging/observability.md)). A check scheduled next to the
relay stops when the relay stops.
<!-- IF:backend.multi_process -->
The api serves this gauge, so a stopped worker cannot hide it; the worker's loopback `PORT` serves its own probes
([operations/health-and-shutdown.md](operations/health-and-shutdown.md) §Probes on non-HTTP roles).
<!-- /IF -->
Read delivery health from outbox data. Never read it from `JobRun` heartbeats or process
liveness, because both stay green while the relay skips every tick.

## Retention

Daily prune job (scheduler registry): delete `PUBLISHED` rows older than 7 days.
`DEAD_LETTER` rows are kept until manually resolved — they are the incident record.
<!-- IF:auth.admin_surface -->
Operator recovery: `GET {{ADMIN_PREFIX}}/system/outbox?status=` lists rows
(`@RequirePermission(PERMS.SYSTEM_OUTBOX_READ)`); `POST {{ADMIN_PREFIX}}/system/outbox/:id/retry`
(`@RequirePermission(PERMS.SYSTEM_OUTBOX_RETRY)` + `@Audit`) moves `DEAD_LETTER` →
`PENDING` with `attempts = 0`, `availableAt = now()`. Any other status → 409.
<!-- /IF -->

## Anti-patterns

- Publishing to the bus/queue from inside a service for a must-deliver event (grep: `publish(` outside `#infra`, the relay and the TTL-bounded `authz:invalidate` invalidators).
- Publishing inside `withTx` before commit — even fire-and-forget pings wait for the tx to resolve.
- Running the relay without `withJobLock` → duplicate publishes on every instance.
- `update` per row in the relay: a row purged between read and mark throws `P2025` and aborts the pass. Mark with `updateMany` and count.
- One event type serving two audiences: the type is the routing key for who gets told.
- Full entity snapshots or credentials in `payload`.
- Imperative/present-tense event names (`pay-order`, `sendEmail`) — events state facts, past tense.
- A second poller implementation per feature — one relay, routed by `type`.
- Retry or sleep loops inside a consumer handler — throw; the relay owns backoff. Throw `PermanentDeliveryError` only when no retry can ever succeed (never for 408/429/5xx/timeouts).
- Treating outbox delivery as healthy because the process that runs the relay is up or its heartbeats are fresh.

See also:
<!-- IF:modules.realtime -->
[infrastructure/realtime.md](infrastructure/realtime.md),
<!-- /IF -->
<!-- IF:modules.jobs or modules.queues -->
[queues/architecture.md](queues/architecture.md),
<!-- /IF -->
<!-- IF:modules.jobs -->
[jobs/scheduler.md](jobs/scheduler.md),
<!-- /IF -->
<!-- IF:modules.integrations -->
[integrations/README.md](integrations/README.md),
<!-- /IF -->
[database/transactions.md](database/transactions.md).
