import 'package:injectable/injectable.dart';
import 'package:planlayici/core/auth/session_bundle.dart';
import 'package:planlayici/core/storage/secure_store.dart';
import 'package:planlayici/core/storage/storage_keys.dart';

/// The only reader/writer of the token keys; caches them in memory.
@lazySingleton
class TokenStore {
  TokenStore(this._secure);
  final SecureStore _secure;

  bool _loaded = false;
  String? _access;
  String? _refresh;
  DateTime? _expiresAt;
  String? _userId;

  Future<void> _load() async {
    if (_loaded) return;
    _refresh = await _secure.read(StorageKeys.refreshToken);
    _access = await _secure.read(StorageKeys.accessToken);
    _expiresAt = DateTime.tryParse(
      await _secure.read(StorageKeys.accessExpiresAt) ?? '',
    );
    _userId = await _secure.read(StorageKeys.userId);
    _loaded = true;
  }

  Future<String?> accessToken() async {
    await _load();
    return _access;
  }

  Future<String?> refreshToken() async {
    await _load();
    return _refresh;
  }

  Future<DateTime?> accessExpiresAt() async {
    await _load();
    return _expiresAt;
  }

  /// The last signed-in user; survives an expired session, cleared on wipe.
  Future<String?> userId() async {
    await _load();
    return _userId;
  }

  /// Write order: refresh → access → expiry, so a crash leaves a usable
  /// refresh token.
  Future<void> save(SessionBundle bundle) async {
    await _secure.write(StorageKeys.refreshToken, bundle.refreshToken);
    await _secure.write(StorageKeys.accessToken, bundle.accessToken);
    await _secure.write(
      StorageKeys.accessExpiresAt,
      bundle.accessTokenExpiresAt.toUtc().toIso8601String(),
    );
    await _secure.write(StorageKeys.userId, bundle.user.id);
    _refresh = bundle.refreshToken;
    _access = bundle.accessToken;
    _expiresAt = bundle.accessTokenExpiresAt.toUtc();
    _userId = bundle.user.id;
    _loaded = true;
  }

  /// Drops the token pair; the user id stays for the same-user check.
  Future<void> clearTokens() async {
    await _secure.delete(StorageKeys.refreshToken);
    await _secure.delete(StorageKeys.accessToken);
    await _secure.delete(StorageKeys.accessExpiresAt);
    _refresh = null;
    _access = null;
    _expiresAt = null;
  }

  /// Forget everything cached (after `StorageWiper` ran).
  void forget() {
    _loaded = false;
    _access = _refresh = _userId = null;
    _expiresAt = null;
  }
}
