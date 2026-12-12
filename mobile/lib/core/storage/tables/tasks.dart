import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/converters.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `task` (contracts.md §Syncable entities).
@DataClassName('TaskRow')
class Tasks extends Table with SyncColumns {
  TextColumn get title => text()();
  TextColumn get area => text()();
  TextColumn get projectId => text().nullable()();
  TextColumn get priority => text()();
  TextColumn get dueDate => text().nullable()();
  TextColumn get status => text()();
  IntColumn get completedAt =>
      integer().map(const InstantConverter()).nullable()();
  TextColumn get note => text().nullable()();
}
