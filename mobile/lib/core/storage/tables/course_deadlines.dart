import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `course_deadline` (contracts.md §Syncable entities).
@DataClassName('CourseDeadlineRow')
class CourseDeadlines extends Table with SyncColumns {
  TextColumn get kind => text()();
  TextColumn get title => text()();
  TextColumn get date => text()();
  RealColumn get weightPct => real().nullable()();
  TextColumn get status => text()();
  RealColumn get score => real().nullable()();
  TextColumn get note => text().nullable()();
}
