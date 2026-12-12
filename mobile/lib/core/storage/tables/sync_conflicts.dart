import 'package:drift/drift.dart';

/// A local edit the server refused with `STALE_VERSION`: the server copy
/// replaced the row, the local edit is kept here as a note.
@DataClassName('SyncConflict')
class SyncConflicts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entity => text()();
  TextColumn get entityId => text()();

  /// The dropped local change (outbox payload, or `{"op":"delete"}`).
  TextColumn get localJson => text()();
  IntColumn get serverVersion => integer()();

  /// UTC epoch ms.
  IntColumn get createdAt => integer()();
}
