import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `project` (contracts.md §Syncable entities).
@DataClassName('ProjectRow')
class Projects extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  TextColumn get people => text().nullable()();
  TextColumn get status => text()();
  TextColumn get startDate => text().nullable()();
  TextColumn get targetDate => text().nullable()();
  TextColumn get nextStep => text().nullable()();
  TextColumn get notes => text().nullable()();
}
