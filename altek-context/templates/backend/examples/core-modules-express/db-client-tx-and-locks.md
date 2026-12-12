# Core module — DB client, transactions & locks

Full reference implementation of the `#db/*` contracts. Normative rules:
[database/data-access.md](database/data-access.md) (singleton, extension order),
[database/transactions.md](database/transactions.md) (withTx/withRetry/locks),
[database/soft-delete-and-retention.md](database/soft-delete-and-retention.md) (visibility) — this file is the code.

## `src/db/client.ts` — the singleton

```ts
// The ONLY `new PrismaClient()` in the codebase (database/data-access.md).
import { PrismaClient, Prisma } from "@prisma/client";
import { softDeleteExtension } from "#db/extensions/soft-delete.js";
import { queryLoggingExtension } from "#db/extensions/query-logging.js";

function buildClient() {
  return new PrismaClient({ log: [{ emit: "event", level: "error" }] })
    .$extends(softDeleteExtension)    // 1 — visibility filter (order is normative)
    .$extends(queryLoggingExtension)  // 2 — slow-query log + N+1 counter
<!-- IF:modules.multi_tenancy -->
    // no tenant extension on the singleton: tenantDb(ctx.tenantId) in #db/tenancy wraps it per
    // tenant and fails closed (architecture/multi-tenancy.md)
<!-- /IF -->
    ;
}

type Db = ReturnType<typeof buildClient>;
const globalForDb = globalThis as unknown as { __db?: Db };

// Dev hot-reload guard: `tsx watch` re-evaluates modules on save; without this
// cache every reload leaks a connection pool until {{DB_ENGINE}} hits max_connections.
export const db: Db = globalForDb.__db ?? buildClient();
if (process.env.NODE_ENV !== "production") globalForDb.__db = db;

// What every repository accepts as its FIRST param — works inside and outside withTx.
export type DbClient = typeof db | Prisma.TransactionClient;
```

## `src/db/extensions/soft-delete.ts`

```ts
import { AsyncLocalStorage } from "node:async_hooks";
import { Prisma } from "@prisma/client";

// Registry — a model is soft-deletable ONLY if listed here; unregistered models hard-delete.
export const SOFT_DELETE_MODELS: ReadonlySet<string> = new Set(["User", "{{RESOURCE_UPPER}}"]);

const READ_OPS = new Set(["findMany", "findFirst", "findFirstOrThrow", "count", "aggregate", "groupBy"]);
const visibility = new AsyncLocalStorage<{ includeDeleted: true }>();

// Escape hatch — the ONLY sanctioned way to read soft-deleted rows. Greppable.
export function withDeleted<T>(fn: () => Promise<T>): Promise<T> {
  return visibility.run({ includeDeleted: true }, fn);
}

function delegateFor(client: unknown, model: string) {   // "User" → client.user
  return (client as Record<string, any>)[model.charAt(0).toLowerCase() + model.slice(1)];
}

export const softDeleteExtension = Prisma.defineExtension((client) =>
  client.$extends({
    name: "softDelete",
    query: {
      $allModels: {
        async $allOperations({ model, operation, args, query }) {
          if (!model || !SOFT_DELETE_MODELS.has(model)) return query(args);

          // Reads: inject `deletedAt: null` unless inside withDeleted().
          if (READ_OPS.has(operation) && !visibility.getStore()) {
            const a = args as { where?: Record<string, unknown> };
            return query({ ...a, where: { ...a.where, deletedAt: null } } as typeof args);
          }
          // findUnique cannot take extra where fields — route through findFirst.
          if ((operation === "findUnique" || operation === "findUniqueOrThrow") && !visibility.getStore()) {
            const a = args as { where: Record<string, unknown> };
            return delegateFor(client, model).findFirst({ ...a, where: { ...a.where, deletedAt: null } });
          }
          // Deletes: rewritten to updates — a stray `.delete()` cannot destroy data.
          // Raw SQL ($executeRaw) is NOT intercepted: that is the purge job's hard-delete path.
          if (operation === "delete" || operation === "deleteMany") {
            const data = { deletedAt: new Date() };
            return operation === "delete"
              ? delegateFor(client, model).update({ where: (args as { where: object }).where, data })
              : delegateFor(client, model).updateMany({ where: (args as { where?: object }).where, data });
          }
          return query(args);
        },
      },
    },
  }),
);
```

## `src/db/extensions/query-logging.ts`

