# Core module — Prisma client, transactions and advisory locks

Canonical for: `#db` — `prisma.config.ts`, the one `PrismaClient` behind `PrismaService` (Prisma 7,
`@prisma/adapter-pg`), the `DbClient` type every repository takes first, `withTx` / `withRetry`,
and the two transaction-scoped advisory-lock helpers used by the scheduler claim and the audit
chain append. Rules are normative in [database/data-access.md](database/data-access.md)
(client, pools, roles) and [database/transactions.md](database/transactions.md)
(boundaries, retry, locks); this is the code. Other docs call the claim below `withJobLock(key, fn)`: one
short transaction takes the lock and the lease, then the handler runs outside any transaction.

## `prisma.config.ts` (repo root)

```ts
import "dotenv/config";
import { defineConfig } from "prisma/config";

// Prisma 7: the datasource URL lives here, not in schema.prisma. `prisma migrate deploy` runs in the
// deploy step with the migrate role's connection string read from its root-owned 0400 file
// (database/roles-and-probes.md); the processes run with their own role's DATABASE_URL. `prisma generate`
// (postinstall, build, CI install) needs no database, and prisma's `env()` helper throws when the
// variable is unset — so the URL is passed only when present; a migrate command without it fails in Prisma.
const url = process.env.DATABASE_URL;

export default defineConfig({
  schema: "prisma/schema.prisma",
  migrations: {
    path: "prisma/migrations",
  },
  ...(url ? { datasource: { url } } : {}),
});
```

```prisma
// prisma/schema.prisma (excerpt) — the client is generated into src/generated/prisma (gitignored)
generator client {
  provider            = "prisma-client"
  output              = "../src/generated/prisma"
  moduleFormat        = "esm"
  importFileExtension = "js"
}

datasource db {
  provider = "postgresql"          // no url: the config (CLI) and the adapter (runtime) supply it
}
```

`prisma` and `@prisma/client` are pinned to one exact version: on 2026-11-04 `prisma@latest` was an 8.0 release candidate and `@prisma/client@latest` was 7.10.1, so an unpinned install mismatches them.

## `src/db/prisma.service.ts` — the one client

`POOL_MAX` (per `PROCESS_ROLE`) and the extension order are those of
[database/data-access.md](database/data-access.md); the numbers live there only.
`statement_timeout` is set per DB role in `prisma/sql/invariants.sql`, never on the adapter
([database/indexing-and-performance.md](database/indexing-and-performance.md)).

