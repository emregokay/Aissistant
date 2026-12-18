import 'package:flutter/foundation.dart';
import 'package:planlayici/core/auth/auth_state.dart';
import 'package:planlayici/core/errors/result.dart';

/// Session lifecycle: resolve at start, sign in, expire, sign out.
abstract interface class SessionManager {
  ValueListenable<AuthState> get state;

  /// Once, from the startup gate. Never waits for the network.
  Future<void> resolve();

  /// `POST /auth/login`; every sign-in path ends here.
  Future<Result<void>> signIn({
    required String username,
    required String password,
  });

  /// Dev builds only (a dev API key is configured): the sign-in screen is a
  /// mock and its button signs in as the owner through the key.
  bool get devSignInAvailable;

  /// Signs in through the dev key, no credentials; a no-op without one.
  Future<void> signInWithDevKey();

  /// Sign out this device: stop sync, best-effort `DELETE /sessions`, wipe.
  Future<void> logout();
}
