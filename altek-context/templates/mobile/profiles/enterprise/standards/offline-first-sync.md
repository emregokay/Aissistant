# Offline-First Sync

Field and internal apps work where the network does not: every read comes from the local database, every write lands locally first, and one sync engine reconciles with the server. This doc owns the sync rules — store shape, engine states and triggers, conflict policy, sync status UI and retention. The minimal outbox contract and Drift conventions are core ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)); the full implementation is [examples/offline-sync-queue.md](examples/offline-sync-queue.md).

## 1. Local-first store

Every synced entity table in `AppDatabase` (drift 2.35.1, 2026-10) carries these sync columns in addition to the core `id` / `updatedAt` / `deletedAt` / `dirty` set.

| Column | Type | Meaning |
|---|---|---|
| `id` | TEXT PK, UUID v7 | generated on the device at create; the server keeps it — no server-assigned ids for synced entities |
| `version` | INTEGER | server revision, echoed on update (`If-Match: "<version>"`) for conflict detection |
| `updatedAt` | INTEGER, UTC ms | server time after sync; device time while pending |
| `deletedAt` | INTEGER NULL | tombstone; rows are never hard-deleted while pending |
| `syncStatus` | `textEnum<SyncStatus>` | `synced` · `pending` · `failed` · `conflict` — the UI marker source (`dirty` ≡ `syncStatus != synced`) |
| `baseJson` | TEXT NULL | the row as last received from the server, kept while `pending`; enables the 3-way field merge (§4) |
| `tenantId` | TEXT | partition key — [standards/enterprise-auth-and-sso.md](standards/enterprise-auth-and-sso.md) |

- Repositories expose `Stream<List<T>>` / `Stream<T?>` from Drift and `Future<Result<void>>` mutations that write locally and enqueue; they never hand server responses to the UI.
- Reference data (lookups, catalogs) is read-only on the device: pulled by delta, always `synced`, no outbox rows.
- Attachments are files with a DB row ([standards/data-capture-and-forms-at-scale.md](standards/data-capture-and-forms-at-scale.md)); outbox payloads reference them by id.

HARD RULE: UI and view models read synced entities only through Drift streams; a screen that renders a network response directly, or a repository that returns remote data without upserting it, is a defect in offline-first mode.

## 2. Outbox

The core `Outbox` table (`seq`, `entity`, `entityId`, `op`, `payload`, `createdAt`, `attempts`, `nextAttemptAt`, `lastError`) is the queue; this profile adds:

| Rule | Value |
|---|---|
| Ordering | FIFO by `seq`; a failed row blocks later rows of the SAME `entityId` only — other entities continue |
| Coalescing | a new `update` for an `entityId` with a pending `update` merges its JSON patch into that row (one request, latest fields); `create` followed by `delete` while pending removes both and the local row |
| Payload | `update`: JSON patch of changed fields + `baseVersion`; `create`: full body; `delete`: empty; all carry `clientUpdatedAt` |
| Idempotency | `Idempotency-Key: <seq>-<deviceId>`, server dedupe window 24 h — [standards/networking.md](standards/networking.md) |
| Retry | backoff `2^attempts` s capped at 300 s; after 5 failed attempts the row is needs-attention and the entity is `failed` (core) |
| Terminal | `2xx` → delete row, entity `synced`, `version`/`updatedAt` from the response · `409` → §4 · `400`/`422` → `failed` with the server message, not retried · `401`/`403` → engine `paused`, session layer acts |

HARD RULE: a local write and its outbox row are inserted in ONE Drift `transaction`; writing the entity and enqueuing in separate calls is forbidden.

## 3. Sync engine

`SyncEngine` (`lib/core/sync/sync_engine.dart`) is one instance; `sync()` is single-flight (a call during a run returns the running future) and always runs push → pull.

```dart
sealed class SyncState { const SyncState(); }
final class SyncIdle extends SyncState    { const SyncIdle({required this.lastSyncedAt, required this.pending}); final DateTime? lastSyncedAt; final int pending; }
final class SyncPushing extends SyncState { const SyncPushing({required this.done, required this.total}); final int done, total; }
final class SyncPulling extends SyncState { const SyncPulling(this.entity); final String entity; }
final class SyncPaused extends SyncState  { const SyncPaused(this.reason); final SyncPauseReason reason; } // offline · unauthenticated · locked
final class SyncError extends SyncState   { const SyncError(this.failure, {required this.pending}); final Failure failure; final int pending; }
```

| Trigger | Constraint | Source |
|---|---|---|
| Local write committed | 2 s after the last write, only while `online` | repository → `SyncEngine.schedule()` |
| `onlineRestored` | immediate | `ConnectivityService` — [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) |
| `onResume` | when `lastSyncedAt` is > 5 min old | `AppLifecycleListener` — same doc |
| Pull-to-sync | immediate, progress visible | `AppRefresh` on list screens |
| Background job | Android periodic ≥ 15 min with network constraint; iOS opportunistic | workmanager 0.10.10 (2026) — same doc |
<!-- IF:mobile.push -->
| Silent push `{type: 'sync', entity}` | immediate pull of that entity | [standards/push-notifications.md](standards/push-notifications.md) |
<!-- /IF -->

Run order: 1 drain the outbox FIFO (§2) · 2 per entity `GET {{API_VERSION_PREFIX}}/{{RESOURCES}}?since=<cursor>&limit=200` until `hasMore == false`, upserting rows whose local copy is `synced` and applying tombstones (pending local copies go through §4) · 3 persist `StorageKeys.syncCursor(entity)` (key function this profile adds; wiped with `userScoped`) · 4 emit `SyncIdle`. A failure in step 1 or 2 emits `SyncError` and keeps the cursors of completed entities. `limit=200` on the delta pull is the ONE exemption to the 20–50 page-size band owned by [standards/repositories-and-caching.md](standards/repositories-and-caching.md): delta pages are machine-consumed, never rendered.

