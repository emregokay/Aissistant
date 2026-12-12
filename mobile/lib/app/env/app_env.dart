import 'package:flutter/services.dart' show appFlavor;
import 'package:planlayici/app/env/flavor.dart';

/// Compile-time configuration from `--dart-define-from-file`. The ONLY file
/// that calls `fromEnvironment`.
final class AppEnv {
  const AppEnv({
    required this.flavor,
    required this.apiBaseUrl,
    this.sentryDsn,
    this.devApiKey,
  });

  /// Reads the defines; throws on a missing flavor or a dev key in prod.
  factory AppEnv.fromEnvironment() {
    const flavorName = String.fromEnvironment('FLAVOR');
    const baseUrl = String.fromEnvironment('API_BASE_URL');
    const dsn = String.fromEnvironment('SENTRY_DSN');
    // Only `config/dev.local.json` (gitignored) carries this key.
    const devKey = String.fromEnvironment('DEV_API_KEY');
    final flavor = Flavor.values.byName(flavorName);
    if (flavor.isProd && devKey.isNotEmpty) {
      throw StateError('DEV_API_KEY must never reach a prod build');
    }
    if (baseUrl.isEmpty || baseUrl.endsWith('/')) {
      throw StateError('API_BASE_URL missing or ends with "/"');
    }
    if (flavor.isProd && !baseUrl.startsWith('https://')) {
      throw StateError('prod API_BASE_URL must be https');
    }
    assert(
      appFlavor == null || appFlavor == flavor.name,
      '--flavor $appFlavor but FLAVOR=${flavor.name}',
    );
    return AppEnv(
      flavor: flavor,
      apiBaseUrl: baseUrl,
      sentryDsn: dsn.isEmpty ? null : dsn,
      devApiKey: flavor == Flavor.dev && devKey.isNotEmpty ? devKey : null,
    );
  }

  final Flavor flavor;

  /// Server origin without path, e.g. `http://127.0.0.1:3000`; the client
  /// appends `/api/v1` (contracts.md §Transport).
  final String apiBaseUrl;
  final String? sentryDsn;

  /// Dev flavor only: sent as `X-Api-Key` when no token pair exists.
  final String? devApiKey;

  String get apiRoot => '$apiBaseUrl/api/v1';
}
