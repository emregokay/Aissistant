import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `weekly_goal` (contracts.md §Syncable entities).
@DataClassName('WeeklyGoalRow')
class WeeklyGoals extends Table with SyncColumns {
  TextColumn get weekId => text()();
  IntColumn get position => integer()();
  @JsonKey('text')
  TextColumn get goalText => text().named('text')();
  TextColumn get mark => text().nullable()();
}
