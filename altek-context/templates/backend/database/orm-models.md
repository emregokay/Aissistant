# ORM models — grouped catalog

One-line purpose per model, grouped by domain, so an agent can locate the right table
without reading the full schema. Field-level detail lives in **`{{SCHEMA_FILE}}`** —
this doc is the map, not the schema.

> **Keep-in-sync rule:** when a model is added, removed, or repurposed, update the
> matching group here (one line per model) and the total count below. The count is
> **counted** from `{{SCHEMA_FILE}}`, never guessed.

All **{{MODEL_COUNT}} models** in `{{SCHEMA_FILE}}`, grouped by domain. One line per model: purpose + key relation.

## Group pattern

Each domain group is a table:

```markdown
## Auth & identity (N)

| Model | Purpose |
|-------|---------|
| `User` | All users; identity, login, profile — referenced by nearly every domain |
| `RefreshToken` | Session renewal — tokenHash (SHA-256), expiresAt, revokedAt |
| `UserSession` | Active session tracking (device, login method, last activity) |
```

## Groups a product usually grows

A starting map, not a taxonomy: name groups after the real domains.

| Group | Typical models |
|-------|----------------|
| Auth & identity | `User`, `RefreshToken`, `UserSession`, `OAuthAccount`, verification tokens |
| RBAC & audit | `Role`, `Permission`, `UserRole`, `RolePermission`, `AuditLog` |
| Core domain(s) | e.g. `Order`, `OrderItem`, `Product` — the business heart; usually several groups |
| User preferences | settings, favorites, bookmarks, subscriptions |
| Reliability & delivery | `OutboxEvent` (append-only, drained by the outbox relay), `IdempotencyKey` (DB-backed fallback store when Redis is unavailable), `WebhookEvent` (inbound webhook dedupe + processing audit) |
| Ops & system | `SystemConfig`, `ApiAccessLog`, `JobRun`, `JobSchedule`, script-run logs |
| Analytics / stats | event tables + daily rollup tables (if the project has analytics) |
| Notifications | dispatch records, per-user counters, preferences (if present) |

## Writing style per row

- Purpose in one line; mention the key relation or discriminator when non-obvious
  (e.g. "join table User ↔ Product", "status enum drives lifecycle").
- Mark append-only / audit tables and retention-pruned tables explicitly
  (retention windows live in [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md)).
- Note which interceptor or job writes system tables (e.g. "`AuditLog` — written by
  `AuditInterceptor`", "`OutboxEvent` — written inside `withTx`, drained by the
  relay per [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)").

## Cross-references

A heavy domain's group ends with a pointer to its deep-dive doc, e.g.
`../integrations/README.md`, `../jobs/background-jobs.md`,
`../standards/idempotency.md` for `IdempotencyKey` semantics,
`../integrations/webhooks-inbound.md` for `WebhookEvent`.

See also: [database/migrations.md](database/migrations.md), [database/data-access.md](database/data-access.md),
[database/soft-delete-and-retention.md](database/soft-delete-and-retention.md)
