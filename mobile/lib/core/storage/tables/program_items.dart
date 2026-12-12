import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `program_item` (contracts.md §Syncable entities).
@DataClassName('ProgramItemRow')
class ProgramItems extends Table with SyncColumns {
  TextColumn get day => text()();
  IntColumn get position => integer()();
  TextColumn get exerciseId => text()();
  IntColumn get sets => integer()();
  IntColumn get repMin => integer()();
  IntColumn get repMax => integer()();
  RealColumn get startLoadKg => real().nullable()();
  IntColumn get restSec => integer().nullable()();
  TextColumn get note => text().nullable()();
}
