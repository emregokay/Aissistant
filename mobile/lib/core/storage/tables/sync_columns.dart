import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/converters.dart';
import 'package:planlayici/core/storage/sync_status.dart';

/// System columns of every syncable entity (contracts.md §Syncable
/// entities) plus the local `syncStatus` marker.
mixin SyncColumns on Table {
  /// UUID v7, minted on the device.
  TextColumn get id => text()();

  /// Server version; 0 until the first push is applied.
  IntColumn get version => integer().withDefault(const Constant(0))();

  /// Server time after sync; device time while pending.
  IntColumn get createdAt => integer().map(const InstantConverter())();
  IntColumn get updatedAt => integer().map(const InstantConverter())();
  IntColumn get deletedAt =>
      integer().map(const InstantConverter()).nullable()();
  TextColumn get syncStatus =>
      textEnum<SyncStatus>().withDefault(Constant(SyncStatus.synced.name))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
