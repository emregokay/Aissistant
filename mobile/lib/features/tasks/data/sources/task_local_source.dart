import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/sync/outbox_queue.dart';
import 'package:planlayici/core/sync/wire_serializer.dart';

/// Drift access for `task`. Every write and its outbox row share ONE
/// transaction.
@lazySingleton
class TaskLocalSource {
  TaskLocalSource(this._db, this._outbox);
  final AppDatabase _db;
  final OutboxQueue _outbox;
  static const entity = 'task';

  Stream<List<TaskRow>> watchAlive() =>
      (_db.select(_db.tasks)..where((t) => t.deletedAt.isNull())).watch();

  Future<TaskRow?> find(String id) =>
      (_db.select(_db.tasks)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Writes [after] and queues the changed fields (all fields on create).
  /// Returns false when nothing changed.
  Future<bool> save({required TaskRow after, TaskRow? before}) =>
      _db.transaction(() async {
        final next = wireData(after);
        final patch = before == null
            ? next
            : {
                for (final e in next.entries)
                  if (!_same(wireData(before)[e.key], e.value)) e.key: e.value,
              };
        if (patch.isEmpty) return false;
        await _db
            .into(_db.tasks)
            .insertOnConflictUpdate(
              after.copyWith(syncStatus: SyncStatus.pending),
            );
        await _outbox.enqueueUpsert(entity, after.id, patch);
        return true;
      });

  /// Soft delete; a task the server never saw disappears outright.
  Future<void> delete(TaskRow row, DateTime now) => _db.transaction(() async {
    final outcome = await _outbox.enqueueDelete(
      entity,
      row.id,
      neverSynced: row.version == 0,
    );
    if (outcome == EnqueueOutcome.droppedLocal) {
      await (_db.delete(_db.tasks)..where((t) => t.id.equals(row.id))).go();
      return;
    }
    await (_db.update(_db.tasks)..where((t) => t.id.equals(row.id))).write(
      TasksCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        syncStatus: const Value(SyncStatus.pending),
      ),
    );
  });

  static bool _same(Object? a, Object? b) => a == b;
}
