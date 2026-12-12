# Example: offline sync queue (as built)

The offline-first write path for `task`, abridged from the real files: the Drift tables, the transactional write
in the local source, `OutboxQueue`, and `SyncEngine` push → pull with server-wins conflicts. The wire contract
(`POST /sync/push`, `GET /sync/pull`, item results) is root `ai-context/contracts.md` §Sync; the rules are
[../standards/offline-first-sync.md](../standards/offline-first-sync.md). When this example and the source
files disagree, the source files win and this example is re-verified ([README.md](README.md)).

## Tables

```dart
// lib/core/storage/tables/sync_columns.dart — mixed into every syncable table
mixin SyncColumns on Table {
  TextColumn get id => text()();                                   // UUID v7, minted on the device
  IntColumn get version => integer().withDefault(const Constant(0))(); // 0 = never synced
  IntColumn get createdAt => integer().map(const InstantConverter())();
  IntColumn get updatedAt => integer().map(const InstantConverter())();
  IntColumn get deletedAt => integer().map(const InstantConverter()).nullable()();
  TextColumn get syncStatus => textEnum<SyncStatus>()();           // synced | pending | failed
  @override
  Set<Column<Object>> get primaryKey => {id};
}

// lib/core/storage/tables/tasks.dart — fields exactly as contracts.md §Syncable entities
@DataClassName('TaskRow')
class Tasks extends Table with SyncColumns {
  TextColumn get title => text()();
  TextColumn get area => text()();                                 // wire enum string
  TextColumn get projectId => text().nullable()();
  TextColumn get priority => text()();                             // default 'medium' set by the repository
  TextColumn get dueDate => text().nullable()();                   // YYYY-MM-DD
  TextColumn get status => text()();
  IntColumn get completedAt => integer().map(const InstantConverter()).nullable()();
  TextColumn get note => text().nullable()();
}
```

The outbox table (`OutboxEntries`, with `batchKey` + `sentJson`) is listed in
[../standards/local-storage-and-offline.md](../standards/local-storage-and-offline.md); `SyncMeta` holds the one
pull cursor and `last_synced_at`; `SyncConflicts` keeps the local value that lost a `STALE_VERSION`.

## Write path: entity + outbox row in one transaction

```dart
// lib/features/tasks/data/sources/task_local_source.dart
Future<bool> save({required TaskRow after, TaskRow? before}) =>
    _db.transaction(() async {
      final next = wireData(after);                    // record fields minus system fields
      final patch = before == null
          ? next                                       // create: every field
          : {
              for (final e in next.entries)
                if (!_same(wireData(before)[e.key], e.value)) e.key: e.value,
            };
      if (patch.isEmpty) return false;
      await _db.into(_db.tasks).insertOnConflictUpdate(
            after.copyWith(syncStatus: SyncStatus.pending),
          );
      await _outbox.enqueueUpsert(entity, after.id, patch);
      return true;
    });

Future<void> delete(TaskRow row, DateTime now) => _db.transaction(() async {
  final outcome =
      await _outbox.enqueueDelete(entity, row.id, neverSynced: row.version == 0);
  if (outcome == EnqueueOutcome.droppedLocal) {     // the server never saw it
    await (_db.delete(_db.tasks)..where((t) => t.id.equals(row.id))).go();
    return;
  }
  // otherwise: soft delete locally (deletedAt, syncStatus: pending)
});
```

`TaskRepositoryImpl` validates the draft, mints the id with `IdGenerator.v7()`, calls `save`, then
`SyncEngine.schedule()` (2 s debounce). It returns `Result<void>` and never throws.

`OutboxQueue.enqueueUpsert` merges the patch into the entity's queued row that is not yet in a batch (a `failed`
row is re-armed to `pending`); a row already frozen into a batch is never edited, so a new row is added.

## Push: a frozen batch, one key, reused on retry

