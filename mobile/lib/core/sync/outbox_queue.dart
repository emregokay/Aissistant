import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/outbox_op.dart';
import 'package:planlayici/core/storage/outbox_state.dart';

/// What [OutboxQueue] did with a local write.
enum EnqueueOutcome {
  queued,
  coalesced,

  /// A never-synced row was deleted: both outbox and local row can go.
  droppedLocal,
}

/// Enqueues local writes. Repositories call it INSIDE the transaction that
/// writes the entity row; only `SyncEngine` sends or removes rows otherwise.
@lazySingleton
class OutboxQueue {
  OutboxQueue(this._db);
  final AppDatabase _db;

  int get _now => clock.now().toUtc().millisecondsSinceEpoch;

  Future<OutboxEntry?> _open(String entityId) =>
      (_db.select(_db.outboxEntries)
            ..where((o) => o.entityId.equals(entityId) & o.batchKey.isNull())
            ..orderBy([(o) => OrderingTerm.desc(o.seq)])
            ..limit(1))
          .getSingleOrNull();

  Future<bool> _inFlight(String entityId) async =>
      await (_db.select(
            _db.outboxEntries,
          )..where((o) => o.entityId.equals(entityId) & o.batchKey.isNotNull()))
          .get()
          .then((rows) => rows.isNotEmpty);

  /// Queues changed fields; merges into the entity's unsent row when there is
  /// one (a failed row is re-armed: the user's edit is the fix).
  Future<EnqueueOutcome> enqueueUpsert(
    String entity,
    String entityId,
    Map<String, Object?> patch,
  ) async {
    final open = await _open(entityId);
    if (open != null && open.op == OutboxOp.upsert) {
      final merged = {
        ...(jsonDecode(open.payload) as Map<String, Object?>),
        ...patch,
      };
      await (_db.update(
        _db.outboxEntries,
      )..where((o) => o.seq.equals(open.seq))).write(
        OutboxEntriesCompanion(
          payload: Value(jsonEncode(merged)),
          state: const Value(OutboxState.pending),
          attempts: const Value(0),
          nextAttemptAt: const Value(null),
          lastError: const Value(null),
        ),
      );
      return EnqueueOutcome.coalesced;
    }
    await _insert(entity, entityId, OutboxOp.upsert, patch);
    return EnqueueOutcome.queued;
  }

  /// Queues a soft delete. A row the server never saw is dropped outright.
  Future<EnqueueOutcome> enqueueDelete(
    String entity,
    String entityId, {
    required bool neverSynced,
  }) async {
    final open = await _open(entityId);
    if (neverSynced && !await _inFlight(entityId)) {
      await (_db.delete(
        _db.outboxEntries,
      )..where((o) => o.entityId.equals(entityId))).go();
      return EnqueueOutcome.droppedLocal;
    }
    if (open != null) {
      await (_db.update(
        _db.outboxEntries,
      )..where((o) => o.seq.equals(open.seq))).write(
        const OutboxEntriesCompanion(
          op: Value(OutboxOp.delete),
          payload: Value('{}'),
          state: Value(OutboxState.pending),
          attempts: Value(0),
          nextAttemptAt: Value(null),
          lastError: Value(null),
        ),
      );
      return EnqueueOutcome.coalesced;
    }
    await _insert(entity, entityId, OutboxOp.delete, const {});
    return EnqueueOutcome.queued;
  }

  Future<void> _insert(
    String entity,
    String entityId,
    OutboxOp op,
    Map<String, Object?> payload,
  ) => _db
      .into(_db.outboxEntries)
      .insert(
        OutboxEntriesCompanion.insert(
          entity: entity,
          entityId: entityId,
          op: op,
          payload: jsonEncode(payload),
          createdAt: _now,
        ),
      );

  /// Rows not yet accepted by the server (pending + failed).
  Stream<int> watchCount({OutboxState? state}) {
    final count = _db.outboxEntries.seq.count();
    final query = _db.selectOnly(_db.outboxEntries)..addColumns([count]);
    if (state != null) {
      query.where(_db.outboxEntries.state.equalsValue(state));
    }
    return query.map((r) => r.read(count) ?? 0).watchSingle();
  }

  /// Local edits replaced by the server copy (`STALE_VERSION`).
  Stream<int> watchConflictCount() {
    final count = _db.syncConflicts.id.count();
    return (_db.selectOnly(
      _db.syncConflicts,
    )..addColumns([count])).map((r) => r.read(count) ?? 0).watchSingle();
  }
}
