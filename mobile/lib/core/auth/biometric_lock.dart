// STAND-IN(biometric): biometric unlock is not implemented yet.
//
// The real lock (standards/session-and-auth.md §Biometric unlock) stores the
// refresh token behind Keychain user-presence / Android biometric keys via
// local_auth + flutter_secure_storage, so a successful prompt UNWRAPS the
// secret. A Dart boolean gate is forbidden, so this stand-in gates nothing:
// it only tells the UI that the feature is unavailable. Tracked in
// ai-context/MAINTENANCE_NOTES.md (MS1).

/// Placeholder for the app lock; always unavailable.
final class BiometricLock {
  const BiometricLock();

  bool get available => false;
}
