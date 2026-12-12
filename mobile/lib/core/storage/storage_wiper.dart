import 'package:injectable/injectable.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/secure_store.dart';
import 'package:planlayici/core/storage/storage_keys.dart';

/// The ONLY place that deletes user data (sign-out, account switch).
@lazySingleton
class StorageWiper {
  StorageWiper(this._db, this._secure);
  final AppDatabase _db;
  final SecureStore _secure;

  Future<void> wipeUserData() async {
    for (final key in StorageKeys.userScoped) {
      await _secure.delete(key);
    }
    await _db.transaction(() async {
      for (final table in _db.userTables) {
        await _db.delete(table).go();
      }
    });
  }
}