```ts
import { AsyncLocalStorage } from "node:async_hooks";
import { Prisma } from "@prisma/client";
import { env } from "#config/env.js";
import { logger } from "#core/logging/index.js";

const N_PLUS_ONE_THRESHOLD = 15;   // database/indexing-and-performance.md

interface QueryStats { requestId: string; route: string; count: number }
const queryStats = new AsyncLocalStorage<QueryStats>();

export function runWithQueryStats<T>(stats: Omit<QueryStats, "count">, fn: () => T): T {
  return queryStats.run({ ...stats, count: 0 }, fn);   // requestContext (dev/stage) wraps the request in this
}

export const queryLoggingExtension = Prisma.defineExtension({
  name: "queryLogging",
  query: {
    $allModels: {
      async $allOperations({ model, operation, args, query }) {
        const startedAt = performance.now();
        const stats = queryStats.getStore();
        if (stats && ++stats.count === N_PLUS_ONE_THRESHOLD + 1) {
          logger.warn("N_PLUS_ONE_SUSPECT", { route: stats.route, count: stats.count, requestId: stats.requestId });
        }
        try {
          return await query(args);
        } finally {
          const durationMs = Math.round(performance.now() - startedAt);
          if (durationMs >= env.DB_SLOW_QUERY_MS) {   // default 200 — #config/env
            // NEVER log args — they can contain PII. Model/operation/duration only.
            logger.warn("DB_SLOW_QUERY", { model, operation, durationMs, requestId: stats?.requestId });
          }
        }
      },
    },
  },
});
```

## `src/db/tx.ts` — `withTx`, `withRetry`, retryable classification

```ts
import { setTimeout as sleep } from "node:timers/promises";
import { Prisma } from "@prisma/client";
import { db, type DbClient } from "#db/client.js";
import { logger } from "#core/logging/index.js";

// ---- Retryable-error classification (order per database/transactions.md) ----
const RETRYABLE_PRISMA_CODES = new Set([
  "P2034",                              // write conflict / deadlock
  "P2028",                              // transaction expired
  "P2024",                              // pool timeout
  "P1001", "P1002", "P1008", "P1017",   // connection failures
]);

function isRetryableSqlState(code: string): boolean {
  return code === "40P01"        // deadlock detected
    || code === "40001"          // serialization failure (Serializable isolation)
    || code.startsWith("08")     // connection-exception family
    || code === "57P01";         // admin shutdown
}

// Drivers don't always surface codes — message-pattern fallback, checked LAST.
const RETRYABLE_MESSAGES = ["deadlock detected", "ECONNRESET", "ETIMEDOUT"];

export function isRetryableDbError(err: unknown): boolean {
  if (err instanceof Prisma.PrismaClientKnownRequestError) {
    if (RETRYABLE_PRISMA_CODES.has(err.code)) return true;
    const sqlState = (err.meta as { code?: unknown } | undefined)?.code;
    if (typeof sqlState === "string" && isRetryableSqlState(sqlState)) return true;
  }
  if (err instanceof Prisma.PrismaClientInitializationError) return true;
  const message = err instanceof Error ? err.message : "";
  return RETRYABLE_MESSAGES.some((m) => message.includes(m));
}

// ---- withRetry — exponential backoff + jitter ----
export interface RetryOptions {
  maxAttempts?: number; baseDelayMs?: number; maxDelayMs?: number;   // 3 / 250 / 12_000
  label?: string;                                                    // shows up in DB_RETRY lines
  isRetryable?: (err: unknown) => boolean;
}

export async function withRetry<T>(fn: (attempt: number) => Promise<T>, opts: RetryOptions = {}): Promise<T> {
  const { maxAttempts = 3, baseDelayMs = 250, maxDelayMs = 12_000, label = "db",
          isRetryable = isRetryableDbError } = opts;
  for (let attempt = 1; ; attempt += 1) {
    try {
      return await fn(attempt);
    } catch (err) {
      if (attempt >= maxAttempts || !isRetryable(err)) throw err;   // permanent errors throw immediately
      const backoff = Math.min(maxDelayMs, baseDelayMs * 2 ** (attempt - 1));
      const delayMs = backoff + Math.floor(Math.random() * backoff * 0.25);   // + jitter
      logger.warn("DB_RETRY", { label, attempt, delayMs });
      await sleep(delayMs);
    }
  }
}

// ---- withTx — the ONE interactive-transaction wrapper ----
export interface WithTxOptions {
  timeout?: number; maxWait?: number;                 // tx timeout / pool wait (ms)
  retry?: boolean;                                    // re-run the WHOLE tx on transient errors
  retryOptions?: RetryOptions;
  isolationLevel?: Prisma.TransactionIsolationLevel;  // default ReadCommitted
  client?: DbClient;                                  // nested-tx passthrough (below)
}

export async function withTx<T>(
  fn: (tx: Prisma.TransactionClient) => Promise<T>,
  opts: WithTxOptions = {},
): Promise<T> {
  const { timeout = 15_000, maxWait = 20_000, retry = true, retryOptions, isolationLevel, client } = opts;

  // Nested-tx passthrough: callers that may already be inside a tx pass their DbClient;
  // a TransactionClient (no $transaction method) is reused as-is — {{ORM_NAME}} has no
  // savepoints, so opening a tx inside a tx is always a bug.
  if (client && !("$transaction" in client)) return fn(client);

  const run = () => db.$transaction((tx) => fn(tx), { timeout, maxWait, isolationLevel });
  // retry re-runs fn ENTIRELY — keep side effects (HTTP, cache, publish) out of fn.
  return retry ? withRetry(run, { label: "withTx", ...retryOptions }) : run();
}
```

