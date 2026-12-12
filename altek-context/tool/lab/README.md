# tool/lab: the kit's code, run

Kit-side, never emitted. `selfcheck.sh` proves the docs are well formed and `validate-generated.py` proves a tree is. Neither proves a line of the code in them runs. This does.

Two runs: `run-backend.sh` for the NestJS core modules, `run-frontend.sh` for the `altek-ui` lane's example pages. Below, the backend first.

```bash
tool/lab/run-backend.sh                # the pinned stack
tool/lab/run-backend.sh --variants     # plus the seven key sets
tool/lab/run-backend.sh --nest 11      # another NestJS major
tool/lab/run-backend.sh --ts 7.0.2     # another TypeScript; the dev runner stage is skipped, its peer range refuses 7
tool/lab/run-backend.sh --tree ../my-repo/ai-context   # a generated product's own tree, its own keys and sentences
```

It needs Node 26 on `PATH`, Docker and network for npm. It starts two containers of its own and removes them at the end, gives every run a new database, and touches nothing else. It is not a CI job yet: it takes minutes and pulls images, and nobody has seen the existing jobs on the runner.

## What it does

1. `tool/assemble.py` generates a tree from `backend/answers.json`.
2. `backend/prepare.py` copies each code block to the path its doc names and lays `backend/overlay/` on top.
3. `tsc`, strict, with the doc's own tsconfig: no error allowed.
4. The app boots and answers about eighty checks against PostgreSQL and Redis (`overlay/src/lab/behaviour.ts`): guards, envelope, validation, idempotency and replay, CSRF, Prisma's error shapes, `withTx`, retry, advisory locks, the row lock with its lock taken out and its deadlock under `FOR UPDATE`, soft delete, cache, reauth, the logging signals.
5. Every module is imported alone as the first entry: an import cycle that main.ts's order hides crashes here.
6. The route contract: a violating controller per rule and a compliant twin (`overlay/src/lab/contract.ts`), then the real entry, `node dist/main.js`: over a route with no marker it must exit non-zero and never listen, over a clean app it must serve, and a role with no start must refuse.
7. The attempt counters of the account flows, against Redis and with Redis stopped (`overlay/src/lab/attempts.ts`).
8. Redis down, PostgreSQL down, production mode, and five bad environments that must refuse to boot.
9. The documented dev runner, the `check:endpoint-coverage` script both ways, and Vitest with a class decorated in a test file.
10. `--variants`: no tenancy (full behaviour), server session, step-up, no RBAC, bearer, cookie, no runtime config (kernel and entry compile).

A tree older than a stage's code runs without that stage, and the run says so: `--tree` on a product generated before it still works. A tree whose resource is not `contact` does not compile here: the overlay's stand-in is `ContactModule`.

## The frontend run

`tool/lab/run-frontend.sh` needs Node 26, npm access to the kit's git tag, and Chromium from Playwright. It takes the code blocks of `catalog/lanes/altek-ui/examples/` and `list-params.md` verbatim (`frontend/extract.py`: a block that names no file is an error, nothing goes uncompiled), adds a small shell, compiles it strict against the kit's own source, builds it, serves the build, and runs about two hundred browser checks against a fake API (`frontend/e2e/`): each page's skeleton, empty and error states, sort, filter, search, paging, bulk, the drawer by URL, refusals by field and by banner, unsaved guards, 375 px with no horizontal overflow, and no console error or React warning. The sort check asserts `sortBy` reaches the API and no `sort=` is sent. A probe page holds the snippet of `core/write-safety.md` §No press is lost, because that doc is outside the extracted examples: `e2e/press.mjs` presses while the read is held open, and its `?drop` twin shows the check can go red.

Not covered: Firefox and WebKit, the real backend, the dark theme, the kit's AppNavbar and AppSidebar (a bare `<main>` here).

## What the overlay is

What the docs name and do not write, plus a controller for the checks. `RateLimitGuard` and `AuditInterceptor` are empty stand-ins and `query-utils` is two helpers, so **rate limiting and the audit chain are not exercised here**. Nor are the outbox relay, the scheduler, BullMQ, file storage or mail, so the reset flow's rule that a token stays out of a payload is a doc and a fence a product writes, with nothing here running it. The row lock is measured on a pair of lab tables, in the shape `database/transactions.md` gives, since no core module writes a domain repository. The overlay's `main.ts` stands in only for a tree older than `route-contract.md`.

A change to a core module doc goes through this before it ships; a check that fails is a defect in the doc until shown otherwise. A new doc code path gets a check here in the same change.

## What it has caught

Each of these passed `selfcheck.sh`, the generator and a reader:

- `logger.ts` took a constant from the query-logging extension: any process that loaded `#db` first crashed at boot. The API's own import order hid it.
- On Prisma 7's adapter `meta.target`, `meta.code` and `meta.field_name` do not exist: a duplicate answered no fields, raw SQL's 23505 was a 500, and a raw serialization failure was never retried.
- The cache key's `JSON.stringify` replacer dropped every nested value: two different filters shared one entry and answered each other's data.
- `withDeleted` around an unawaited Prisma promise found nothing, silently.
- `forUpdate` and a cache namespace did not compile; `auth.guard` called a token function with no code behind it; `@swc-node/register` and `typescript-eslint` refuse TypeScript 7.
- The docs said a route that breaks the contract fails at boot, and no code carried it: a first build's export refused what its process served. With the call taken out of `main.ts`, the entry listens over 44 violations and this run goes red.
