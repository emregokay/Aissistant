# Multi-tenancy

> Template note (delete on generation): generate this doc only when the project is multi-tenant (`modules.multi_tenancy`).

Model: shared database, shared schema, `tenantId` column discriminator on every
tenant-owned row. Isolation is enforced in three layers: resolver → auto-scoped
client → (optional) Postgres RLS.

## Tenant resolution

One resolver module, `#core/tenant`, is called by `AuthGuard` and sets `ctx.tenantId` before any handler runs.
Precedence, first match wins:

| Order | Source | Use case | On conflict |
|---|---|---|---|
| 1 | JWT claim `tenantId` | All authenticated requests — authoritative | Mismatch with 2/3 → 403 `TENANT_MISMATCH` |
| 2 | Subdomain (`acme.{{PROJECT_SLUG}}.example`) | Public/unauthenticated pages | — |
| 3 | `X-Tenant-Id` header | Server-to-server + tooling, allowlisted callers only | Ignored otherwise |

Unresolvable tenant on a tenant-scoped route → 401 `TENANT_UNRESOLVED`.

`RequestContext` gains `tenantId: string` (declaration merging on `#core/context`);
it travels with `ctx` like every other identity field.

HARD RULE: services and repositories never read the tenant from headers, JWT, or subdomain themselves — only from `ctx.tenantId`.

## Schema rules

- `tenantId` (non-null FK to `Tenant`) on EVERY tenant-owned model.
- `tenantId` leads every composite index and unique constraint:
  `@@index([tenantId, createdAt])`, `@@unique([tenantId, slug])`. An index that does
  not lead with `tenantId` on a tenant-owned model is a review blocker.
- Tenant-global models (`Tenant` itself, system config, cross-tenant catalogs) are an
  explicit allowlist documented in [database/orm-models.md](database/orm-models.md).

## Auto-scoping client

Repositories stay tenant-unaware — scoping happens once, in a `$extends` wrapper:

```ts
// #db/tenancy — the ONLY place tenant scoping is injected
const TENANT_OWNED = new Set<string>(["Order", "{{RESOURCE_UPPER}}"]); // mirrors the schema

export function tenantDb(tenantId: string): DbClient {
  // Fail closed: Prisma drops `undefined` from `where`, so a missing tenant reads every tenant.
  if (!tenantId) throw new AppError(500, "TENANT_CONTEXT_MISSING", "tenantDb() without a tenant", false);
  return db.$extends({
    query: { $allModels: { async $allOperations({ model, operation, args, query }) {
      if (model && TENANT_OWNED.has(model)) injectTenantScope(args, operation, tenantId);
      return query(args); // reads gain where: { tenantId }; creates gain data: { tenantId }
    } } },
  }) as unknown as DbClient;
}
```

Services obtain the client as `tenantDb(ctx.tenantId)` and pass it as the repository's
first `db: DbClient` parameter — signatures unchanged, tx-injection unchanged
(`withTx` composes the same way).

HARD RULE: `tenantDb()` throws `TENANT_CONTEXT_MISSING` when `tenantId` is empty, and the raw `db` never reads or writes a `TENANT_OWNED` model outside `#db/tenancy`. Scoping fails closed, never "all tenants".

## Work outside a request — jobs, consumers, scripts

The scheduler, queue workers and the outbox relay call handlers with no tenant. If a
handler reads tenant-owned rows through the raw `db`, it processes every tenant's rows in
one pass: a natural-key lookup then matches and updates another tenant's row. Its writes
have no `tenantId` to put on them.

The only cross-tenant read is `acrossAllTenants(fn)`, exported from `#db/tenancy` and
greppable like `withDeleted`. Use it for claim queries and system scans. Then process the
rows it returns one tenant at a time.

