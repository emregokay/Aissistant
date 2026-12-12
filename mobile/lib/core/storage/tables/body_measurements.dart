import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `body_measurement` (contracts.md §Syncable entities).
@DataClassName('BodyMeasurementRow')
class BodyMeasurements extends Table with SyncColumns {
  TextColumn get date => text()();
  RealColumn get weightKg => real().nullable()();
  RealColumn get waistCm => real().nullable()();
  RealColumn get fatPct => real().nullable()();
  TextColumn get note => text().nullable()();
}
