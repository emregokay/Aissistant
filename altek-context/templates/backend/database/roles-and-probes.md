# Database roles and behaviour probes

Each process connects as its own non-superuser database role. A compromised process is then only as dangerous as its role, and an invariant is proven by asking
the database to break it, never by checking that a trigger exists.

## Roles

A role → grants table lives in this doc, filled per project:

| Role | Used by | May | May not |
|---|---|---|---|
| `<app>_owner` | Nobody: `NOLOGIN` | Own every object | Log in |
| `<app>_migrate` | The deploy step | `SET ROLE <app>_owner` inside migration SQL | Own anything itself |
| `<app>_api` | API | Read and write business tables | Touch append-only tables beyond `SELECT` + `INSERT` |
| `<app>_worker` | Worker | Job tables and what handlers need | Reach what only the API serves |

- The migrate connection string is a root-owned `0400` file outside every process environment.
- Every `DATABASE_URL` carries `sslmode=verify-full` plus `sslrootcert`; `require` and `prefer` are refused at boot. A local dev database is the stated exception.
- `application_name` names the role, so `pg_stat_activity` tells who holds a connection.

## Append-only tables

- The app role gets `SELECT` + `INSERT` only, with column-limited `INSERT` where a column must never move (a database clock stamps `at`).
- A trigger refuses `UPDATE`, `DELETE`, `TRUNCATE`.
- The owner is `NOLOGIN`, so `ALTER TABLE … DISABLE TRIGGER` is unavailable to any process.
- PostgreSQL checks `SELECT` on every `RETURNING` column: a column-limited insert with a broad `RETURNING` answers `42501`.

## Probes

HARD RULE: an invariant is verified by behaviour. A trigger that exists but was never asked to refuse proves nothing.

`check:sql-invariants` runs each probe in a rolled-back transaction as the named role:

| Probe | Expect |
|---|---|
| Grant missing | `42501` |
| Trigger refuses | `P0001` |
| Allowed role does the allowed thing | Success, as a positive control |

The fence connects with each process URL and asserts `rolsuper = false`, `rolbypassrls = false`, the expected `current_user`, and that
`ALTER TABLE … DISABLE TRIGGER ALL` is refused.

## Connection pooling

- Session-level advisory locks and `SET` statements do not survive a pool. A session lock held across a job leaked on a pooled connection in production: the
  lock function reported success, the connection went back still locked, and event delivery stopped with no error. See
  [database/transactions.md](database/transactions.md) §Advisory locks.
- A transaction-scoped setting is `SET LOCAL`.

## Anti-patterns

- One `DATABASE_URL` shared by every process.
- The application role owning tables.
- A migration run with the app's own connection.
- `sslmode=require` in production: it accepts any certificate.

See also: [database/data-access.md](database/data-access.md) · [database/migrations.md](database/migrations.md) ·
[development/fence-tests.md](development/fence-tests.md) · [security/secrets-management.md](security/secrets-management.md)
