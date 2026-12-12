# Migrations

Schema changes flow through versioned migrations only. `{{SCHEMA_FILE}}` is the
single source of truth; applied migrations are immutable.

## Source files

| Path | Role |
|------|------|
| `{{SCHEMA_FILE}}` | Single schema source |
| `{{MIGRATIONS_DIR}}/*/migration.sql` | Versioned SQL, applied in prod |
| `scripts/sql/` | Manual / emergency patch SQL (rare, documented) |
| `scripts/migrations/` | One-shot data backfill scripts (Node/CLI, TypeScript) |

## Local development

```bash
npx {{DB_CLIENT}} migrate dev --name short_description  # after a schema change
npm run db:sync   # throwaway local experiment only (no migration file)
```

HARD RULE: anything that will reach a shared or prod database goes through
`migrate dev`; schema-push shortcuts are for throwaway local experiments only.

## Naming

`<timestamp>_<snake_case_summary>` — the summary states intent
(`add_order_status_index`, `widen_event_stage_column`), not mechanics.

## Never edit applied migrations

A migration that has run anywhere shared is **immutable** — fix-forward with a new
migration. If one fails in prod: inspect the SQL, repair manually if needed, then
`migrate resolve` — never rewrite the file.

## Backfill pattern (3 steps)

Some schema changes need data movement after the DDL. Keep DDL and data separate:

1. **Migration 1** — add nullable column / new table (DDL only, fast).
2. **Backfill script** — `scripts/migrations/backfill-<thing>.ts`: batched (≤1000
   rows per batch), idempotent, `--dry-run` is the default with an explicit apply mode:

```bash
npm run maintenance:backfill-order-totals        # dry-run report
npm run maintenance:backfill-order-totals:apply  # actually writes
```

3. **Migration 2** (optional) — add NOT NULL / constraints once backfill is verified.

Never run long data updates inside migration SQL — it locks the deploy.

## Expand / contract (zero-downtime column changes)

Never rename or retype a column in place — rolling deploys always have old code
running against the new schema:

| Phase | Release | Actions |
|-------|---------|---------|
| Expand | N | Add the new nullable column/table (DDL only); code dual-writes old + new, still reads old |
| Migrate | between | Batched idempotent backfill script (pattern above) |
| Contract | N+1 | Code reads new, stops writing old; verify with a count query |
| Cleanup | N+2 | Migration drops the old column; add NOT NULL / constraints on the new one |

HARD RULE: never drop a column in the same release that stops writing it.

## Big-table indexes: CREATE INDEX CONCURRENTLY

Plain `CREATE INDEX` takes a write lock for the whole build. For any table serving
prod traffic (or > ~1M rows), build concurrently via a hand-edited SQL migration:

```bash
npx {{DB_CLIENT}} migrate dev --create-only --name add_order_alive_idx
# then edit the generated migration.sql: add CONCURRENTLY
```

`CONCURRENTLY` cannot run inside a transaction — use {{ORM_NAME}}'s
non-transactional migration escape, or apply via a documented `scripts/sql/` patch
and record it in the migration history. Column-order and partial-index recipes:
[database/indexing-and-performance.md](database/indexing-and-performance.md).

## Database objects the ORM cannot model

Triggers (append-only guards), functions, expression indexes, partial unique indexes
(`WHERE deleted_at IS NULL`) and trigram indexes are invisible to the ORM's diff. A routine
`migrate dev` compares the database with the schema file and **drops what it does not
recognise** — silently: tests pass, the app boots, no metric moves, searches turn into table
scans. It can also generate a file whose timestamp sorts BEFORE a hand-written migration and
break history replay.

HARD RULE: once the project has any such object, `migrate dev` is never run against a
database that holds it. Schema changes become: edit the schema file → write
`migration.sql` by hand (or `--create-only` and edit; timestamp greater than the last
one; every statement re-runnable with `IF EXISTS` / `IF NOT EXISTS` / `OR REPLACE`) →
`npm run db:migrate` (deploy + invariants + verification) → regenerate the client.

- `{{SCHEMA_DIR}}/sql/invariants.sql` holds every such object and is re-applied after every
  migration; the file is idempotent.
- `npm run check:sql-invariants` verifies existence AND behaviour: an append-only trigger is
  given a real `UPDATE` and must refuse it. Existence is not a check; behaviour is.
- Verify column names against the DATABASE (`\d table`), not the schema file, before writing
  a migration — a migration written against a column that does not exist breaks irreversibly.
- Match uniqueness scope to numbering scope (per legal entity, per tenant): a global unique
  constraint collides the day the second entity opens.
- A composite consumer key (`event_id, consumer`) on processed-event tables; a single-column
  key lets only the first consumer see an event, with no error anywhere.
- The test database is migrated by the same script (`npm run db:migrate:test`, called by the
  test runner): a migration applied to dev only fails integration tests with
  `relation "…" does not exist` while the code is fine, and a FAILED migration in the test
  database blocks every later one silently (`P3009` → `migrate resolve --rolled-back`, re-run).

## Deploy

`npx {{DB_CLIENT}} migrate deploy` — pipeline order: migrate deploy → start app.
`db push` is never used in production.

## Troubleshooting

| Situation | Action |
|-----------|--------|
| Migration drift | `migrate status`, reconcile locally before merging |
| Stuck lock | project lock-release maintenance script |
| Failed migration | inspect SQL, fix manually, `migrate resolve` |
| INVALID concurrent index | `DROP INDEX`, re-run the concurrent build |
| `prisma db push --force-reset` or `migrate reset` refused under an agent | Prisma wants `PRISMA_USER_CONSENT_FOR_DANGEROUS_AI_ACTION` to hold the user's exact consent: ask, never fill it yourself. A test run takes a new database instead |

## Keep docs in sync

When adding a model or column: update `{{SCHEMA_FILE}}`, generate the migration, and
add/update the one-line entry in [database/orm-models.md](database/orm-models.md). New runtime config
keys register per [standards/configuration-and-env.md](standards/configuration-and-env.md).

See also: [database/orm-models.md](database/orm-models.md),
[database/indexing-and-performance.md](database/indexing-and-performance.md),
[database/soft-delete-and-retention.md](database/soft-delete-and-retention.md), [operations/ci-cd.md](operations/ci-cd.md)
