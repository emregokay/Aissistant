import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:planlayici/core/storage/storage_exception.dart';

/// Keychain / Keystore wrapper; the only `FlutterSecureStorage` user.
class SecureStore {
  SecureStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  Future<String?> read(String key) =>
      _guard(() => _storage.read(key: key), 'read');

  Future<void> write(String key, String value) =>
      _guard(() => _storage.write(key: key, value: value), 'write');

  Future<void> delete(String key) =>
      _guard(() => _storage.delete(key: key), 'delete');

  Future<void> deleteAll() => _guard(_storage.deleteAll, 'deleteAll');

  Future<T> _guard<T>(Future<T> Function() run, String what) async {
    try {
      return await run();
    } on PlatformException catch (e) {
      throw StorageException('secure $what failed', e);
    }
  }
}
