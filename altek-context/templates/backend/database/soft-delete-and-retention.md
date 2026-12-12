# Soft delete & retention

Soft delete is opt-in per model; retention is a scheduled purge with a registry.
The soft-delete extension ([database/data-access.md](database/data-access.md)) owns the read filter —
feature code never hand-writes `deletedAt` conditions.

## Which models soft-delete

| Category | Strategy | Examples |
|----------|----------|----------|
| User-facing, restorable content | Soft delete (`deletedAt`) | `User`, `{{RESOURCE_UPPER}}`, orders, documents |
| Join / link rows | Hard delete with their parent | `UserRole`, favorites, tag links |
| Ephemeral security rows | Hard delete on expiry | refresh sessions, `IdempotencyKey`, verification tokens |
| Append-only logs | Never user-deleted; retention-pruned only | `AuditLog`, `ApiAccessLog`, `WebhookEvent`, `OutboxEvent` |

HARD RULE: a model is soft-deletable only if it is registered in the soft-delete
extension's model list. Unregistered models hard-delete — there is no implicit mode.

## Mechanics

- Registered models carry `deletedAt DateTime?` (add `deletedBy` where audit needs it).
- Soft delete goes through the repository: `softDelete(db, id)` sets `deletedAt`.
- The extension injects `deletedAt: null` into every read (`findMany`, `findFirst`,
  `count`, `aggregate`) of registered models, and rewrites `delete`/`deleteMany` on
  them into soft-delete updates — a stray `.delete()` cannot destroy data. The purge
  job is the only hard-delete path and uses the raw escape.
- **Escape hatch** — explicit and greppable; the only way to see dead rows:

```ts
import { withDeleted } from "#db/extensions/soft-delete.js";

const row = await withDeleted(() => db.user.findFirst({ where: { email } }));
```

(AsyncLocalStorage flag checked by the extension; implementation in
[examples/core-modules/db-client-tx-and-locks.md](examples/core-modules/db-client-tx-and-locks.md).)

## Restore

- `restore(db, id)` sets `deletedAt: null`; admin-only, audited.
<!-- IF:auth.admin_surface -->
  See [security/audit-and-reauth.md](security/audit-and-reauth.md).
<!-- /IF -->
- Uniqueness uses **partial unique indexes** (unique among alive rows — recipe in
  [database/indexing-and-performance.md](database/indexing-and-performance.md)) so soft-deleted rows
  never block new registrations. Consequence: a restore can collide with a row
  created since — map the unique violation to `Errors.conflict("RESTORE_CONFLICT")`.

## Cascade rules

| Relation | On parent soft delete |
|----------|----------------------|
| Owned children (order → order items) | Soft-delete children in the same `withTx` |
| Join rows (user ↔ role) | Hard-delete if meaningless without parent; else leave — reads join through the alive parent |
| FK `onDelete` | `Restrict` between soft-delete models (DB cascades never fire on soft delete); `Cascade` only toward hard-delete children |

## GDPR/KVKK purge & retention registry

A nightly cron (under `withJobLock`, [database/transactions.md](database/transactions.md))
walks a code-defined retention registry and hard-deletes or anonymizes in batches of
≤1000 rows. Windows come from config keys
([standards/configuration-and-env.md](standards/configuration-and-env.md)):

| Data | Config key | Default | Action past window |
|------|-----------|---------|--------------------|
| Soft-deleted rows | `RETENTION_SOFT_DELETED_DAYS` | 90 | Hard delete |
| API access logs | `RETENTION_API_ACCESS_LOG_DAYS` | 180 | Hard delete |
| Inbound webhook events | `RETENTION_WEBHOOK_EVENT_DAYS` | 30 | Hard delete |
| Delivered outbox events | `RETENTION_OUTBOX_DAYS` | 7 | Hard delete |
| Audit logs | `RETENTION_AUDIT_LOG_DAYS` | 730 | Hard delete (window only) |
| User erasure request | — (SLA ≤30 days) | — | Anonymize |

### Anonymize vs delete

| Situation | Action |
|-----------|--------|
| Row referenced by financial/audit records | **Anonymize**: null PII columns, keep row + FK integrity (`email → deleted+<id>@anonymized.invalid`, `name → "Deleted user"`) |
| Standalone user content, no legal linkage | **Delete** |

- **Audit-log exemption:** `AuditLog` rows are exempt from user erasure (legal
  basis).
<!-- IF:auth.admin_surface -->
  What an audit row may hold: [security/audit-and-reauth.md](security/audit-and-reauth.md) §`@Audit`.
<!-- /IF -->
- **Legal hold:** a `legalHoldAt` flag suspends purge for the affected rows; the
  purge job skips them and logs `PURGE_SKIPPED_LEGAL_HOLD`.

### Three conditions on every sweep

- The setting is read on EVERY run: a sweep that cannot be switched off without a restart is not switchable.
- It runs in tenant context and every raw statement names `tenant_id`: the first tenant's cut-off once deleted everyone's history.
- Legal hold is a filter inside the delete statement, never a check after it.

A row referenced by any ledger row is deactivated, never hard-deleted. A sweep only REPORTS until each policy has a reviewed delete path. Anonymisation is irreversible and audited.

## Anti-patterns

- Direct `.delete()` on a registered soft-delete model (extension rewrites it, but
  the call is still a review defect — use the repository).
- Hand-written `deletedAt: null` / `deletedAt: { not: null }` in feature queries —
  the extension and `withDeleted` own visibility.
- Global `@unique` on a soft-delete model (blocks re-registration).
- Purging with one giant `DELETE` — batch ≤1000 + pause between batches.

See also: [database/data-access.md](database/data-access.md),
[database/indexing-and-performance.md](database/indexing-and-performance.md),
<!-- IF:modules.jobs -->
[jobs/scheduler.md](jobs/scheduler.md),
<!-- /IF -->
[database/orm-models.md](database/orm-models.md), [backend/repositories.md](backend/repositories.md)
