# Testing

Stack: **Vitest** (runner, mocks, v8 coverage) · **`app.inject()`** (HTTP assertions) ·
**Testcontainers** (real PostgreSQL for integration tests).

HARD RULE: every feature ships service unit tests + at least one happy-path AND one
auth-failure integration test. No exceptions for "trivial" endpoints.

## Test pyramid

| Layer | What runs | DB | Share |
|---|---|---|---|
| **Unit** | Services with `vi.mock`ed repositories; mappers and pure utils (no mocks needed) | none | majority of tests |
| **Integration** | `app.inject()` against the real app (full guard chain) + real Postgres | Testcontainers | every endpoint contract |
| **E2E smoke** | A handful of critical flows against the composed stack (`../operations/ci-cd.md`) | real | thin |

## Layout and naming

```
tests/
  unit/services/task.service.test.ts     # mirrors src/ paths
  unit/mappers/task.mapper.test.ts
  integration/tasks.routes.test.ts
  factories/task.factory.ts
  helpers/auth.ts        # authAs()
  helpers/db.ts          # worker db url, resetDb()
  global-setup.ts
```

Files end `.test.ts`; `tests/unit|integration` mirror the `src/` structure.

## Test database strategy

This project today: no Testcontainers yet. `tests/global-setup.ts` creates the `planlayici_test`
database on the dev compose PostgreSQL, applies the committed migrations (`prisma migrate deploy`),
truncates, and flushes Redis index 15; `vitest.config.ts` hands the workers that environment
(`tests/helpers/test-env.ts`) and runs files serially. `npm test` needs `compose.dev.yml` up.

- **One PG container per run** via Vitest `globalSetup` — started once, torn down at
  the end, connection URI handed to workers:

```ts
// tests/global-setup.ts
import { PostgreSqlContainer } from "@testcontainers/postgresql";

export default async function setup() {
  const pg = await new PostgreSqlContainer("postgres:18").start();
  process.env.TEST_DATABASE_URL = pg.getConnectionUri();
  return async () => { await pg.stop(); };
}
```

- **One schema/database per worker:** each Vitest worker derives its own database
  name from `TEST_WORKER_ID` (e.g. `test_w3`), so parallel workers never share state.
- **Migrations run once** per worker database at boot (`prisma migrate deploy`), not
  per test.
- **One database per test file (default once an append-only table exists):** migrate a
  template database once, including the invariants file; each file clones it with
  `CREATE DATABASE … TEMPLATE …` and drops the clone in `afterAll`. The append-only trigger
  ([../database/roles-and-probes.md](../database/roles-and-probes.md)) refuses `TRUNCATE`, so inside a file tests
  never assume an empty table: factories generate unique keys, assertions target the rows
  the test made, never table totals, and a fresh yearly counter fakes the system time.
- **Truncate between tests (only with no append-only table):** `resetDb(db)` runs
  `TRUNCATE <all tables> RESTART IDENTITY CASCADE` in a `beforeEach`.
- **Transaction rollback (documented faster alternative):** wrap each test in a
  transaction and roll back. Faster, but breaks tests that exercise `withTx`,
  advisory locks, or code committing its own transactions — opt in per suite only.

HARD RULE: integration tests hit a real Postgres. Never mock `db` inside an
integration test — the query is part of the contract.

## Factories — no fixture dumps

Two functions per model, both with `overrides`; every test builds exactly the data it
needs:

```ts
// tests/factories/user.factory.ts
export function makeUser(overrides: Partial<UserCreateInput> = {}): UserCreateInput {
  return { email: `u${seq()}@test.dev`, name: "Test User", ...overrides };  // pure, no DB
}

export async function createUser(db: DbClient, overrides: Partial<UserCreateInput> = {}) {
  return db.user.create({ data: makeUser(overrides) });                     // persisted
}
```

- `make*` for unit tests and inputs; `create*` for integration state.
- Override only what the test cares about; the rest stays realistic defaults.
- No shared seed SQL, no giant JSON fixture files — they rot and couple tests.

## Auth helper — dual transport

`authAs(app, user, { via })` creates a **real token pair** through the actual login/
issue path and returns a `app.inject()` agent:

