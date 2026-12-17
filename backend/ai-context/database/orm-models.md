# ORM models — grouped catalog

One-line purpose per model, grouped by domain, so an agent can locate the right table
without reading the full schema. Field-level detail lives in **`prisma/schema.prisma`** —
this doc is the map, not the schema.

> **Keep-in-sync rule:** when a model is added, removed, or repurposed, update the
> matching group here (one line per model) and the total count below. The count is
> **counted** from `prisma/schema.prisma`, never guessed.

All **21 models** (and 18 enums) in `prisma/schema.prisma`, grouped by domain. One line per model: purpose + key relation.

## Auth & identity (4)

| Model | Purpose |
|-------|---------|
| `User` | The one account (owner, written by `bootstrap:owner`): `username` unique, argon2id `passwordHash`, `passwordChangedAt`, `isActive`; `id` (UUID v7) is the client identity |
| `Session` | One row per issued refresh token: SHA-256 `refreshTokenHash` (unique), `familyId` (reuse revokes the family), client block, `revokedAt` + `revokeReason` (enum `SessionRevokeReason`) |
| `UserSettings` | The user's targets (gym days/week, protein g, kcal, water L, sleep h, load step kg), `userId` PK; defaults from the sheet's "Ayarlar"; written by `npm run seed`, route `PATCH /me/settings` planned |
| `SecurityEvent` | Sign-in attempts (failed ones too), logout, lockout, token reuse, guard refusals of writes (`ACCESS_DENIED`); enums `SecurityEventType`, `SecurityEventResult`; retention per [../security/session-and-device-tracking.md](../security/session-and-device-tracking.md) (job not built) |

## Syncable entities (16)

Owned one module each, reached by the `sync` module only through the module's exported `*Sync` port
(`#core/sync/sync-entity`). Every row: client UUID v7 `id` (no default), `userId` → `User` (cascade),
`version`, `changeSeq` (`@@unique([userId, changeSeq])`: the pull cursor), `createdAt`, `updatedAt`,
`deletedAt` (registered soft delete). References between them (`projectId`, `weekId`, `exerciseId`, `categoryId`) are
plain uuids checked per push item for the same owner, never foreign keys: a tombstoned parent stays
referable and an offline child never fails on order. Fields and enums: root `ai-context/contracts.md`.

| Module | Models |
|-------|---------|
| planning | `Week`, `TimeBlock`, `DailyCheckIn`, `WeeklyGoal` |
| tasks | `Task`, `Project` |
| course | `CourseDeadline`, `CourseTopic` |
| workouts | `Exercise`, `ProgramItem`, `WorkoutSet` (catalog + A/B/C program seeded) |
| nutrition | `Meal`, `BodyMeasurement` |
| notes | `Note` (`tags` is `text[]`) |
| expenses | `ExpenseCategory` (owner's own; 7 defaults seeded), `Expense` (`amount` `Decimal(12,2)` + enum `Currency` TRY/USD/EUR/GBP; on the wire a decimal string, never a number) |

## Reliability & delivery (2)

| Model | Purpose |
|-------|---------|
| `SyncCounter` | One row per user: the last change sequence; `nextChangeSeq` (`#db/change-seq`) increments it first in every syncable write, its row lock serialising that user's writes |
| `OutboxEvent` | Append-only must-deliver events, written inside `withTx`; no relay yet ([../architecture/domain-events-and-outbox.md](../architecture/domain-events-and-outbox.md)) |

## Ops & system (1)

| Model | Purpose |
|-------|---------|
| `SystemConfig` | Runtime config registry rows (`key`, JSON `value`, `version`) |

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
| Auth & identity | `User`, `RefreshToken`, `UserSession`, verification tokens |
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
  (retention windows live in [soft-delete-and-retention.md](soft-delete-and-retention.md)).
- Note which interceptor or job writes system tables (e.g. "`AuditLog` — written by
  `AuditInterceptor`", "`OutboxEvent` — written inside `withTx`, drained by the
  relay per [../architecture/domain-events-and-outbox.md](../architecture/domain-events-and-outbox.md)").

## Cross-references

A heavy domain's group ends with a pointer to its deep-dive doc, e.g.
`../integrations/README.md`, `../jobs/background-jobs.md`,
`../standards/idempotency.md` for `IdempotencyKey` semantics,
`../integrations/webhooks-inbound.md` for `WebhookEvent`.

See also: [migrations.md](migrations.md), [data-access.md](data-access.md),
[soft-delete-and-retention.md](soft-delete-and-retention.md)
