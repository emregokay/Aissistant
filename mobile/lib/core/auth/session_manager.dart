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

  /// Sign out this device: stop sync, best-effort `DELETE /sessions`, wipe.
  Future<void> logout();
}
