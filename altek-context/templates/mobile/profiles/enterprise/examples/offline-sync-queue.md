# Example: Offline Sync Queue

A complete offline-first write path for `{{RESOURCE}}`: Drift entity + outbox tables, the repository's transactional write, `SyncEngine` with push → pull, 3-way field merge on `409`, state-management wiring and tests. Rules live in [standards/offline-first-sync.md](standards/offline-first-sync.md) and [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md); this file is the reference implementation.

## Files

| File | Role |
|---|---|
| `lib/core/storage/tables/{{RESOURCE}}_table.dart` | entity table with sync columns |
| `lib/core/storage/tables/outbox_table.dart` | core outbox (unchanged) |
| `lib/features/{{RESOURCE}}/data/repositories/{{RESOURCE}}_repository_impl.dart` | stream reads, transactional writes |
| `lib/core/sync/sync_engine.dart` · `sync_policy.dart` · `conflict_resolver.dart` | the engine |
| `test/core/sync/sync_engine_test.dart` | behaviour tests |

## Tables

```dart
// lib/core/storage/tables/{{RESOURCE}}_table.dart
import 'package:drift/drift.dart';

enum SyncStatus { synced, pending, failed, conflict }

@DataClassName('{{RESOURCE_CLASS}}Row')
class {{RESOURCE_CLASS}}Table extends Table {
  TextColumn get id => text()();                                   // UUID v7, device-generated
  TextColumn get tenantId => text()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get status => text()();                               // server-owned
  IntColumn get version => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();                          // UTC ms
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get syncStatus => textEnum<SyncStatus>().withDefault(const Constant('synced'))();
  TextColumn get baseJson => text().nullable()();                  // server copy while pending
  @override Set<Column> get primaryKey => {id};
}
```

The `Outbox` table is the core contract verbatim (`seq`, `entity`, `entityId`, `op`, `payload`, `createdAt`, `attempts`, `nextAttemptAt`, `lastError`).

## Repository: read streams, write + enqueue in one transaction

```dart
// lib/features/{{RESOURCE}}/data/repositories/{{RESOURCE}}_repository_impl.dart
final class {{RESOURCE_CLASS}}RepositoryImpl implements {{RESOURCE_CLASS}}Repository {
  {{RESOURCE_CLASS}}RepositoryImpl(this._db, this._sync, this._clock, this._ids);
  final AppDatabase _db; final SyncEngine _sync; final Clock _clock; final IdGenerator _ids;

  @override
  Stream<List<{{RESOURCE_CLASS}}>> watchAll() => (_db.select(_db.{{RESOURCE}}Table)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
      .watch()
      .map((rows) => rows.map({{RESOURCE_CLASS}}Mapper.fromRow).toList(growable: false));

  @override
  Future<Result<void>> updateNotes(String id, String notes) async {
    final now = _clock.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      final row = await (_db.select(_db.{{RESOURCE}}Table)..where((t) => t.id.equals(id))).getSingle();
      await (_db.update(_db.{{RESOURCE}}Table)..where((t) => t.id.equals(id))).write(
        {{RESOURCE_CLASS}}TableCompanion(
          notes: Value(notes), updatedAt: Value(now),
          syncStatus: const Value(SyncStatus.pending),
          baseJson: Value(row.baseJson ?? jsonEncode(row.toJson())), // snapshot the server copy once
        ),
      );
      await _db.enqueueOrCoalesce(entity: '{{RESOURCE}}', entityId: id, op: OutboxOp.update,
          patch: {'notes': notes}, baseVersion: row.version, clientUpdatedAt: now);
    });
    _sync.schedule();                       // debounced 2 s inside the engine
    return const Ok(null);
  }
}
```

`enqueueOrCoalesce` (on `AppDatabase`) merges the patch into an existing pending `update` row for the same `entityId`, otherwise inserts a new outbox row.

## Sync engine

