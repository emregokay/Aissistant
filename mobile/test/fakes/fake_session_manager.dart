import 'package:flutter/foundation.dart';
import 'package:planlayici/core/auth/auth_state.dart';
import 'package:planlayici/core/auth/session_manager.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/errors/result.dart';

/// Records sign-in attempts; answers with [answer].
class FakeSessionManager implements SessionManager {
  final _state = ValueNotifier<AuthState>(const Unauthenticated());
  final attempts = <(String, String)>[];
  Failure? answer;

  @override
  ValueListenable<AuthState> get state => _state;

  @override
  Future<void> resolve() async {}

  @override
  Future<Result<void>> signIn({
    required String username,
    required String password,
  }) async {
    attempts.add((username, password));
    if (answer != null) return Err(answer!);
    _state.value = const Authenticated(AuthMethod.password);
    return const Ok(null);
  }

  /// Set to act as a dev build; [devSignIns] counts key sign-ins.
  bool devKey = false;
  int devSignIns = 0;

  @override
  bool get devSignInAvailable => devKey;

  @override
  Future<void> signInWithDevKey() async {
    if (!devKey) return;
    devSignIns++;
    _state.value = const Authenticated(AuthMethod.devApiKey);
  }

  @override
  Future<void> logout() async => _state.value = const Unauthenticated();
}