```ts
import { Injectable, type OnApplicationShutdown } from "@nestjs/common";
import { PrismaPg } from "@prisma/adapter-pg";
import { PrismaClient } from "#generated/prisma/client.js";
import { env } from "#config/env.js";
import { softDeleteExtension } from "#db/extensions/soft-delete.js";
import { queryLoggingExtension } from "#db/extensions/query-logging.js";

// const POOL_MAX = { … } as const;  — values normative in database/data-access.md, not repeated here

/** HARD RULE: the only `new PrismaClient(` in the codebase. Nest code injects PrismaService;
 *  scripts outside Nest (seed, maintenance) call buildClient() once. */
export function buildClient() {
  const adapter = new PrismaPg({
    connectionString: env.DATABASE_URL,
    max: POOL_MAX[env.PROCESS_ROLE],
    application_name: `{{PROJECT_SLUG}}-${env.PROCESS_ROLE}`,   // visible in pg_stat_activity
  });
  return new PrismaClient({ adapter, log: [{ emit: "event", level: "query" }, { emit: "event", level: "error" }] })
    .$extends(softDeleteExtension)      // 1 — injects `deleted_at IS NULL` on registered models
    .$extends(queryLoggingExtension);   // 2 — SLOW_QUERY log + per-request query counter
}

export type Db = ReturnType<typeof buildClient>;
/** What every repository takes FIRST: the client, or the transaction client inside `withTx`. */
export type DbClient = Omit<Db, "$connect" | "$disconnect" | "$on" | "$transaction" | "$extends">;

@Injectable()
export class PrismaService implements OnApplicationShutdown {
  readonly db: Db = buildClient();
  // after app.close() has closed the HTTP server — in-flight requests keep their pool (operations/health-and-shutdown.md)
  async onApplicationShutdown(): Promise<void> { await this.db.$disconnect(); }
}
```

```ts
// src/db/db.module.ts
import { Global, Module } from "@nestjs/common";
import { PrismaService } from "./prisma.service.js";

@Global()
@Module({ providers: [PrismaService], exports: [PrismaService] })
export class DbModule {}

// src/db/index.ts — the kernel's import surface. Prisma types (`Prisma`, row types, enums) come
// from #generated/prisma/*.js directly (database/data-access.md).
export { DbModule } from "./db.module.js";
export { PrismaService, buildClient, type Db, type DbClient } from "./prisma.service.js";
export * from "./failure.js";
export * from "./tx.js";
export * from "./query-utils.js";   // buildPagination, buildOrder, buildSearch, buildDateRange, buildCursorWhere, encodeCursor
```

## `src/db/failure.ts` — the one reader of a Prisma error

Prisma 7 on the pg adapter carries the SQLSTATE and the index in `meta.driverAdapterError.cause`, and raw SQL answers `P2010`: `meta.target`, `meta.code` and `meta.field_name` are gone, and code reading them never matches.

```ts
import { Prisma } from "#generated/prisma/client.js";

export interface DbFailure { code?: string; sqlState?: string; fields: readonly string[] }
type Cause = { originalCode?: string; code?: string; constraint?: { index?: string } };

// Public field names per unique index or foreign key a client can hit: column names stay out of the answer. Not listed → [].
export const CONSTRAINT_FIELDS: Readonly<Record<string, readonly string[]>> = { /* contacts_tenant_id_email_key: ["email"] */ };

export function dbFailure(error: unknown): DbFailure | undefined {
  if (error instanceof Prisma.PrismaClientInitializationError) return { code: error.errorCode, fields: [] };
  if (!(error instanceof Prisma.PrismaClientKnownRequestError)) return undefined;
  const cause = (error.meta as { driverAdapterError?: { cause?: Cause } } | undefined)?.driverAdapterError?.cause;
  return { code: error.code, sqlState: cause?.originalCode ?? cause?.code, fields: CONSTRAINT_FIELDS[cause?.constraint?.index ?? ""] ?? [] };
}
```

## `src/db/tx.ts` — `withTx`, `withRetry`, advisory locks

```ts
import { setTimeout as sleep } from "node:timers/promises";
import type { Prisma } from "#generated/prisma/client.js";
<!-- IF:modules.multi_tenancy -->
import { getContext } from "#core/context/request-context.js";
<!-- /IF -->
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
<!-- IF:modules.multi_tenancy -->
    const tenantId = getContext()?.tenantId;           // the RLS design: SET LOCAL app.tenant_id (architecture/multi-tenancy.md)
    if (tenantId) await tx.$executeRaw`SELECT set_config('app.tenant_id', ${tenantId}, true)`;
<!-- /IF -->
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
```

## The two canonical uses

```ts
// src/jobs/scheduler.ts, `execute(job, tick)` (excerpt) — the claim is one short transaction; the
// lease row, not the lock, guards the handler run that follows (jobs/scheduler.md).
const run = await withTx(this.prisma.db, async (tx) => {
  if (!(await tryAdvisoryXactLock(tx, `job:${job.key}`))) return undefined;   // JOB_SKIPPED_CLAIMED_ELSEWHERE
  // close an expired lease as timed_out; skip while a run is still `running` or the tick is
  // already claimed; else insert `running`
  return this.runs.claim(tx, job, tick);
});
if (!run) return;
// … then handler(run) under AbortSignal.timeout(job.timeoutSec * 1000), outside any transaction

// src/modules/audit/audit.repository.ts (excerpt) — the chain append: lock, read the tail's seq and
// hmac, link, insert. `seq` is assigned under the lock, never from a sequence; the append-only
// trigger in prisma/sql/invariants.sql refuses UPDATE/DELETE regardless.
async append(tx: DbClient, row: AuditRowInput): Promise<bigint> {
  await advisoryXactLock(tx, "chain:audit_logs");
  const [last] = await tx.$queryRaw<{ seq: bigint; hmac: string }[]>`
    SELECT seq, hmac FROM audit_logs ORDER BY seq DESC LIMIT 1`;   // one chain per table: no tenant_id
  const seq = (last?.seq ?? 0n) + 1n;
  const prevHmac = last?.hmac ?? GENESIS;                    // 64 zeros
  await tx.auditLog.createMany({ data: [{ ...row, seq, prevHmac, hmac: chainHmac(seq, prevHmac, row) }] });
  return seq;                                                // INSERT without RETURNING — seq is all it hands back
}
```

The append touches no column beyond `seq` and `hmac` — the only two the column-limited chain
roles may SELECT, and PostgreSQL checks SELECT on every column read or returned
([database/roles-and-probes.md](database/roles-and-probes.md)). Prisma adds the primary key `id`
to every `findFirst` and `create` column list — `create` with `select: { seq: true }` still emits
`RETURNING "id", "seq"` — so the tail is read raw and the row goes in through `createMany`, which
emits no `RETURNING`. The read names no `tenant_id` because the chain is never split per tenant
(`architecture/multi-tenancy.md`). The other two
chains append the same way under their own `chain:<table>` key.

The outbox dispatcher does NOT take an advisory lock: `FOR UPDATE SKIP LOCKED` on `outbox_events`
is its claim ([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)).

## Rules

- HARD RULE: repositories take `db: DbClient` as the first parameter and put the tenant and the
  caller's scope inside the query — never filter after fetching ([backend/repositories.md](backend/repositories.md)).
- Advisory locks bound concurrency; they give no atomicity. The decision table between lock,
  transaction and constraint is in [database/transactions.md](database/transactions.md).
- The extensions, soft delete and query logging: [examples/core-modules/db-extensions.md](examples/core-modules/db-extensions.md).

## Anti-patterns (greppable)

- `new PrismaClient(` outside `src/db/prisma.service.ts`; `from "@prisma/client"` anywhere.
- `$transaction(` outside `tx.ts`; a `withTx` inside a `withTx` with a fresh client.
- `pg_advisory_lock(` (session-level) anywhere; a lock key outside `chain:<table>` / `job:<key>`.
- `fetch(`, `mail.send(` or `redis.publish(` inside a `withTx` callback that is not an
  outbox handler.
- `this.prisma.db.` inside a callback that received `tx` — the call escapes the transaction.
- `auditLog.create(`, or any `create` / `findFirst` inside a chain `append` — Prisma adds `id` to
  the column list, and the column-limited chain roles fail with `42501`.

See also: [database/data-access.md](database/data-access.md) · [database/transactions.md](database/transactions.md) · [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md) · [backend/repositories.md](backend/repositories.md) · `jobs/scheduler.md` · `security/audit-chain.md` · [examples/feature-example.md](examples/feature-example.md)