```dart
// lib/core/sync/sync_engine.dart
final class SyncEngine {
  SyncEngine(this._db, this._api, this._policy, this._status, this._log);
  final AppDatabase _db; final SyncApi _api; final SyncPolicy _policy;
  final ValueListenable<NetworkStatus> _status; final AppLogger _log;

  final _state = ValueNotifier<SyncState>(const SyncIdle(lastSyncedAt: null, pending: 0));
  ValueListenable<SyncState> get state => _state;
  Future<void>? _running; Timer? _debounce;

  void schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () => unawaited(sync()));
  }

  Future<void> sync() => _running ??= _run().whenComplete(() => _running = null); // single-flight

  Future<void> _run() async {
    if (_status.value != NetworkStatus.online) { _state.value = const SyncPaused(.offline); return; }
    try {
      await _push();
      for (final entity in _policy.entities) { await _pull(entity); }
      _state.value = SyncIdle(lastSyncedAt: DateTime.now().toUtc(), pending: await _db.outboxCount());
    } on Failure catch (f) {
      _state.value = SyncError(f, pending: await _db.outboxCount());
    }
  }

  Future<void> _push() async {
    final rows = await _db.dueOutbox(limit: 50);           // nextAttemptAt <= now, FIFO by seq
    final blocked = <String>{};
    for (final (i, row) in rows.indexed) {
      if (blocked.contains(row.entityId)) continue;
      _state.value = SyncPushing(done: i, total: rows.length);
      switch (await _api.send(row, idempotencyKey: '${row.seq}-${await _db.deviceId()}')) {
        case Ok(value: final res):
          await _db.transaction(() async {
            await _db.markSynced(row.entity, row.entityId, version: res.version, updatedAt: res.updatedAt);
            await _db.deleteOutbox(row.seq);
          });
        case Err(failure: ServerFailure(status: 409, cause: DioException(response: Response(data: final Map<String, Object?> serverRow)))):
          await _resolveConflict(row, serverRow);           // 409 body = server row; no extra Failure leaf
        case Err(failure: ValidationFailure() || ServerFailure(code: >= 400 && < 500)):
          await _db.failOutbox(row.seq, retry: false); blocked.add(row.entityId);
        case Err(failure: UnauthorizedFailure() || ForbiddenFailure()):
          _state.value = const SyncPaused(.unauthenticated); return;
        case Err(failure: final f):
          final attempts = row.attempts + 1;
          final delay = Duration(seconds: math.min(math.pow(2, attempts).toInt(), 300));
          await _db.bumpOutbox(row.seq, attempts: attempts, nextAttemptAt: DateTime.now().add(delay), error: f.toString());
          blocked.add(row.entityId);
          if (attempts >= 5) await _db.markFailed(row.entity, row.entityId);
      }
    }
  }

  Future<void> _pull(String entity) async {
    _state.value = SyncPulling(entity);
    var cursor = await _db.syncCursor(entity);
    do {
      final page = await _api.delta(entity, since: cursor, limit: 200);
      await _db.transaction(() async {
        for (final remote in page.rows) {
          final local = await _db.rowOf(entity, remote.id);
          if (local?.syncStatus == SyncStatus.pending) continue;      // §4 merge happens on push
          remote.deletedAt == null ? await _db.upsertFromServer(entity, remote) : await _db.tombstone(entity, remote.id);
        }
        await _db.setSyncCursor(entity, page.nextCursor);              // only after the page committed
      });
      cursor = page.nextCursor;
    } while (page.hasMore);
  }
}
```

## Conflict resolution (`409`)

```dart
// lib/core/sync/conflict_resolver.dart
Future<void> _resolveConflict(OutboxRow row, Map<String, Object?> server) async {
  final local = await _db.rowOf(row.entity, row.entityId);
  final base = jsonDecode(local!.baseJson!) as Map<String, Object?>;
  final patch = jsonDecode(row.payload) as Map<String, Object?>;
  final rules = _policy.forEntity(row.entity);
  final merged = <String, Object?>{}; final conflicts = <String>[];

  for (final field in patch.keys) {
    final localChanged = patch[field] != base[field];
    final serverChanged = server[field] != base[field];
    if (rules.serverOwnedFields.contains(field)) continue;           // server-wins: drop silently, log once below
    if (localChanged && !serverChanged) merged[field] = patch[field]; // only we changed it
    else if (localChanged && serverChanged) conflicts.add(field);     // both changed → user decides
  }
  await _db.transaction(() async {
    await _db.upsertFromServer(row.entity, server, keepPending: conflicts.isNotEmpty || merged.isNotEmpty);
    await _db.deleteOutbox(row.seq);
    if (conflicts.isNotEmpty) {
      await _db.markConflict(row.entity, row.entityId, fields: conflicts, localPatch: patch);
    } else if (merged.isNotEmpty) {
      await _db.enqueueOrCoalesce(entity: row.entity, entityId: row.entityId, op: OutboxOp.update,
          patch: merged, baseVersion: server['version'] as int, clientUpdatedAt: DateTime.now().toUtc().millisecondsSinceEpoch);
    }
  });
  _log.warn('sync.conflict entity=${row.entity} fields=${conflicts.length}');       // no values
}
```

`SyncReviewScreen` reads `markConflict` rows (`syncStatus == conflict`, `conflictJson`) and re-queues a patch with the chosen fields and the current server `version`.

## Wiring