```dart
// lib/core/sync/sync_engine.dart (abridged)
Future<_Batch?> _nextBatch({required bool force}) => _db.transaction(() async {
  final inFlight = await (_db.select(_db.outboxEntries)
        ..where((o) => o.batchKey.isNotNull())
        ..orderBy([(o) => OrderingTerm.asc(o.seq)]))
      .get();
  if (inFlight.isNotEmpty) {                         // unconfirmed batch: same key, same body
    final due = inFlight.first.nextAttemptAt;
    if (!force && due != null && due > _now) return null;
    final key = inFlight.first.batchKey!;
    final rows = inFlight.where((r) => r.batchKey == key).toList();
    return _Batch(key, rows, [for (final r in rows) jsonDecode(r.sentJson!) as Map<String, Object?>]);
  }
  final candidates = /* pending + due rows by seq */ ..limit(batchSize);   // batchSize = 100
  final key = _ids.v4();                                                   // the Idempotency-Key
  for (final row in candidates) {
    final mutation = await _mutationFor(row);        // {entity, op, id, baseVersion?, data?}
    // freeze: write batchKey + sentJson on the row before anything is sent
  }
  return _Batch(key, rows, mutations);
});

Future<Map<String, Object?>> _mutationFor(OutboxEntry row) async {
  final version = await _versionOf(row.entity, row.entityId);
  return {
    'entity': row.entity,
    'op': row.op.name,                               // upsert | delete
    'id': row.entityId,
    if (version > 0) 'baseVersion': version,
    if (row.op == OutboxOp.upsert) 'data': jsonDecode(row.payload),
  };
}
```

## Item results

```dart
if (result.applied) {
  await _deleteRow(row.seq);
  await _storeServerCopy(row.entity, row.entityId, result.record); // only `version` if newer edits are queued
  continue;
}
switch (result.code) {
  case 'STALE_VERSION':
    await _serverWins(row, result);   // drop queued rows of the id, note in SyncConflicts, store server copy
  case 'NOT_FOUND':
    await _deleteRow(row.seq);
  default:                            // VALIDATION_ERROR: row + entity `failed`, visible, not retried
    await _markRowFailed(row, jsonEncode(result.errors ?? const {}));
}
```

Batch-level failures (`_onBatchFailure`):

| Failure | Effect |
|---|---|
| `UnauthorizedFailure` / `ForbiddenFailure` | batch kept, run stops, engine `SyncPaused`; the session layer refreshes or signs out |
| `ServerFailure(code: 'IDEMPOTENCY_KEY_PAYLOAD_MISMATCH')` | batch released; re-frozen under a new key next run |
| `ValidationFailure` (envelope refused) | every row of the batch `failed` (a client bug) |
| anything else (timeout, offline, 5xx, 429) | `attempts + 1`, `nextAttemptAt = now + min(2^attempts, 300) s` or `Retry-After`; key and body kept |

## Pull: cursor until `hasMore == false`

```dart
Future<Failure?> _pull() async {
  var cursor = await _meta(_cursorKey);
  while (true) {
    final result = await _api.pull(cursor: cursor);  // limit 200
    switch (result) {
      case Err(:final failure):
        return failure;                              // the last saved cursor stays
      case Ok(value: final page):
        await _db.transaction(() async {
          final queued = await _queuedIds();
          for (final change in page.changes) {
            final id = change.record['id'];
            if (id is! String || queued.contains(id)) continue; // local edit still queued
            await _upsertServerRow(change.entity, change.record); // tombstones included
          }
          if (page.cursor != null) await _setMeta(_cursorKey, page.cursor!);
        });
        cursor = page.cursor ?? cursor;
        if (!page.hasMore) return null;
    }
  }
}
```

`_upsertServerRow` looks the entity up in `SyncRegistry` (wire name → `Row.fromJson`) and writes the row as
`synced`; unknown entity names are skipped and logged.

## Tests

```dart
// test/core/sync/sync_engine_test.dart
test('a retried batch reuses its Idempotency-Key and body', () async {
  await tasks.save(after: row('a'));
  await tasks.save(after: row('b'));
  api.pushAnswers.add(const TimeoutFailure());
  await engine.sync();
  expect(engine.state.value, isA<SyncError>());

  await tasks.save(after: row('c'));                 // stays out of the unconfirmed batch
  await engine.sync(force: true);
  expect(api.pushes[1].key, api.pushes[0].key);
  expect(jsonEncode(api.pushes[1].mutations), jsonEncode(api.pushes[0].mutations));
  expect(api.pushes[2].key, isNot(api.pushes[0].key));
  expect(api.pushes[2].mutations.single['id'], 'c');
  expect(await outbox(), isEmpty);
});
```

Other cases in the same file: push before pull, cursor paging, tombstones, queued rows never overwritten by pull,
`STALE_VERSION` → server copy + conflict note, `VALIDATION_ERROR` kept as `failed`, backoff, 100-item batches,
`NOT_FOUND`, unauthorized pause, single-flight. The live proof is `test/integration/sync_round_trip_test.dart`
(`flutter test --tags integration` with `DEV_API_KEY` set).
