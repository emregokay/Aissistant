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

  @override
  Future<void> logout() async => _state.value = const Unauthenticated();
}
