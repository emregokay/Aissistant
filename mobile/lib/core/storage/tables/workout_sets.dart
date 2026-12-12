import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `workout_set` (contracts.md §Syncable entities).
@DataClassName('WorkoutSetRow')
class WorkoutSets extends Table with SyncColumns {
  TextColumn get date => text()();
  TextColumn get day => text()();
  TextColumn get exerciseId => text()();
  IntColumn get sets => integer()();
  IntColumn get reps => integer()();
  RealColumn get loadKg => real().nullable()();
  IntColumn get durationMin => integer().nullable()();
  IntColumn get rpe => integer().nullable()();
  TextColumn get note => text().nullable()();
}