## `src/db/advisory-lock.ts` — cross-process locks

```ts
import { createHash } from "node:crypto";
import type { Prisma } from "@prisma/client";
import { db } from "#db/client.js";
import { logger } from "#core/logging/index.js";

// String key ("job:<name>") → signed 64-bit int (SHA-256, first 8 bytes) — the lock API wants a bigint.
export function lockKeyToBigint(key: string): bigint {
  return createHash("sha256").update(key).digest().readBigInt64BE(0);
}

export type AdvisoryLockResult<T> = { skipped: false; value: T } | { skipped: true; reason: "ALREADY_LOCKED" };

const LOCK_TX_TIMEOUT_MS = 30_000;    // short critical sections only; a long job uses withJobLock

export async function withAdvisoryLock<T>(
  key: string, fn: () => Promise<T>, opts: { skipIfBusy?: boolean; timeoutMs?: number } = {},
): Promise<AdvisoryLockResult<T>> {
  const id = lockKeyToBigint(key);
  // HARD RULE: session lock acquire + release run inside ONE $transaction — the pool may
  // route standalone $queryRaw calls to different connections and the unlock would miss.
  return db.$transaction(async (tx) => {
    if (opts.skipIfBusy) {   // try-lock: right mode for cron — the next tick retries
      const rows = await tx.$queryRaw<{ locked: boolean }[]>`SELECT pg_try_advisory_lock(${id}) AS locked`;
      if (!rows[0]?.locked) return { skipped: true, reason: "ALREADY_LOCKED" } as const;
    } else {
      await tx.$queryRaw`SELECT pg_advisory_lock(${id})`;   // blocks until acquired
    }
    try {
      return { skipped: false, value: await fn() } as const;
    } finally {
      await tx.$queryRaw`SELECT pg_advisory_unlock(${id})`;
    }
  }, { timeout: opts.timeoutMs ?? LOCK_TX_TIMEOUT_MS, maxWait: 5_000 });
}

// Transaction-scoped variant: auto-released on commit/rollback — use inside withTx
// for key-level races (duplicate-safe inserts on a content hash).
export async function advisoryXactLock(tx: Prisma.TransactionClient, key: string): Promise<void> {
  await tx.$queryRaw`SELECT pg_advisory_xact_lock(${lockKeyToBigint(key)})`;
}

// Scheduled-job wrapper: a short claim, then the work with no lock and no open transaction.
// Lease rows and their expiry: jobs/scheduler.md §Claim and lease. A session lock held across a
// job leaks on a pooled connection and stops every later run silently.
export async function withJobLock<T>(
  key: string, fn: () => Promise<T>, opts: { timeoutSec?: number } = {},
): Promise<T | undefined> {
  const timeoutSec = opts.timeoutSec ?? 600;
  const lease = await db.$transaction(async (tx) => {
    const rows = await tx.$queryRaw<{ locked: boolean }[]>`SELECT pg_try_advisory_xact_lock(${lockKeyToBigint(`job:${key}`)}) AS locked`;
    if (!rows[0]?.locked) return null;
    await tx.jobLease.updateMany({ where: { jobKey: key, endedAt: null, expiresAt: { lt: new Date() } }, data: { endedAt: new Date(), outcome: "timed_out" } });
    if (await tx.jobLease.findFirst({ where: { jobKey: key, endedAt: null } })) return null;
    return tx.jobLease.create({ data: { jobKey: key, expiresAt: new Date(Date.now() + (timeoutSec + 60) * 1000) } });
  }, { timeout: 10_000 });
  if (!lease) { logger.info("JOB_LOCK_SKIPPED", { key }); return undefined; }
  try {
    const value = await fn();
    await db.jobLease.update({ where: { id: lease.id }, data: { endedAt: new Date(), outcome: "success" } });
    return value;
  } catch (err) {
    await db.jobLease.update({ where: { id: lease.id }, data: { endedAt: new Date(), outcome: "failed" } });
    throw err;
  }
}
```

## Rules

- HARD RULE: `withDeleted()` is the only path to soft-deleted rows — never hand-write `deletedAt` filters.
- Advisory locks limit concurrency but give NO atomicity — decision table in
  [database/transactions.md](database/transactions.md).
- Pool teardown on graceful shutdown releases session advisory locks
  ([operations/health-and-shutdown.md](operations/health-and-shutdown.md)).
- `DB_SLOW_QUERY_MS` (default 200) belongs in the env schema
  ([examples/core-modules/config-env-and-registry.md](examples/core-modules/config-env-and-registry.md)); never hardcode it.

See also: [database/data-access.md](database/data-access.md),
[database/transactions.md](database/transactions.md),
[database/soft-delete-and-retention.md](database/soft-delete-and-retention.md),
[database/indexing-and-performance.md](database/indexing-and-performance.md),
<!-- IF:modules.jobs -->
[jobs/scheduler.md](jobs/scheduler.md),
<!-- /IF -->
[backend/repositories.md](backend/repositories.md)
