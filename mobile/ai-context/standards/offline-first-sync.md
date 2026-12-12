# Offline-First Sync

Field and internal apps work where the network does not: every read comes from the local database, every write lands locally first, and one sync engine reconciles with the server. This doc owns the sync rules — store shape, engine states and triggers, conflict policy, sync status UI and retention. The minimal outbox contract and Drift conventions are core ([local-storage-and-offline.md](local-storage-and-offline.md)); the full implementation is [../examples/offline-sync-queue.md](../examples/offline-sync-queue.md).

## 1. Local-first store

Every syncable entity of root `ai-context/contracts.md` §Syncable entities has one Drift table in `AppDatabase`
(drift 2.36.0) built on the `SyncColumns` mixin (`lib/core/storage/tables/sync_columns.dart`). Contracts.md is
the source of every field name, enum value and format; a table mirrors it 1:1 (Dart names that clash with
Drift, e.g. `text`, use `@JsonKey('text')`).

| Column | Type | Meaning |
|---|---|---|
| `id` | TEXT PK, UUID v7 | generated on the device at create (`IdGenerator.v7()`); the server keeps it |
| `version` | INTEGER, default 0 | server revision; 0 = never synced; sent as `baseVersion` inside the push item (no `If-Match` header) |
| `createdAt` · `updatedAt` | INTEGER, UTC ms | server instants after sync; device time while pending |
| `deletedAt` | INTEGER NULL | tombstone; deletes are soft on both sides |
| `syncStatus` | `textEnum<SyncStatus>` | `synced` · `pending` · `failed` (validation rejected) — the row marker source |

- Dates stay `YYYY-MM-DD` text, times `HH:MM` text, enums their wire strings; no tenant column (single user).
- Repositories expose `Stream<List<T>>` from Drift and `Future<Result<void>>` mutations that write locally and
  enqueue; they never hand server responses to the UI.
- Seeded rows (exercise catalog, A/B/C program) arrive through pull like any record.

HARD RULE: UI and view models read synced entities only through Drift streams; a screen that renders a network response directly, or a repository that returns remote data without upserting it, is a defect in offline-first mode.

## 2. Outbox

`OutboxEntries` (`seq`, `entity`, `entityId`, `op`, `payload`, `createdAt`, `attempts`, `nextAttemptAt`,
`lastError`, `state`, `batchKey`, `sentJson`) is the one queue, written through `OutboxQueue`
(`lib/core/sync/outbox_queue.dart`).

| Rule | Value |
|---|---|
| Ops | `upsert` (`data` = changed fields, the full record on create; contracts.md §Sync) · `delete` — nothing else |
| Coalescing | a new write for an `entityId` merges into its queued row that is not yet in a batch; a `failed` row is re-armed to `pending`; a delete of a never-synced row with no in-flight item drops the queue row and the local row |
| Batching | ≤ 100 due rows frozen into one batch: `batchKey` = the `Idempotency-Key` (UUID v4), `sentJson` = the exact items sent; a retry re-sends the same key and body |
| Retry | transport or 5xx error → backoff `2^attempts` s capped at 300 s (or `Retry-After`), same batch; never marks rows `failed` |
| Item results | `applied` → delete row, store the returned `record` (`synced`) · `STALE_VERSION` → §4 · `VALIDATION_ERROR` → row and entity `failed`, kept visible, not retried until edited · `NOT_FOUND` → drop the row |
| Batch errors | `401`/`403` → batch kept, engine paused, session layer acts · `422 IDEMPOTENCY_KEY_PAYLOAD_MISMATCH` → key released, items re-batched · envelope `VALIDATION_ERROR` → those rows `failed` |

HARD RULE: a local write and its outbox row are inserted in ONE Drift `transaction`; writing the entity and enqueuing in separate calls is forbidden.

## 3. Sync engine

`SyncEngine` (`lib/core/sync/sync_engine.dart`) is one lazy singleton; `sync()` is single-flight (a call during a
run marks one re-run) and always runs push → pull. It is enabled only while a session exists.

```dart
sealed class SyncState { const SyncState(); }
final class SyncIdle extends SyncState { const SyncIdle({this.lastSyncedAt, this.pending = 0, this.failed = 0}); … }
final class SyncRunning extends SyncState { const SyncRunning(); }
final class SyncPaused extends SyncState { const SyncPaused(); }     // signed out or token rejected
final class SyncError extends SyncState { const SyncError(this.failure, {this.pending = 0}); … }
```

| Trigger | Constraint | Source |
|---|---|---|
| Session becomes `Authenticated` (app start, sign-in) | immediate | `SyncTriggers` |
| Local write committed | 2 s debounce after the last write | repository → `SyncEngine.schedule()` |
| `onResume` | immediate | `AppLifecycleListener` in `SyncTriggers` |
| Pull-to-refresh | immediate, `force: true` | `AppRefresh` → repository `refresh()` |

Run order: 1 push due outbox batches until none is due · 2 `GET /sync/pull?cursor=<cursor>&limit=200` until
`hasMore == false`; records whose id still has an outbox row are skipped (the push answer wins), others are
upserted as `synced`, tombstones included · 3 each page's cursor is saved in `SyncMeta` in the same transaction as
its rows (one cursor for all entities) · 4 emit `SyncIdle`. A failed page keeps the last saved cursor.
`limit=200` on the delta pull is the ONE exemption to the 20–50 page-size band owned by
[repositories-and-caching.md](repositories-and-caching.md): delta pages are machine-consumed, never rendered.

