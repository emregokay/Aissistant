# Indexing & query performance

Every query pattern names the index that serves it — or states why a seq scan is
acceptable (tiny lookup tables only). Index review is a
[feature-checklist](../development/feature-checklist.md) step, not an afterthought.

## Composite index column order

Rule: **equality columns → sort columns → range columns**, matching the query shape.

```sql
-- WHERE "storeId" = $1 AND "status" = $2 AND "createdAt" > $3 ORDER BY "createdAt" DESC
CREATE INDEX "Order_storeId_status_createdAt_idx"
  ON "Order" ("storeId", "status", "createdAt" DESC);
```

Prisma: `@@index([storeId, status, createdAt(sort: Desc)])`.

- An index serves any **leftmost prefix** — `(storeId)` and `(storeId, status)` are
  covered above; do not create prefix-duplicate indexes.
- A range or sort column before an equality column wastes the index for that filter.

## Partial indexes for soft delete (the default)

HARD RULE: hot tables whose queries filter alive rows get **partial** indexes with
`WHERE "deletedAt" IS NULL` — the soft-delete extension adds that filter to every
read ([soft-delete-and-retention.md](soft-delete-and-retention.md)), so full-table
indexes carry dead rows for nothing. Prisma's schema DSL cannot declare partial
indexes — use a hand-edited SQL migration
([migrations.md](migrations.md#big-table-indexes-create-index-concurrently)):

```sql
CREATE INDEX CONCURRENTLY "Order_storeId_createdAt_alive_idx"
  ON "Order" ("storeId", "createdAt" DESC)
  WHERE "deletedAt" IS NULL;
```

## Partial unique — unique among alive rows

Global `@unique` + soft delete blocks re-registration forever. Recipe:

```sql
CREATE UNIQUE INDEX CONCURRENTLY "User_email_alive_key"
  ON "User" (lower(email))
  WHERE "deletedAt" IS NULL;
```

Drop `@unique` from the schema field and document the SQL index in a schema comment.
Restore collisions surface as unique violations → map to 409
([soft-delete-and-retention.md](soft-delete-and-retention.md#restore)).

## Covering indexes (INCLUDE)

For a hot list endpoint that reads few columns, `INCLUDE` non-filter columns to get
index-only scans:

```sql
CREATE INDEX "Order_storeId_alive_idx" ON "Order" ("storeId")
  INCLUDE ("status", "total") WHERE "deletedAt" IS NULL;
```

Use sparingly — every included column widens the index and slows writes.

## CONCURRENTLY workflow

Any index on a prod-traffic table is built with `CREATE INDEX CONCURRENTLY` via the
manual-SQL migration flow in [migrations.md](migrations.md). It cannot run in a
transaction; a failed build leaves an INVALID index — drop and retry.

## N+1 policy

- Dev: the query-logging extension ([data-access.md](data-access.md)) consumes
  Prisma query events and keeps a **per-request query counter** keyed by
  `ctx.requestId`.
- HARD RULE: more than **15 queries in one request** logs a
  `N_PLUS_ONE_SUSPECT` warn with `{ count, requestId }` (the access row carries the route) — treat it as a bug.
- Fixes, in preference order: `include`/`select` on the parent query; one batched
  `findMany({ where: { id: { in: ids } } })` + in-memory map; never query inside a
  loop. Use `select` on wide tables — Prisma fetches every column by default.
- A batch route sets `ctx.queryBudget` (the threshold for that request): `POST /sync/push` takes
  15 + 6 per mutation (one transaction per item is the contract), `GET /sync/pull` 15 + one per entity.
- The pull query (`userId`, `changeSeq` range, tombstones included) is served by each syncable table's
  `@@unique([userId, changeSeq])`; it is a full index on purpose: pull reads dead rows.

## EXPLAIN ANALYZE workflow

1. Copy the exact SQL + params from the dev query log.
2. Run `EXPLAIN (ANALYZE, BUFFERS)` against a realistically sized dataset.
3. Red flags: `Seq Scan` on a large table; estimated vs actual rows off by >10x
   (stale stats — run `ANALYZE`); `Sort Method: external merge` (work_mem spill);
   `Nested Loop` over thousands of outer rows.
4. Add/adjust the index, re-run, attach the before/after plan to the PR when the
   change is performance-motivated.

## pg_stat_statements

Enable `pg_stat_statements` in prod; review top queries by `total_exec_time`
periodically. Slow-query thresholds and `timeAsync` budgets live in
[../logging/performance.md](../logging/performance.md).

## Anti-patterns

- One index per column "just in case" — indexes are designed per query pattern.
- Prefix-duplicate indexes (`(a)` alongside `(a, b)`).
- Full index where the query always filters `deletedAt IS NULL` — use partial.
- Plain `CREATE INDEX` (no `CONCURRENTLY`) on a prod-traffic table.
- `findMany` without `take` — pagination contract in
  [../standards/pagination.md](../standards/pagination.md).
- Queries inside a loop (greppable: `for` + `await db.` in the same block).

See also: [migrations.md](migrations.md), [data-access.md](data-access.md),
[soft-delete-and-retention.md](soft-delete-and-retention.md),
[../logging/performance.md](../logging/performance.md),
[../development/feature-checklist.md](../development/feature-checklist.md)