<!-- IF:mobile.state=riverpod -->
```dart
// lib/core/sync/sync_providers.dart
@Riverpod(keepAlive: true)
SyncEngine syncEngine(Ref ref) {
  final engine = SyncEngine(ref.watch(appDatabaseProvider), ref.watch(syncApiProvider),
      ref.watch(syncPolicyProvider), ref.watch(connectivityServiceProvider).status, ref.watch(appLoggerProvider));
  ref.listen(onlineRestoredProvider, (_, __) => unawaited(engine.sync()));
  ref.listen(resumedAfterProvider(const Duration(minutes: 5)), (_, __) => unawaited(engine.sync()));
  ref.onDispose(engine.dispose);
  return engine;
}
@riverpod
SyncState syncState(Ref ref) => ref.watch(syncEngineProvider).state.toProvider(ref); // ValueListenable → provider helper
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
// lib/app/di/injection.dart (injectable module)
@lazySingleton
SyncEngine syncEngine(AppDatabase db, SyncApi api, SyncPolicy policy, ConnectivityService net, AppLogger log) {
  final engine = SyncEngine(db, api, policy, net.status, log);
  net.onlineRestored.listen((_) => unawaited(engine.sync()));
  getIt<AppLifecycle>().resumedAfter(const Duration(minutes: 5)).listen((_) => unawaited(engine.sync()));
  return engine;
}
// SyncStatusCubit exposes engine.state as a BlocBuilder-friendly stream for SyncStatusChip.
```
<!-- /IF -->

The background entry point ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) constructs the same engine against `AppDatabase` with `shareAcrossIsolates: true` and returns `engine.state.value is! SyncError`.

## Tests

```dart
// test/core/sync/sync_engine_test.dart
void main() {
  late AppDatabase db; late FakeSyncApi api; late SyncEngine engine; late ValueNotifier<NetworkStatus> net;
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    api = FakeSyncApi(); net = ValueNotifier(NetworkStatus.online);
    engine = SyncEngine(db, api, testPolicy, net, FakeLogger());
  });
  tearDown(() => db.close());

  test('drains FIFO and sends the seq as idempotency key', () async {
    await db.seedPending(['a', 'b', 'c']);
    await engine.sync();
    expect(api.sent.map((s) => s.row.entityId), ['a', 'b', 'c']);
    expect(api.sent.first.idempotencyKey, startsWith('1-'));
    expect(await db.outboxCount(), 0);
  });

  test('coalesces two updates of one entity into one request', () async {
    await repo(db, engine).updateNotes('a', 'first');
    await repo(db, engine).updateNotes('a', 'second');
    expect(await db.outboxCount(), 1);
    await engine.sync();
    expect(jsonDecode(api.sent.single.row.payload), containsPair('notes', 'second'));
  });

  test('backs off 2^n seconds and marks failed after 5 attempts', () async {
    api.failWith(const NetworkFailure());
    await db.seedPending(['a']);
    for (var i = 1; i <= 5; i++) { await engine.sync(); await db.fastForwardOutbox(); }
    final row = await db.rowOf('{{RESOURCE}}', 'a');
    expect(row!.syncStatus, SyncStatus.failed);
    expect(api.attempts, 5);
  });

  test('409 with both sides changed → conflict; one side changed → merged and re-queued', () async {
    await db.seedServerRow('a', {'notes': 'base', 'title': 'base', 'version': 3});
    await repo(db, engine).updateNotes('a', 'mine');
    api.conflictWith({'notes': 'theirs', 'title': 'base', 'version': 4});
    await engine.sync();
    expect((await db.rowOf('{{RESOURCE}}', 'a'))!.syncStatus, SyncStatus.conflict);
  });

  test('pull never advances the cursor on a failed page and skips pending rows', () async {
    api.deltaPages = [page(rows: 3, next: 'c1'), throwing(const TimeoutFailure())];
    await engine.sync();
    expect(await db.syncCursor('{{RESOURCE}}'), 'c1');
    expect(engine.state.value, isA<SyncError>());
  });

  test('sync() is single-flight', () async {
    final f1 = engine.sync(); final f2 = engine.sync();
    expect(identical(f1, f2), isTrue);
    await f1;
  });

  test('offline → paused, no requests', () async {
    net.value = NetworkStatus.offline;
    await engine.sync();
    expect(engine.state.value, const SyncPaused(.offline));
    expect(api.sent, isEmpty);
  });
}
```

## Checklist when adding a synced entity

1. Table with the sync columns; `schemaVersion` bump + migration step; add to `AppDatabase.userTables`.
2. `SyncPolicy.forEntity('<entity>')` row: default policy, `serverOwnedFields`, `mergeableFields`.
3. Repository: stream reads, transactional writes through `enqueueOrCoalesce`, `_sync.schedule()`.
4. `SyncApi.send` / `delta` routes for the entity; server returns `version` + `updatedAt`.
5. Row marker (`SyncBadge`) in the list tile; detail banner for `conflict` / `failed`.
6. Tests: the seven cases above for the new entity's policy.

See also: [standards/offline-first-sync.md](standards/offline-first-sync.md) · [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) · [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) · [standards/networking.md](standards/networking.md) · [development/testing.md](development/testing.md)
