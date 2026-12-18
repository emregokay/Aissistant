import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/auth/auth_state.dart';
import 'package:planlayici/core/auth/dev_access.dart';
import 'package:planlayici/core/auth/session_bundle.dart';
import 'package:planlayici/core/auth/session_manager.dart';
import 'package:planlayici/core/auth/session_signals.dart';
import 'package:planlayici/core/auth/token_store.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/logging/app_logger.dart';
import 'package:planlayici/core/network/api_client.dart';
import 'package:planlayici/core/storage/storage_wiper.dart';
import 'package:planlayici/core/sync/sync_engine.dart';

@LazySingleton(as: SessionManager)
class SessionManagerImpl implements SessionManager {
  SessionManagerImpl(
    this._api,
    this._tokens,
    this._signals,
    this._wiper,
    this._sync,
    this._dev,
  ) {
    _signals.rejected.listen((_) => unawaited(_expire()));
  }

  final ApiClient _api;
  final TokenStore _tokens;
  final SessionSignals _signals;
  final StorageWiper _wiper;
  final SyncEngine _sync;
  final DevAccess _dev;
  static const _log = AppLogger('Session');

  final _state = ValueNotifier<AuthState>(const AuthUnknown());
  @override
  ValueListenable<AuthState> get state => _state;

  @override
  Future<void> resolve() async {
    if (_state.value is! AuthUnknown) return;
    try {
      if (await _tokens.refreshToken() != null) {
        // Offline-tolerant: the interceptor refreshes on first use.
        return _set(const Authenticated(AuthMethod.password));
      }
    } on Object catch (e, s) {
      _log.error('token read failed', e, s);
    }
    _set(
      _dev.apiKey != null
          ? const Authenticated(AuthMethod.devApiKey)
          : const Unauthenticated(),
    );
  }

  @override
  Future<Result<void>> signIn({
    required String username,
    required String password,
  }) async {
    final result = await _api.post<SessionBundle>(
      '/auth/login',
      body: {'username': username, 'password': password},
      skipAuth: true,
      decode: (json) => SessionBundle.fromJson(json! as Map<String, Object?>),
    );
    switch (result) {
      case Err(:final failure):
        return Err(failure);
      case Ok(value: final bundle):
        final previous = await _tokens.userId();
        if (previous != null && previous != bundle.user.id) {
          await _sync.stop();
          await _wiper.wipeUserData(); // another account: no inherited data
          _tokens.forget();
        }
        await _tokens.save(bundle);
        _set(const Authenticated(AuthMethod.password));
        return const Ok(null);
    }
  }

  @override
  bool get devSignInAvailable => _dev.apiKey != null;

  @override
  Future<void> signInWithDevKey() async {
    if (!devSignInAvailable || _state.value is Authenticated) return;
    _set(const Authenticated(AuthMethod.devApiKey));
  }

  @override
  Future<void> logout() async {
    await _sync.stop();
    _api.cancelAll();
    if (await _tokens.accessToken() != null) {
      await _api.delete('/sessions', timeout: const Duration(seconds: 5));
    }
    await _wiper.wipeUserData();
    _tokens.forget();
    _set(const Unauthenticated());
  }

  /// The server ended the session: tokens go, local data stays for the same
  /// user's next sign-in.
  Future<void> _expire() async {
    if (_state.value is! Authenticated) return;
    await _tokens.clearTokens();
    _set(const Unauthenticated(expired: true));
  }

  /// Enables the engine BEFORE publishing: listeners (SyncTriggers) call
  /// `sync()` synchronously and a disabled engine would just pause.
  void _set(AuthState next) {
    _sync.setEnabled(enabled: next is Authenticated);
    _state.value = next;
  }
}
