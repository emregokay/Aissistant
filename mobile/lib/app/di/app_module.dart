import 'package:injectable/injectable.dart';
import 'package:planlayici/app/env/app_env.dart';
import 'package:planlayici/core/auth/dev_access.dart';
import 'package:planlayici/core/auth/session_signals.dart';
import 'package:planlayici/core/auth/token_store.dart';
import 'package:planlayici/core/network/api_client.dart';
import 'package:planlayici/core/platform/build_info.dart';
import 'package:planlayici/core/utils/id_generator.dart';

/// Values derived from `AppEnv`; the only place a flavor difference turns
/// into an injected value.
@module
abstract class AppModule {
  /// Prod never sends `X-Api-Key`: `AppEnv` keeps the key null outside dev.
  @lazySingleton
  DevAccess devAccess(AppEnv env) =>
      DevAccess(env.flavor.isProd ? null : env.devApiKey);

  @lazySingleton
  ApiClient apiClient(
    AppEnv env,
    TokenStore tokens,
    SessionSignals signals,
    IdGenerator ids,
    DevAccess dev,
  ) => ApiClient.build(
    baseUrl: env.apiRoot,
    tokens: tokens,
    signals: signals,
    ids: ids,
    devApiKey: dev.apiKey,
  );

  @lazySingleton
  BuildInfo buildInfo(AppEnv env) => BuildInfo(
    flavor: env.flavor.name,
    apiHost: Uri.parse(env.apiBaseUrl).host,
  );
}
