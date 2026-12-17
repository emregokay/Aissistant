import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/app/di/injection.config.dart';
import 'package:planlayici/app/env/app_env.dart';
import 'package:planlayici/core/logging/crash_reporter.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/secure_store.dart';
import 'package:planlayici/core/theme/theme_controller.dart';

/// The composition root's container.
final GetIt getIt = GetIt.instance;

/// Builds the graph once from `bootstrap()`; tests pass fakes for the
/// instances created outside the container.
@InjectableInit()
Future<void> configureDependencies({
  required AppEnv env,
  required CrashReporter crash,
  required SecureStore secure,
  required AppDatabase db,
  required ThemeController theme,
  String environment = Environment.prod,
}) async {
  getIt
    ..registerSingleton<AppEnv>(env)
    ..registerSingleton<CrashReporter>(crash)
    ..registerSingleton<SecureStore>(secure)
    ..registerSingleton<AppDatabase>(db, dispose: (d) => d.close())
    ..registerSingleton<ThemeController>(theme, dispose: (t) => t.dispose());
  getIt.init(environment: environment);
}
