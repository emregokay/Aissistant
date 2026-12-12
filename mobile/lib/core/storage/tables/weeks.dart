import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `week` (contracts.md §Syncable entities).
@DataClassName('WeekRow')
class Weeks extends Table with SyncColumns {
  TextColumn get startDate => text()();
  TextColumn get focus => text().nullable()();
  TextColumn get reviewGood => text().nullable()();
  TextColumn get reviewHard => text().nullable()();
  TextColumn get reviewChange => text().nullable()();
}