| Work shape | Wrapper | Contract |
|---|---|---|
| Scheduled job over tenant data | `forEachTenant(source, runId, async (ctx) => …)` | lists tenants via `acrossAllTenants`, then runs each slice with `systemContext(source, runId, { tenantId })`, so services call `tenantDb(ctx.tenantId)` as in a request |
| Queue drainer / outbox consumer | `systemContext(source, row.id, { tenantId: row.tenantId })` per row | the tenant comes from the row, never from the runner ([backend/services.md](backend/services.md) pattern 6) |

- Outbox rows and queue job payloads carry `tenantId`. The consumer builds `ctx` from it
  before calling the handler.
- A failing tenant counts as a failed item. Log it with the tenant named, and keep running
  the remaining tenants.
<!-- IF:modules.queues -->
- Failed-item handling: [queues/workers.md](queues/workers.md) › Handler contract.
<!-- /IF -->
- `withJobLock` wraps the whole loop, never each tenant. A lock per tenant lets two nodes
  interleave tenants instead of excluding each other.

## Process caches

Per-process caches (module state, custom-field definitions, field policies, permission sets) are keyed by tenant: `<tenantId>::<entity>::<company|->`, one read in flight per key, 30 s. A per-process set once answered customer B from customer A's rows for up to 30 s.

- A request with no tenant gets "closed" or empty, and reads and caches NOTHING: the unnarrowed read would be every tenant's rows.
- `refresh()` clears EVERY tenant and keeps an in-flight read from writing back; a failed read answers that tenant's last known entry, never another's.
- Create the tenant column on day one even with one tenant: there is no "tenancy off" code path. Customers, products and installations are not `tenants` rows.

## Cross-tenant leak test

HARD RULE: every feature touching tenant-owned data ships a leak test — seed rows under tenant A and tenant B, authenticate as A, assert list excludes B's rows and get/update/delete on B's IDs returns 404 (never 403 — do not confirm existence).

Add the case to the feature's `app.inject()` suite; factories accept `tenantId` overrides.

Jobs and consumers over tenant data ship the same test. Seed tenants A and B, invoke the
handler the way the scheduler does (no tenant in `ctx`, test connection not bound to a
tenant), and assert that each tenant's rows were processed under its own `tenantId` and
that no row moved across tenants.

## Per-tenant rate limiting

Rate-limit keys are prefixed with the tenant: `rl:{tenantId}:{userId|ip}` — one noisy
tenant cannot exhaust another tenant's budget. Per-plan tier overrides come from
config, not code. See [security/rate-limit.md](security/rate-limit.md).

## Postgres RLS (optional hardening tier)

Defense-in-depth on top of `tenantDb` — never a replacement for it:

- `ALTER TABLE ... ENABLE ROW LEVEL SECURITY` on tenant-owned tables, policy
  `tenantId = current_setting('app.tenant_id', true)`.
- `withTx` issues `SET LOCAL app.tenant_id = $1` when `ctx.tenantId` is present.
- App connects as a non-superuser role so policies apply.

Adopt when compliance demands DB-level guarantees; app-level scoping stays regardless.

## Anti-patterns

- `where: { tenantId }` hand-written in repositories — that is `tenantDb`'s job; hand-written filters drift.
- Reading `X-Tenant-Id` anywhere outside `#core/tenant`.
- A unique constraint without the `tenantId` prefix on a tenant-owned model (grep: `@@unique([` in the schema).
- Skipping the leak test because "the extension covers it" — the test proves the wiring.
- Caching tenant data under tenant-less keys — cache namespaces include the tenant: `withNamespace(\`items:${tenantId}\`)`.

See also: [database/orm-models.md](database/orm-models.md), [database/indexing-and-performance.md](database/indexing-and-performance.md),
[architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md),
<!-- IF:modules.jobs -->
[jobs/scheduler.md](jobs/scheduler.md),
<!-- /IF -->
<!-- IF:backend.device_identity -->
[backend/identity-and-context.md](backend/identity-and-context.md),
<!-- /IF -->
[security/rate-limit.md](security/rate-limit.md), [development/testing.md](development/testing.md).
