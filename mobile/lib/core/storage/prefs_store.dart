import 'package:planlayici/core/storage/storage_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Typed preferences over `SharedPreferencesWithCache`.
class PrefsStore {
  PrefsStore(this._prefs);
  final SharedPreferencesWithCache _prefs;

  static Future<PrefsStore> open() async => PrefsStore(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: StorageKeys.prefs,
      ),
    ),
  );

  bool getBool(String key) => _prefs.getBool(key) ?? false;
  Future<void> setBool(String key, {required bool value}) =>
      _prefs.setBool(key, value);

  String? getString(String key) => _prefs.getString(key);
  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);
}
