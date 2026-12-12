import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `course_topic` (contracts.md §Syncable entities).
@DataClassName('CourseTopicRow')
class CourseTopics extends Table with SyncColumns {
  IntColumn get position => integer()();
  TextColumn get topic => text()();
  TextColumn get source => text().nullable()();
  TextColumn get plannedDate => text().nullable()();
  TextColumn get status => text()();
  IntColumn get understanding => integer().nullable()();
  RealColumn get studyHours => real().nullable()();
  TextColumn get note => text().nullable()();
}
