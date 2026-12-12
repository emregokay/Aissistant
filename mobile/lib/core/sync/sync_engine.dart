import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/logging/app_logger.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/outbox_op.dart';
import 'package:planlayici/core/storage/outbox_state.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/sync/sync_api.dart';
import 'package:planlayici/core/sync/sync_registry.dart';
import 'package:planlayici/core/sync/sync_state.dart';
import 'package:planlayici/core/sync/wire_serializer.dart';
import 'package:planlayici/core/utils/id_generator.dart';

/// The only code that sends outbox rows or moves the pull cursor.
///
/// Every run is push → pull (contracts.md §Sync): batches of ≤ 100 with one
/// `Idempotency-Key` per batch (frozen with the batch and reused on every
/// retry), then pull pages until `hasMore` is false. Server wins on
/// `STALE_VERSION`; `VALIDATION_ERROR` rows stay `failed` until edited.
@lazySingleton
class SyncEngine {
  SyncEngine(this._db, this._api, this._ids);

  final AppDatabase _db;
  final SyncApi _api;
  final IdGenerator _ids;
  static const _log = AppLogger('SyncEngine');

  static const batchSize = 100;
  static const pullLimit = 200;
  static const debounce = Duration(seconds: 2);
  static const _cursorKey = 'pull_cursor';
  static const _lastSyncedKey = 'last_synced_at';

  final _state = ValueNotifier<SyncState>(const SyncPaused());
  ValueListenable<SyncState> get state => _state;

  bool _enabled = false;
  Future<void>? _running;
  bool _again = false;
  bool _force = false;
  Timer? _debounce;

  int get _now => clock.now().toUtc().millisecondsSinceEpoch;

  /// Signed in → enabled; signed out → disabled (nothing is sent).
  void setEnabled({required bool enabled}) {
    _enabled = enabled;
    if (!enabled) {
      _debounce?.cancel();
      _state.value = const SyncPaused();
    }
  }

  /// Debounced trigger after a local write.
  void schedule() {
    _debounce?.cancel();
    _debounce = Timer(debounce, () => unawaited(sync()));
  }

