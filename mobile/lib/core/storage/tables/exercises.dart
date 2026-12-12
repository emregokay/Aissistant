import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `exercise` (contracts.md §Syncable entities).
@DataClassName('ExerciseRow')
class Exercises extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get note => text().nullable()();
}
