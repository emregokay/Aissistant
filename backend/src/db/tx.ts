import { setTimeout as sleep } from "node:timers/promises";
import type { Prisma } from "#generated/prisma/client.js";
import { logger } from "#core/logging/index.js";
import { dbFailure } from "./failure.js";
import type { Db, DbClient } from "./prisma.service.js";

// Classification table of database/transactions.md. 42501, P0001 and 23505 are never retried.
const RETRYABLE_PRISMA_CODES = new Set([
  "P2034",                             // write conflict / deadlock
  "P2028",                             // transaction expired
  "P2024",                             // pool timeout
  "P1001", "P1002", "P1008", "P1017",  // connection failures
]);

const isRetryableSqlState = (code: string): boolean =>
  code === "40001" || code === "40P01" || code === "57P01" || code.startsWith("08");

const RETRYABLE_MESSAGES = ["deadlock detected", "ECONNRESET", "ETIMEDOUT"];

export function isRetryableDbError(err: unknown): boolean {
  const failure = dbFailure(err);
  if (failure?.code && RETRYABLE_PRISMA_CODES.has(failure.code)) return true;
  if (failure?.sqlState && isRetryableSqlState(failure.sqlState)) return true;
  const message = err instanceof Error ? err.message : "";
  return RETRYABLE_MESSAGES.some((m) => message.includes(m));
}

export interface RetryOptions {
  maxAttempts?: number; baseDelayMs?: number; maxDelayMs?: number; label?: string;
  isRetryable?: (err: unknown) => boolean;
}

export async function withRetry<T>(fn: (attempt: number) => Promise<T>, opts: RetryOptions = {}): Promise<T> {
  const { maxAttempts = 3, baseDelayMs = 250, maxDelayMs = 12_000, label = "db",
          isRetryable = isRetryableDbError } = opts;
  for (let attempt = 1; ; attempt += 1) {
    try {
      return await fn(attempt);
    } catch (err) {
      if (attempt >= maxAttempts || !isRetryable(err)) throw err;   // permanent errors surface immediately
      const backoff = Math.min(maxDelayMs, baseDelayMs * 2 ** (attempt - 1));
      const delayMs = backoff + Math.floor(Math.random() * backoff * 0.25);
      logger.warn("DB_RETRY", { label, attempt, delayMs });
      await sleep(delayMs);
    }
  }
}

export interface WithTxOptions {
  timeout?: number;                                    // ms — default 15 000; chain-verify and retention pass 60 000
  maxWait?: number;                                    // ms — default 20 000; exceeding it is P2024
  retry?: boolean;
  retryOptions?: RetryOptions;
  isolationLevel?: Prisma.TransactionIsolationLevel;   // default ReadCommitted; Serializable per transactions.md
}

/**
 * The ONE interactive-transaction wrapper: `withTx(this.prisma.db, fn, opts?)`. The client comes
 * first so a service can pass either its injected `db` or an inherited `tx`.
 *
 * HARD RULE: no external call inside `fn` — no HTTP, no mail, no Redis publish, no file
 * write. (Exception: an outbox handler runs inside the dispatcher's `tx` and does its external call
 * last — architecture/domain-events-and-outbox.md.) `retry` re-runs `fn` in full, and an open
 * transaction holds a pool connection. Must-deliver events are `outbox.enqueue(topic, payload, tx)`
 * inside the transaction; everything else runs after commit.
 */
export async function withTx<T>(client: DbClient, fn: (tx: DbClient) => Promise<T>, opts: WithTxOptions = {}): Promise<T> {
  // Nested-tx passthrough: a transaction client has no $transaction. Prisma has no savepoints,
  // so opening a transaction inside one is always a bug — the inherited tx is reused.
  if (!("$transaction" in client)) return fn(client);

  const { timeout = 15_000, maxWait = 20_000, retry = true, retryOptions, isolationLevel } = opts;
  const run = () => (client as Db).$transaction(async (tx) => {
    return fn(tx);
  }, { timeout, maxWait, isolationLevel });
  return retry ? withRetry(run, { label: "withTx", ...retryOptions }) : run();
}

// Advisory locks: transaction-scoped ONLY, released at commit or rollback. Two key families, no
// third: `chain:<table>` (one writer per HMAC chain) and `job:<key>` (the scheduler claim).
// Call them with the `tx` of a withTx callback — on the root client the lock dies with its statement.
type Key = `chain:${"audit_logs" | "sensitive_data_access_logs" | "security_events"}` | `job:${string}`;

export async function advisoryXactLock(tx: DbClient, key: Key): Promise<void> {
  await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext(${key}))`;               // blocking, short
}

export async function tryAdvisoryXactLock(tx: DbClient, key: Key): Promise<boolean> {
  const rows = await tx.$queryRaw<{ locked: boolean }[]>`SELECT pg_try_advisory_xact_lock(hashtext(${key})) AS locked`;
  return rows[0]?.locked === true;                                                    // false = held elsewhere
}
