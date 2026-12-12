# Transactions & locking

## withTx

One wrapper (`#db/tx`) owns all interactive transactions:

```ts
import { withTx } from "#db/tx.js";

const user = await withTx(this.prisma.db, async (tx) => {
  const created = await userRepository.create(tx, data);
  await userRepository.assignRole(tx, created.id, roleId);
  return created;
});
```

Full option signature:

```ts
withTx(fn, {
  timeout: 15_000,        // interactive tx timeout (ms)
  maxWait: 20_000,        // max wait for a pool connection (ms)
  retry: true,            // wrap in withRetry on transient DB errors (default)
  retryOptions: {},       // maxAttempts, baseDelayMs, ...
  isolationLevel: "ReadCommitted", // see Isolation levels below
});
```

- With `retry: true` the **entire transaction re-runs** on a retryable error — `fn`
  must be idempotent. Keep side effects (HTTP calls, SMTP sends, object-storage writes,
  cache writes, event publishes, Redis-queue `queue.add`) out of `fn`: a hung call holds
  a pool connection and its row locks.
  <!-- IF:modules.jobs or modules.queues -->
  A DB-backed queue whose enqueue takes `tx` (pg-boss,
  [queues/architecture.md](queues/architecture.md)) is the exception.
  <!-- /IF -->
  Must-deliver events go through the outbox
  ([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)).
  Raise `timeout` for long batch work: `withTx(fn, { timeout: 60_000 })`.

**When to open one:** two or more writes that must be atomic, or reads whose results feed a
write decision (balance check + post). A paginated list's `count` + `findMany` is NOT such a
pair: run both with `Promise.all` on `db` ([backend/services.md](backend/services.md)) — a
slightly stale `total` is acceptable. A single write needs no transaction.

**A refusal that leaves evidence commits first.** A `throw` inside `fn` rolls back the attempt row, counter or lock
written before it, and a 4-digit secret can then be guessed without limit. Return the verdict out of `withTx` and throw
after the commit; a test repeats the wrong input and asserts the counter moved.

## Repositories take `db` as first param

Every repository method takes `db: DbClient` as its first parameter
([backend/repositories.md](backend/repositories.md)).

`db` is either the global client or a transaction client — the same repository
method works inside and outside a tx. Pass `tx` within `withTx`, the global `db`
otherwise ([database/data-access.md](database/data-access.md)). Inside `fn`, a repository
call passing the module `db` instead of `tx` runs on another pooled connection outside the
transaction: it commits even when the transaction rolls back, and it cannot see the
transaction's uncommitted rows.

## Isolation levels

- Default is {{DB_ENGINE}}'s **READ COMMITTED** — correct for almost all request
  work; do not override without a documented reason.
- Use **SERIALIZABLE** when an invariant spans multiple rows read then written
  (balance checks, stock allocation, "at most N active" rules):
  `withTx(fn, { isolationLevel: "Serializable" })`. Serialization failures surface
  as SQLSTATE `40001` — classified retryable, so `retry: true` re-runs the whole
  transaction automatically.
- REPEATABLE READ is not used unless a doc in `architecture/` justifies it.

## Optimistic locking (version column)

For single-row, user-facing edits where two humans may collide, prefer a
`version Int @default(1)` column over any lock:

```ts
async function updateChecked(db: DbClient, id: string, version: number, data: Prisma.{{RESOURCE_CLASS}}UpdateInput) {
  const { count } = await db.{{RESOURCE}}.updateMany({
    where: { id, version },                        // stale version matches 0 rows
    data: { ...data, version: { increment: 1 } },
  });
  if (count === 0) throw Errors.conflict("STALE_VERSION");
}
```

Client sends the `version` it read; 409 `STALE_VERSION` means "reload and retry".
Prefer this over advisory locks when contention is low, the conflict unit is one row,
and a human resolves the conflict — advisory locks are for cross-process **job**
exclusivity, not row edits.

## Row locks

A decision over several rows locks the row that owns them first, in one documented order. On PostgreSQL, a lock on a
parent that child rows reference by foreign key is `SELECT … FOR NO KEY UPDATE`: two flows that each inserted a child hold
`FOR KEY SHARE` on the parent, and both upgrading to `FOR UPDATE` deadlock (measured: SQLSTATE `40P01` with `FOR UPDATE`,
none with `FOR NO KEY UPDATE`). `FOR UPDATE` is for `SKIP LOCKED` claim queries only.

HARD RULE: every path that writes money or a state from what it read takes the row's lock first and reads under it, in the transaction of the write: a provider's callback, a second press, a sweep. Checked first and written after, three callbacks at once counted one payment three times.

```ts
/** The one way to read a {{RESOURCE}} before changing it. The read is a second statement, so READ COMMITTED gives it what the first writer left. */
async lockedById(tx: DbClient, id: bigint) {
  await tx.$queryRaw`SELECT 1 FROM "{{RESOURCE_CLASS}}" WHERE "id" = ${id} FOR NO KEY UPDATE`;   // a uuid key casts: ${id}::uuid
  return this.byId(tx, id);
}
```

