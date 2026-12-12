# Data access

One process = one {{ORM_NAME}} client. Every query flows through the module singleton
in `src/db/prisma.service.ts`; repositories receive it as their first parameter (see
[database/transactions.md](database/transactions.md)) and nothing below the repository layer imports it.

HARD RULE: `new PrismaClient()` appears exactly once in the codebase — in
`src/db/prisma.service.ts`. A second instantiation is a defect: it duplicates the connection
pool and silently drops the extension stack.

## The client module

`PrismaService` builds the one client through `buildClient()`: the Prisma 7 driver adapter, `softDeleteExtension`, then `queryLoggingExtension`, with one pool per process role. The code: [examples/core-modules/db-client-tx-and-locks.md](examples/core-modules/db-client-tx-and-locks.md). `DbClient` is what every repository takes first: the client, or the transaction client inside `withTx`.

## Extension composition order (normative)

`softDelete → queryLogging<!-- IF:modules.multi_tenancy --> → tenantScope<!-- /IF -->`.
The order is part of the contract:

- **softDelete first** — every layer above it observes the final, filtered query;
  slow-query log entries show the same `where` the database executed.
- **queryLogging second** — its timings and the per-request query counter cover the
  real query, filter injection included (counter feeds the N+1 policy in
  [database/indexing-and-performance.md](database/indexing-and-performance.md)).
<!-- IF:modules.multi_tenancy -->
- **tenantScope last** — `tenantDb(ctx.tenantId)` (`#db/tenancy`) applies it per tenant on top
  of this client, so tenant filters compose on top of soft delete; see
  [architecture/multi-tenancy.md](architecture/multi-tenancy.md) for which
  models are tenant-owned.
<!-- /IF -->

## Why `$extends`, not Prisma middleware

`$use` middleware is deprecated and untyped. Extensions are typed, compose in a
declared order, can target specific models/operations, and extend the client type
itself — so a missing extension is a compile error, not a silent behavior change.
Full extension implementations live in
[examples/core-modules/db-client-tx-and-locks.md](examples/core-modules/db-client-tx-and-locks.md).

## Generated client

`prisma generate` writes the typed client to `src/generated/prisma` (gitignored).
It runs on `postinstall`, after every `migrate dev`, and in CI before typecheck.
Import only from `#generated/prisma/*`, never from `@prisma/client`.

## Test client

Tests do not import `src/db/prisma.service.ts` directly: Testcontainers globalSetup boots
{{DB_ENGINE}}, creates one schema per worker, and hands each worker its own client.
Because repositories take `db: DbClient` first, the same code runs against the test
client unchanged. Contract in [development/testing.md](development/testing.md).

## Non-Prisma projects

If {{ORM_NAME}} is not Prisma, keep the same contract: one module-singleton
`{{DB_CLIENT}}` export, one `DbClient` union type covering the transactional client,
the same extension responsibilities (soft-delete filter, query logging) implemented
with that ORM's hook mechanism, and the same dev hot-reload guard.

## Anti-patterns

- `new PrismaClient` anywhere outside `src/db/prisma.service.ts` (greppable).
- Importing `db` inside a service or controller — DB access is repository-only
  ([backend/repositories.md](backend/repositories.md)).
- Re-implementing the soft-delete filter with hand-written `deletedAt: null` in
  feature queries — the extension owns it
  ([database/soft-delete-and-retention.md](database/soft-delete-and-retention.md)).
- `$use` middleware — deprecated; use `$extends`.

See also: [database/transactions.md](database/transactions.md), [database/orm-models.md](database/orm-models.md),
[database/soft-delete-and-retention.md](database/soft-delete-and-retention.md),
[backend/repositories.md](backend/repositories.md),
[development/testing.md](development/testing.md),
[examples/core-modules/db-client-tx-and-locks.md](examples/core-modules/db-client-tx-and-locks.md)
