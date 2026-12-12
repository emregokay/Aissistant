import 'package:drift/drift.dart';

/// Key/value rows owned by the sync engine (pull cursor, last sync time).
@DataClassName('SyncMetaEntry')
class SyncMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
