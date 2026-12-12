import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `daily_check_in` (contracts.md §Syncable entities).
@DataClassName('DailyCheckInRow')
class DailyCheckIns extends Table with SyncColumns {
  TextColumn get date => text()();
  RealColumn get sleepHours => real().nullable()();
  RealColumn get waterLiters => real().nullable()();
  IntColumn get energy => integer().nullable()();
  TextColumn get mood => text().nullable()();
  TextColumn get nutritionRating => text().nullable()();
  TextColumn get note => text().nullable()();
}
