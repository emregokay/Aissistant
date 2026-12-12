import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `time_block` (contracts.md §Syncable entities).
@DataClassName('TimeBlockRow')
class TimeBlocks extends Table with SyncColumns {
  TextColumn get date => text()();
  TextColumn get start => text()();
  TextColumn get end => text().named('end_time')();
  TextColumn get category => text()();
  TextColumn get title => text()();
  TextColumn get doneTitle => text().nullable()();
  TextColumn get projectId => text().nullable()();
  TextColumn get status => text()();
}