HARD RULE: push runs before pull in every sync; pulling first would overwrite pending local edits with stale server rows.
HARD RULE: `SyncEngine` is the only code that sends outbox rows or moves a sync cursor; repositories enqueue and read, they never call sync endpoints.

## 4. Conflict policy

The server wins (contracts.md §Ids and conflicts). A conflict is a push item answered `STALE_VERSION`
(server `version` ≠ `baseVersion`); the result carries the server copy.

| Step | Effect |
|---|---|
| 1 | every queued row of that entity id is deleted |
| 2 | the local value is saved in `SyncConflicts` (entity, id, local JSON, server version, time) |
| 3 | the server copy is stored as `synced` |
| 4 | Settings counts the conflict notes; a "Needs review" list is MS4 in [../MAINTENANCE_NOTES.md](../MAINTENANCE_NOTES.md) |

HARD RULE: a conflict is never resolved by silently discarding either side: the server copy wins the row and the losing local value is kept in `SyncConflicts`.

## 5. Background constraints

Background execution is opportunistic on both platforms and foreground sync on `onResume` is the primary path (no background job yet: MS3); isolate storage rules and the workmanager callback contract are owned by [background-and-lifecycle.md](background-and-lifecycle.md). The background entry point calls `SyncEngine.sync()` with a 25 s budget and returns `false` on `SyncError` so the OS retries.

## 6. Sync status UI

Built today: `SyncBadge` row markers on tasks, and the Settings tab (sync state, pending / failed / conflict counts, "sync now"). The chip and review screen below are the target (MS4).

| Surface | Shows | Widget |
|---|---|---|
| App bar / rail footer | "Synced · 2 min ago" · "Syncing 3 of 12…" · "Offline · 4 pending" · "Paused — sign in" · "5 items need attention" | `SyncStatusChip` in `AppScaffold`, one instance, tap → `SyncReviewScreen` |
| Row marker | `pending` (clock), `failed` (error icon, tooltip = `lastError`) | `AppListTile(trailing: SyncBadge(status))` |
| Needs review | `failed` rows + `SyncConflicts` notes across entities, grouped by entity, newest first; empty → `AppEmptyState(variant: .noData)` "Everything is synced" | `SyncReviewScreen` under Settings → Sync |
| Detail | banner while the record is `failed`, with the primary fix action | the `AppScaffold(banner:)` slot ([component-system.md](component-system.md)) |

- Copy never promises timing; relative times through the one formatter in `core/utils/formatters.dart`.
- A failed sync never blocks local work: the UI stays interactive; `showAppSnackBar(variant: .error)` only for the manual trigger ([loading-empty-error-states.md](loading-empty-error-states.md)).

## 7. Retention

| Data | Kept | Purged by |
|---|---|---|
| Synced entity rows | per entity class: work items 90 d after `closedAt`; reference data until replaced | `SyncEngine.compact()` after a successful pull, at most once per 24 h |
| Tombstones | 30 d after sync | same |
| Outbox rows | until `2xx`; needs-attention rows until resolved | engine; user action |
| Attachment files | 30 d after file and parent are both `synced`; re-downloaded on demand | same |
| Audit rows | 90 d device-side (customer policy may shorten) | same |
| All user-scoped data | — | `StorageWiper.wipeUserData()` on logout — [local-storage-and-offline.md](local-storage-and-offline.md) |

HARD RULE: `logout()` with pending outbox rows shows "N unsynced changes will be lost" and requires confirmation; pending rows never survive into another user's session.

## 8. Tests

- `test/core/sync/sync_engine_test.dart` on `AppDatabase.forTesting(NativeDatabase.memory())` with `FakeSyncApi`:
  cursor paging until `hasMore == false`, `STALE_VERSION` → server copy + conflict note, a retried batch reuses its
  `Idempotency-Key` and body, `VALIDATION_ERROR` rows stay `failed`, push-before-pull, single-flight, pause.
- `test/core/sync/outbox_queue_test.dart`: coalescing, re-arm of `failed`, delete of a never-synced row.
- `test/integration/sync_round_trip_test.dart` (tag `integration`): two devices against the running backend.

## Anti-patterns

- `await api.create(…)` followed by `db.insert(…)` — two writes, no transaction, server response rendered directly.
- `syncStatus: SyncStatus.synced` written by a repository after its own network call.
- Pull before push; a cursor advanced after a failed page.
- `Timer.periodic` sync loops; "syncs every 15 minutes" in UI copy.
- A `STALE_VERSION` answered by re-sending the local row with the new `version` (silent client-wins), or by dropping the local value without a `SyncConflicts` note.
- A new `Idempotency-Key` for a retry of the same batch; a transport error that marks rows `failed`.
- A second queue (sqflite table, Hive box, in-memory list) beside `Outbox`.

See also: [local-storage-and-offline.md](local-storage-and-offline.md) · [background-and-lifecycle.md](background-and-lifecycle.md) · [repositories-and-caching.md](repositories-and-caching.md) · [networking.md](networking.md) · [data-capture-and-forms-at-scale.md](data-capture-and-forms-at-scale.md) · [enterprise-ux-conventions.md](enterprise-ux-conventions.md) · [../examples/offline-sync-queue.md](../examples/offline-sync-queue.md)
