import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/storage/app_database.dart';

/// Read-only counts over the local store.
@lazySingleton
class PanelLocalSource {
  PanelLocalSource(this._db);
  final AppDatabase _db;

  /// Alive, not-done tasks: (dueDate wire string or null).
  Stream<List<String?>> watchOpenTaskDueDates() =>
      (_db.selectOnly(_db.tasks)
            ..addColumns([_db.tasks.dueDate])
            ..where(
              _db.tasks.deletedAt.isNull() &
                  _db.tasks.status.equals('done').not(),
            ))
          .map((r) => r.read(_db.tasks.dueDate))
          .watch();

  Stream<int> watchBlockCount(String date) {
    final count = _db.timeBlocks.id.count();
    return (_db.selectOnly(_db.timeBlocks)
          ..addColumns([count])
          ..where(
            _db.timeBlocks.deletedAt.isNull() &
                _db.timeBlocks.date.equals(date),
          ))
        .map((r) => r.read(count) ?? 0)
        .watchSingle();
  }
}