  /// Single-flight: a call during a run returns the running future and asks
  /// for one more run afterwards. [force] ignores the retry backoff
  /// (pull-to-refresh).
  Future<void> sync({bool force = false}) {
    _force = _force || force;
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  /// Disables the engine and waits for a running sync (sign-out).
  Future<void> stop() async {
    setEnabled(enabled: false);
    await _running;
  }

  Future<void> _loop() async {
    do {
      _again = false;
      final force = _force;
      _force = false;
      await _run(force: force);
    } while (_again && _enabled);
  }

  Future<void> _run({required bool force}) async {
    if (!_enabled) {
      _state.value = const SyncPaused();
      return;
    }
    _state.value = const SyncRunning();
    try {
      final pushFailure = await _push(force: force);
      if (pushFailure != null) return await _fail(pushFailure);
      final pullFailure = await _pull();
      if (pullFailure != null) return await _fail(pullFailure);
      final now = clock.now().toUtc();
      await _setMeta(_lastSyncedKey, now.toIso8601String());
      if (!_enabled) return;
      _state.value = SyncIdle(
        lastSyncedAt: now,
        pending: await _count(OutboxState.pending),
        failed: await _count(OutboxState.failed),
      );
    } on Object catch (e, s) {
      _log.error('sync crashed', e, s);
      await _fail(UnknownFailure(cause: e, stackTrace: s));
    }
  }

  Future<void> _fail(Failure failure) async {
    if (!_enabled) return;
    if (failure is UnauthorizedFailure || failure is ForbiddenFailure) {
      _state.value = const SyncPaused();
      return;
    }
    _state.value = SyncError(
      failure,
      pending: await _count(OutboxState.pending),
    );
  }

  // ---------------------------------------------------------------- push --

  /// Drains the outbox; returns the failure that stopped it, or null.
  Future<Failure?> _push({required bool force}) async {
    for (var guard = 0; guard < 1000; guard++) {
      final batch = await _nextBatch(force: force);
      if (batch == null) return null;
      final result = await _api.push(
        batch.mutations,
        idempotencyKey: batch.key,
      );
      switch (result) {
        case Ok(:final value):
          await _applyResults(batch, value);
        case Err(:final failure):
          final stop = await _onBatchFailure(batch, failure);
          if (stop) return failure;
      }
      if (!_enabled) return null;
    }
    return null;
  }

  /// The unfinished batch if there is one (same key, same body), otherwise a
  /// new batch of due rows, frozen before it is sent.
  Future<_Batch?> _nextBatch({required bool force}) => _db.transaction(
    () async {
      final now = _now;
      final inFlight =
          await (_db.select(_db.outboxEntries)
                ..where((o) => o.batchKey.isNotNull())
                ..orderBy([(o) => OrderingTerm.asc(o.seq)]))
              .get();
      if (inFlight.isNotEmpty) {
        final due = inFlight.first.nextAttemptAt;
        if (!force && due != null && due > now) return null;
        final key = inFlight.first.batchKey!;
        final rows = inFlight.where((r) => r.batchKey == key).toList();
        return _Batch(key, rows, [
          for (final r in rows) jsonDecode(r.sentJson!) as Map<String, Object?>,
        ]);
      }
      final candidates =
          await (_db.select(_db.outboxEntries)
                ..where(
                  (o) =>
                      o.state.equalsValue(OutboxState.pending) &
                      (force
                          ? const Constant(true)
                          : o.nextAttemptAt.isNull() |
                                o.nextAttemptAt.isSmallerOrEqualValue(now)),
                )
                ..orderBy([(o) => OrderingTerm.asc(o.seq)])
                ..limit(batchSize))
              .get();
      if (candidates.isEmpty) return null;
      final key = _ids.v4();
      final rows = <OutboxEntry>[];
      final mutations = <Map<String, Object?>>[];
      final seen = <String>{};
      for (final row in candidates) {
        if (!seen.add(row.entityId)) continue;
        final mutation = await _mutationFor(row);
        rows.add(row);
        mutations.add(mutation);
        await (_db.update(
          _db.outboxEntries,
        )..where((o) => o.seq.equals(row.seq))).write(
          OutboxEntriesCompanion(
            batchKey: Value(key),
            sentJson: Value(jsonEncode(mutation)),
          ),
        );
      }
      return _Batch(key, rows, mutations);
    },
  );

  Future<Map<String, Object?>> _mutationFor(OutboxEntry row) async {
    final version = await _versionOf(row.entity, row.entityId);
    return {
      'entity': row.entity,
      'op': row.op.name,
      'id': row.entityId,
      if (version > 0) 'baseVersion': version,
      if (row.op == OutboxOp.upsert)
        'data': jsonDecode(row.payload) as Map<String, Object?>,
    };
  }

  Future<void> _applyResults(
    _Batch batch,
    List<PushItemResult> results,
  ) => _db.transaction(() async {
    final byId = {for (final r in results) r.id: r};
    for (final row in batch.rows) {
      final result = byId[row.entityId];
      if (result == null) {
        await _markRowFailed(row, '{"formErrors":["no result"]}');
        continue;
      }
      if (result.applied) {
        await _deleteRow(row.seq);
        await _storeServerCopy(row.entity, row.entityId, result.record);
        continue;
      }
      switch (result.code) {
        case 'STALE_VERSION':
          await _serverWins(row, result);
        case 'NOT_FOUND':
          await _deleteRow(row.seq);
          await _setStatusIfSettled(row.entity, row.entityId);
        default: // VALIDATION_ERROR and anything unknown: visible, not retried
          await _markRowFailed(row, jsonEncode(result.errors ?? const {}));
      }
    }
  });

  /// Server wins: replace the local row with the server copy, drop every
  /// queued change of that entity and keep it as a conflict note.
  Future<void> _serverWins(OutboxEntry row, PushItemResult result) async {
    final dropped =
        await (_db.select(_db.outboxEntries)
              ..where((o) => o.entityId.equals(row.entityId))
              ..orderBy([(o) => OrderingTerm.asc(o.seq)]))
            .get();
    await _db
        .into(_db.syncConflicts)
        .insert(
          SyncConflictsCompanion.insert(
            entity: row.entity,
            entityId: row.entityId,
            localJson: jsonEncode([
              for (final d in dropped)
                {'op': d.op.name, 'data': jsonDecode(d.payload)},
            ]),
            serverVersion: result.version ?? 0,
            createdAt: _now,
          ),
        );
    await (_db.delete(
      _db.outboxEntries,
    )..where((o) => o.entityId.equals(row.entityId))).go();
    await _storeServerCopy(row.entity, row.entityId, result.record);
    _log.warning('sync.stale entity=${row.entity} server wins');
  }

  Future<void> _markRowFailed(OutboxEntry row, String error) async {
    await (_db.update(
      _db.outboxEntries,
    )..where((o) => o.seq.equals(row.seq))).write(
      OutboxEntriesCompanion(
        state: const Value(OutboxState.failed),
        batchKey: const Value(null),
        sentJson: const Value(null),
        lastError: Value(error),
      ),
    );
    await _setStatus(row.entity, row.entityId, SyncStatus.failed);
  }

  /// Returns true when the push must stop for this run.
  Future<bool> _onBatchFailure(_Batch batch, Failure failure) async {
    final seqs = [for (final r in batch.rows) r.seq];
    Future<void> release() =>
        (_db.update(_db.outboxEntries)..where((o) => o.seq.isIn(seqs))).write(
          const OutboxEntriesCompanion(
            batchKey: Value(null),
            sentJson: Value(null),
          ),
        );
    switch (failure) {
      case UnauthorizedFailure() || ForbiddenFailure():
        return true; // keep the batch; the session layer acts
      case ServerFailure(code: 'IDEMPOTENCY_KEY_PAYLOAD_MISMATCH'):
        await release(); // re-frozen under a new key on the next run
        return true;
      case ValidationFailure(:final fields):
        // The whole envelope was refused: a client bug, never retried.
        await _db.transaction(() async {
          for (final row in batch.rows) {
            await _markRowFailed(row, jsonEncode({'fieldErrors': fields}));
          }
        });
        return false;
      default:
        final attempts = batch.rows.first.attempts + 1;
        final delay = failure is ServerFailure && failure.retryAfter != null
            ? failure.retryAfter!
            : Duration(seconds: math.min(math.pow(2, attempts).toInt(), 300));
        await (_db.update(
          _db.outboxEntries,
        )..where((o) => o.seq.isIn(seqs))).write(
          OutboxEntriesCompanion(
            attempts: Value(attempts),
            nextAttemptAt: Value(_now + delay.inMilliseconds),
            lastError: Value(failure.messageKey),
          ),
        );
        return true;
    }
  }

  // ---------------------------------------------------------------- pull --

  Future<Failure?> _pull() async {
    var cursor = await _meta(_cursorKey);
    for (var guard = 0; guard < 100000; guard++) {
      final result = await _api.pull(cursor: cursor);
      switch (result) {
        case Err(:final failure):
          return failure;
        case Ok(value: final page):
          await _db.transaction(() async {
            final queued = await _queuedIds();
            for (final change in page.changes) {
              final id = change.record['id'];
              if (id is! String || queued.contains(id)) continue;
              await _upsertServerRow(change.entity, change.record);
            }
            if (page.cursor != null) await _setMeta(_cursorKey, page.cursor!);
          });
          cursor = page.cursor ?? cursor;
          if (!page.hasMore || !_enabled) return null;
      }
    }
    return null;
  }

  Future<Set<String>> _queuedIds() async {
    final query = _db.selectOnly(_db.outboxEntries, distinct: true)
      ..addColumns([_db.outboxEntries.entityId]);
    return {
      for (final r in await query.get()) r.read(_db.outboxEntries.entityId)!,
    };
  }

  // -------------------------------------------------------------- helpers --

  /// Stores an applied record. When newer local edits are still queued, only
  /// the version and server times move; the local fields stay.
  Future<void> _storeServerCopy(
    String entity,
    String id,
    Map<String, Object?>? record,
  ) async {
    if (record == null) return await _setStatusIfSettled(entity, id);
    final queued =
        await (_db.select(_db.outboxEntries)
              ..where((o) => o.entityId.equals(id))
              ..limit(1))
            .get();
    if (queued.isEmpty) return await _upsertServerRow(entity, record);
    final table = _db.syncTables[entity];
    if (table == null) return;
    final version = (record['version'] as num?)?.toInt() ?? 0;
    await _db.customUpdate(
      'UPDATE ${table.actualTableName} SET version = ? WHERE id = ?',
      variables: [Variable.withInt(version), Variable.withString(id)],
      updates: {table},
    );
  }

  Future<void> _upsertServerRow(
    String entity,
    Map<String, Object?> record,
  ) async {
    final table = _db.syncTables[entity];
    final decode = syncDecoders[entity];
    if (table == null || decode == null) {
      _log.warning('sync.unknown_entity $entity');
      return;
    }
    try {
      final row = decode({
        ...record,
        'syncStatus': SyncStatus.synced.name,
      }, serializer: const WireSerializer());
      await _db
          .into(table)
          .insertOnConflictUpdate(row as Insertable<DataClass>);
    } on Object catch (e, s) {
      _log.error('sync.bad_record entity=$entity', e, s);
    }
  }

  Future<int> _versionOf(String entity, String id) async {
    final table = _db.syncTables[entity];
    if (table == null) return 0;
    final row = await _db
        .customSelect(
          'SELECT version FROM ${table.actualTableName} WHERE id = ?',
          variables: [Variable.withString(id)],
          readsFrom: {table},
        )
        .getSingleOrNull();
    return row?.read<int>('version') ?? 0;
  }

  Future<void> _setStatus(String entity, String id, SyncStatus status) async {
    final table = _db.syncTables[entity];
    if (table == null) return;
    await _db.customUpdate(
      'UPDATE ${table.actualTableName} SET sync_status = ? WHERE id = ?',
      variables: [Variable.withString(status.name), Variable.withString(id)],
      updates: {table},
    );
  }

  Future<void> _setStatusIfSettled(String entity, String id) async {
    final rest =
        await (_db.select(_db.outboxEntries)
              ..where((o) => o.entityId.equals(id))
              ..limit(1))
            .get();
    if (rest.isEmpty) await _setStatus(entity, id, SyncStatus.synced);
  }

  Future<void> _deleteRow(int seq) =>
      (_db.delete(_db.outboxEntries)..where((o) => o.seq.equals(seq))).go();

  Future<int> _count(OutboxState state) {
    final count = _db.outboxEntries.seq.count();
    final query = _db.selectOnly(_db.outboxEntries)
      ..addColumns([count])
      ..where(_db.outboxEntries.state.equalsValue(state));
    return query.map((r) => r.read(count) ?? 0).getSingle();
  }

  Future<String?> _meta(String key) async => (await (_db.select(
    _db.syncMeta,
  )..where((m) => m.key.equals(key))).getSingleOrNull())?.value;

  Future<void> _setMeta(String key, String value) => _db
      .into(_db.syncMeta)
      .insertOnConflictUpdate(SyncMetaCompanion.insert(key: key, value: value));

  /// Last successful sync, for the status UI.
  Future<DateTime?> lastSyncedAt() async {
    final raw = await _meta(_lastSyncedKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }
}

final class _Batch {
  const _Batch(this.key, this.rows, this.mutations);
  final String key;
  final List<OutboxEntry> rows;
  final List<Map<String, Object?>> mutations;
}
