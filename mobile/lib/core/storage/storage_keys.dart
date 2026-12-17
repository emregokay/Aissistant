/// Every storage key, grouped by tier and lifetime. Format `domain.name`.
abstract final class StorageKeys {
  // SecureStore
  static const accessToken = 'auth.access_token';
  static const refreshToken = 'auth.refresh_token';
  static const accessExpiresAt = 'auth.access_expires_at';
  static const userId = 'auth.user_id';

  // PrefsStore — every key below is in `prefs` (the allowList)
  static const installed = 'app.installed';

  /// Light, dark or system; a device choice, kept across sign-outs.
  static const themeMode = 'app.theme_mode';
  static const Set<String> prefs = {installed, themeMode};

  /// Deleted by `StorageWiper.wipeUserData()`.
  static const Set<String> userScoped = {
    accessToken,
    refreshToken,
    accessExpiresAt,
    userId,
  };
}
