/// How this device is signed in.
enum AuthMethod { password, devApiKey }

/// Session state; the router's guard listens to it.
sealed class AuthState {
  const AuthState();
}

/// Before `SessionManager.resolve()` ran.
final class AuthUnknown extends AuthState {
  const AuthUnknown();
}

final class Unauthenticated extends AuthState {
  const Unauthenticated({this.expired = false});

  /// The server ended the session (not a user sign-out).
  final bool expired;
}

final class Authenticated extends AuthState {
  const Authenticated(this.method);
  final AuthMethod method;
}