HARD RULE: push runs before pull in every sync; pulling first would overwrite pending local edits with stale server rows.
HARD RULE: `SyncEngine` is the only code that sends outbox rows or moves a sync cursor; repositories enqueue and read, they never call sync endpoints.

## 4. Conflict policy

A conflict is a `409` on push (server `version` ≠ `baseVersion`) or a pulled row whose local copy is `pending`.

| Data class | Policy | Result |
|---|---|---|
| Reference data; server-owned fields (`approvedAt`, `assignedTo`, `status`) | server-wins | local value replaced; the pending patch to those fields is dropped and logged at `warning` |
| The user's own drafts, not yet submitted | client-wins | local row kept, `baseJson` + `version` refreshed, patch re-sent |
| Records edited by several roles (forms) | field-level 3-way merge against `baseJson`: one side changed → take it; both changed → conflict | merged rows re-queued automatically; conflicting fields → `syncStatus = conflict` |
| Deletes | server tombstone wins over a local edit; a local delete of a server-edited row asks the user | `conflict`, both versions kept |
| Attachments | immutable, keyed by hash | no conflict possible |

- Each entity declares its policy once: `SyncPolicy.forEntity('{{RESOURCE}}')` → `(defaultPolicy, serverOwnedFields, mergeableFields)` in `lib/core/sync/sync_policy.dart`; repositories never decide.
- `conflict` rows show in "Needs review" (§6): local vs server per field, "Keep mine" / "Use server" per field, "Apply" re-queues a patch with the server `version`.
- Every resolution is one `warning` log.
<!-- IF:mobile.analytics -->
- Every resolution also emits one analytics event (`sync_conflict_resolved`: entity, field count — no values).
<!-- /IF -->

HARD RULE: a conflict is never resolved by silently discarding either side; last-write-wins applies only to fields listed in `serverOwnedFields` or to single-field entities.

## 5. Background constraints

Background execution is opportunistic on both platforms and foreground sync on `onResume` / `onlineRestored` is the primary path; isolate storage rules and the workmanager callback contract are owned by [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md). The background entry point calls `SyncEngine.sync()` with a 25 s budget and returns `false` on `SyncError` so the OS retries.

## 6. Sync status UI

| Surface | Shows | Widget |
|---|---|---|
| App bar / rail footer | "Synced · 2 min ago" · "Syncing 3 of 12…" · "Offline · 4 pending" · "Paused — sign in" · "5 items need attention" | `SyncStatusChip` in `AppScaffold`, one instance, tap → `SyncReviewScreen` |
| Row marker | `pending` (clock), `failed` (error icon, tooltip = `lastError`), `conflict` (merge icon) | `AppListTile(trailing: SyncBadge(status))` |
| Needs review | `failed` + `conflict` rows across entities, grouped by entity, newest first; empty → `AppEmptyState(variant: .noData)` "Everything is synced" | `SyncReviewScreen` under Settings → Sync |
| Detail | banner while the record is `conflict` or `failed`, with the primary fix action | the `AppScaffold(banner:)` slot ([standards/component-system.md](standards/component-system.md)) |

- Copy never promises timing; relative times through the one formatter in `core/utils/formatters.dart`.
- A failed sync never blocks local work: the UI stays interactive; `showAppSnackBar(variant: .error)` only for the manual trigger ([standards/loading-empty-error-states.md](standards/loading-empty-error-states.md)).

## 7. Retention

| Data | Kept | Purged by |
|---|---|---|
| Synced entity rows | per entity class: work items 90 d after `closedAt`; reference data until replaced | `SyncEngine.compact()` after a successful pull, at most once per 24 h |
| Tombstones | 30 d after sync | same |
| Outbox rows | until `2xx`; needs-attention rows until resolved | engine; user action |
| Attachment files | 30 d after file and parent are both `synced`; re-downloaded on demand | same |
| Audit rows | 90 d device-side (customer policy may shorten) | same |
| All user-scoped data | — | `StorageWiper.wipeUserData()` on logout — [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) |

HARD RULE: `logout()` with pending outbox rows shows "N unsynced changes will be lost" and requires confirmation; pending rows never survive into another user's session.

## 8. Tests

- `test/core/sync/sync_engine_test.dart` on `NativeDatabase.memory()` with a fake API: FIFO order, coalescing, backoff schedule, `409` → merge / conflict, cursor persistence, single-flight, push-before-pull.
- Goldens: `SyncStatusChip` × 5 states; `SyncReviewScreen` with one conflict.
- Patrol: airplane mode → create → reconnect → the row is `synced` within 10 s.

## Anti-patterns

- `await api.create(…)` followed by `db.insert(…)` — two writes, no transaction, server response rendered directly.
- `syncStatus: SyncStatus.synced` written by a repository after its own network call.
- Pull before push; a cursor advanced after a failed page.
- `Timer.periodic` sync loops; "syncs every 15 minutes" in UI copy.
- A `409` answered by re-sending the local row with the new `version` (silent client-wins) or by dropping the patch (silent server-wins) for mergeable fields.
- `delete(outbox)` on a row that failed 5 times; a `conflict` row without a visible marker.
- A second queue (sqflite table, Hive box, in-memory list) beside `Outbox`.

See also: [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) · [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) · [standards/repositories-and-caching.md](standards/repositories-and-caching.md) · [standards/networking.md](standards/networking.md) · [standards/data-capture-and-forms-at-scale.md](standards/data-capture-and-forms-at-scale.md) · [standards/enterprise-ux-conventions.md](standards/enterprise-ux-conventions.md) · [examples/offline-sync-queue.md](examples/offline-sync-queue.md)