<!-- IF:modules.multi_tenancy -->
On a tenant-owned table the statement binds `tenantId` too: the `tenant-column` fence refuses raw SQL that does not.
<!-- /IF -->
A compare-and-swap on one row (`updateMany` on the status, count 1) is the other legal form: it decides nothing from a read. The fence for this rule is proven red by taking the lock out ([development/fence-tests.md](development/fence-tests.md) §Race fences).

## withRetry + retryable-error classification

The retry helper used under `withTx` is also available for standalone queries:

```ts
import { withRetry } from "#db/tx.js";

await withRetry((attempt) => db.{{RESOURCE}}.findMany({ /* ... */ }), {
  maxAttempts: 8, baseDelayMs: 250, maxDelayMs: 12_000,
  label: "{{RESOURCE}}.list",
});
```

- Exponential backoff with jitter: `min(maxDelayMs, baseDelayMs * 2^(attempt-1)) + jitter`.
- Only **transient** errors retry (`isRetryableDbError`); permanent errors
  (validation, FK violation, unique conflict) throw immediately.
- Classification, in order:
  1. Prisma error codes — `P2034` (write conflict/deadlock), `P2028` (tx expired),
     `P2024` (pool timeout), `P1001/P1002/P1008/P1017` (connection failures).
  2. SQLSTATE — `40P01` deadlock, `40001` serialization failure, `08xxx` connection
     family, shutdown codes (`57P01`).
  3. Message-pattern fallback (`deadlock detected`, `ECONNRESET`, `ETIMEDOUT`) —
     drivers don't always surface codes.

## Advisory locks (multi-process uniqueness)

{{DB_ENGINE}} advisory locks give **cross-process** mutual exclusion, required when several processes might run the same
work; an in-memory guard protects one process. HARD RULE: transaction-scoped only, released at commit or rollback; a session lock
is not used here ([examples/core-modules/db-client-tx-and-locks.md](examples/core-modules/db-client-tx-and-locks.md)).

```ts
import { tryAdvisoryXactLock, withTx } from "#db/index.js";

await withTx(this.prisma.db, async (tx) => {
  if (!(await tryAdvisoryXactLock(tx, "job:ingestion"))) return;   // held elsewhere: the next tick retries
  await doShortWork(tx);
});
```

- **Lock keys** are strings by convention (`job:<name>`, `chain:<table>`), hashed by `hashtext` because the DB wants an integer.
- `tryAdvisoryXactLock` is the right mode for cron jobs; `advisoryXactLock(tx, key)` blocks, for key-level races such as
  duplicate-safe inserts on a content hash.

**Job lock wrapper:** `withJobLock(key, fn)` claims the run, then runs `fn` with no lock and no
open transaction, and logs a standard "skipped" line so overlap-skips are observable. The claim is
a transaction-scoped try-lock plus a lease row; the steps live in the scheduler doc.

HARD RULE: never hold a session-level `pg_try_advisory_lock` for a job's duration. On a pooled
connection the unlock reported `false`, the connection went back to the pool still locked, the
relay skipped every turn and nothing was delivered, with no error anywhere.
<!-- IF:modules.jobs -->
See [jobs/scheduler.md](jobs/scheduler.md) §Claim and lease.
<!-- /IF -->

## Decision table

| Scenario | Tool |
|----------|------|
| Multiple writes must be atomic | `withTx` |
| A write of money or a state decided from a read | `withTx` + the row's lock, then the read |
| Same job must not run in two processes (cron, cluster) | `withJobLock`: a short claim plus a lease row |
| Key-level race inside a tx (parallel insert on same hash) | `withTx` + `advisoryXactLock` |
| Job with atomic DB writes inside | `withJobLock` outside, `withTx` inside (both) |

Advisory locks do **not** replace transactions — they limit concurrency but give no
atomicity; conversely, a tx gives no cross-process uniqueness. Full implementations:
[examples/core-modules/db-client-tx-and-locks.md](examples/core-modules/db-client-tx-and-locks.md).

## Anti-patterns

- `db.$transaction([...])` array form for business writes — no callback, no retry, no `tx`
  handle; use `withTx`.
- `withTx` opened inside a repository — services own transaction boundaries
  ([architecture/architecture.md](architecture/architecture.md)).
- `withTx` around a single write, or around one list page's `count` + `findMany`.
- A repository call inside `fn` that passes `db` instead of `tx`.
- `await fetch(`, a mailer send, or BullMQ `queue.add(` inside `fn`.
- A whole backfill or purge in one transaction — batches of ≤1000 rows
  ([database/migrations.md](database/migrations.md),
  [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md)).

See also: [database/data-access.md](database/data-access.md),
[database/indexing-and-performance.md](database/indexing-and-performance.md),
[backend/repositories.md](backend/repositories.md),
[standards/idempotency.md](standards/idempotency.md)
