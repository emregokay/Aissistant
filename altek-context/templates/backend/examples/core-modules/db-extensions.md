# Core module: the soft-delete and query-logging extensions

Canonical for: `#db/extensions/soft-delete` and `#db/extensions/query-logging`, the two layers `buildClient()` composes ([examples/core-modules/db-client-tx-and-locks.md](examples/core-modules/db-client-tx-and-locks.md)). Rules: [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md), [database/indexing-and-performance.md](database/indexing-and-performance.md); this is the code.

## `src/db/extensions/soft-delete.ts`

```ts
import { AsyncLocalStorage } from "node:async_hooks";
import { Prisma } from "#generated/prisma/client.js";

/** A model is soft-deletable ONLY if listed here. An append-only ledger stays out: it is never deleted at all, and a
 *  `deletedAt` column on it would suggest otherwise. The model name, not the table name. */
export const SOFT_DELETE_MODELS: ReadonlySet<string> = new Set([/* "Contact", "Comment", … */]);

const READ_OPS = new Set(["findMany", "findFirst", "findFirstOrThrow", "findUnique", "findUniqueOrThrow", "count", "aggregate", "groupBy"]);
const visibility = new AsyncLocalStorage<true>();

/** The ONLY way to read dead rows: restore flows, retention jobs, recycle bins. `await fn()` stays INSIDE `run`. Prisma's
 *  promise is lazy: the query runs when awaited and the extension reads the store then. Returned unawaited, the await
 *  happens after the store closed: the filter comes back, the dead row answers null, and nothing fails. */
export async function withDeleted<T>(fn: () => Promise<T>): Promise<T> {
  return visibility.run(true, async () => await fn());
}

export const softDeleteExtension = Prisma.defineExtension({
  name: "softDelete",
  query: {
    $allModels: {
      async $allOperations({ model, operation, args, query }) {
        if (!SOFT_DELETE_MODELS.has(model) || visibility.getStore()) return query(args);
        if (READ_OPS.has(operation)) {
          const a = args as { where?: Record<string, unknown> };
          return query({ ...a, where: { ...a.where, deletedAt: null } } as typeof args);
        }
        // An extension never receives the transaction's client: rewriting this to an update would run outside the
        // transaction, and a rollback would keep the delete. Refused, loudly.
        if (operation === "delete" || operation === "deleteMany") {
          throw new Error(`SOFT_DELETE_HARD_DELETE: ${model}.${operation}. Write update({ data: { deletedAt: new Date() } }): it stays in its transaction.`);
        }
        return query(args);                          // an update reaches a dead row: that is the restore path
      },
    },
  },
});
```

- HARD RULE: a relation read through `include` or `select` is NOT filtered: the extension sees the top-level query only. A to-many include on a soft-deletable model writes `where: { deletedAt: null }` itself.
- A new soft-deletable model is a row here in the migration's change; a test reads the schema and fails on a `deletedAt` model not listed.

## `src/db/extensions/query-logging.ts`

```ts
import { Prisma } from "#generated/prisma/client.js";
import { getContext } from "#core/context/request-context.js";
import { logger } from "#core/logging/logger.js";
import { SLOW_QUERY_MS } from "#core/logging/thresholds.js";

const N_PLUS_ONE_THRESHOLD = 15;                     // database/indexing-and-performance.md
const counts = new WeakMap<object, number>();        // keyed by the request's context: it dies with the request

export const queryLoggingExtension = Prisma.defineExtension({
  name: "queryLogging",
  query: {
    async $allOperations({ model, operation, args, query }) {   // raw SQL too: `$allModels` would miss it
      const ctx = getContext();
      if (ctx) {
        const count = (counts.get(ctx) ?? 0) + 1;
        counts.set(ctx, count);
        if (count === N_PLUS_ONE_THRESHOLD + 1) logger.warn("N_PLUS_ONE_SUSPECT", { count, requestId: ctx.requestId });
      }
      const startedAt = performance.now();
      try {
        return await query(args);
      } finally {
        const durationMs = Math.round(performance.now() - startedAt);
        // NEVER args: they carry personal data. Model, operation and duration only.
        if (durationMs >= SLOW_QUERY_MS) logger.warn("SLOW_QUERY", { model, operation, durationMs });
      }
    },
  },
});
```

## Anti-patterns (greppable)

- `withDeleted(() => db.x.findFirst(` around a helper of your own that does not await inside `withDeleted` itself.
- `.delete(` or `.deleteMany(` on a model in `SOFT_DELETE_MODELS`.
- `deletedAt: null` on a model not in the list: a link table has no such column, and the query fails at runtime.

See also: [examples/core-modules/db-client-tx-and-locks.md](examples/core-modules/db-client-tx-and-locks.md) · [examples/core-modules/logger-and-time-async.md](examples/core-modules/logger-and-time-async.md) · [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md) · [database/indexing-and-performance.md](database/indexing-and-performance.md)