```ts
// tests/helpers/auth.ts
export async function authAs(app: NestFastifyApplication, user: User, opts: { via: "cookie" | "bearer" })
// cookie: sends the web X-App-Platform header, captures Set-Cookie + CSRF token,
//         agent auto-attaches cookies AND x-csrf-token on writes
// bearer: sends a mobile platform header, agent sets Authorization: Bearer <access>
```

- Real guards, real JWTs: never stub `AuthGuard`; it is part of every
  endpoint's contract (`../security/auth.md`).
- HARD RULE: auth-sensitive endpoints are tested in BOTH transports (cookie mode and
  bearer mode) — dual transport is the primary auth model.
- The mandatory auth-failure test: same request unauthenticated → expect 401 with a
  semantic `error.code`.

## Unit test conventions

```ts
vi.mock("#repositories/item.repository.js", () => ({
  itemRepository: { findById: vi.fn(), create: vi.fn() },
}));

await expect(itemService.get("missing", ctx))
  .rejects.toMatchObject({ statusCode: 404 });
```

- Services: mock repositories (and integrations), assert business behavior and that
  failures are `Errors.*` (match on `statusCode`/`code`, not message text).
- Mappers: pure input/output assertions — verify secret fields are absent, `publicId`
  is exposed as `id`, Date/date-only/Decimal/BigInt serialized per
  [../standards/api-standards.md](../standards/api-standards.md) §Wire formats.
- Custom Zod `.transform()`/`.refine()` logic gets unit tests too.

## Coverage (v8, CI-enforced)

```ts
// vitest.config.ts (excerpt)
coverage: {
  provider: "v8",
  thresholds: { lines: 80, "src/services/**": { lines: 90 } },
}
```

| Scope | Lines |
|---|---|
| Global | **80%** |
| `src/services/**` | **90%** |

CI runs `vitest run --coverage`; dropping below a threshold fails the build
(`../operations/ci-cd.md`).

## Rules from incidents

Each one cost a green suite that lied.

- Run integration files one at a time against one shared database when the contended keys are not names (tenant partial unique indexes, an outbox relay reading the whole table); unit files stay parallel.
- Tear a soft-delete model down with a raw-SQL `hardDelete` that asserts the rows are gone: the extension turns `deleteMany` into an update, and 876 of 883 tenant rows were stranded while green.
- Lower `session_replication_role = replica` only for append-only rows, and return to `origin` in the same transaction: replica mode also suspends FK cascades.
- The default factory graph holds more than one company, site and manager chain. A scope test grants in every shape it claims and is first run against the pre-fix code to prove it bites.
- Time comes from an injected Clock, with frozen-clock cases: DST, month end, year boundary, the 00:00 to 03:00 gap east of UTC. No assertion on `new Date()`.
- Register fixture prefixes in the cleanup pattern file.
- Setting `DATABASE_URL` by hand can drop pool parameters such as `connection_limit`, and an entire suite goes red for the wrong reason. Treat the measuring path as a suspect.
- `vitest.config` sets `STORAGE_DIR` to a folder under `os.tmpdir()` for every run, and a backup or drill folder is asserted separate from the file store: integration tests once wrote into the default `./storage`, the live file store of the dev database.

Fences, wiring tests and the mandatory scenarios: [fence-tests.md](fence-tests.md).

## What NOT to test

- Prisma internals (query building, connection pooling) — trust the ORM.
- Zod itself ("valid input parses") — but DO test your own transforms/refinements.
- Fastify routing mechanics, third-party SDK behavior — mock at the
  `#integrations/*` boundary.

## Anti-patterns

- Mocked `db` in integration tests · stubbed `AuthGuard` · `sleep()`/arbitrary
  waits · shared mutable fixtures across tests · asserting on private helpers ·
  whole-response snapshots (assert the fields that matter) · tests that depend on
  execution order.

See also: [feature-checklist.md](feature-checklist.md) ·
[../security/auth.md](../security/auth.md) ·
[../database/transactions.md](../database/transactions.md) ·
[../examples/feature-example.md](../examples/feature-example.md)
