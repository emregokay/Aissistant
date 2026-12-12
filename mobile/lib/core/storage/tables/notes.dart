import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/converters.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `note` (contracts.md §Syncable entities).
@DataClassName('NoteRow')
class Notes extends Table with SyncColumns {
  TextColumn get date => text()();
  TextColumn get area => text()();
  TextColumn get projectId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get body => text().nullable()();
  TextColumn get action => text().nullable()();
  TextColumn get tags => text()
      .map(const StringListConverter())
      .withDefault(const Constant('[]'))();
}
