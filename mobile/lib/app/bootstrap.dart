import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/app/app.dart';
import 'package:planlayici/app/di/injection.dart';
import 'package:planlayici/app/env/app_env.dart';
import 'package:planlayici/core/logging/crash_reporter.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/prefs_store.dart';
import 'package:planlayici/core/storage/secure_store.dart';
import 'package:planlayici/core/storage/storage_keys.dart';
import 'package:planlayici/core/sync/sync_triggers.dart';
import 'package:planlayici/core/theme/theme_controller.dart';
import 'package:planlayici/core/utils/formatters.dart';

/// Startup order: binding → env → crash reporter → formatting → stores → DI
/// → sync triggers → `runApp`. The database opens lazily on first query.
Future<void> bootstrap() async {
  CrashReporter? crash;
  await runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();
    final env = AppEnv.fromEnvironment();
    final reporter = crash = CrashReporter(
      dsn: env.sentryDsn,
      environment: env.flavor.name,
    );
    await reporter.init();
    FlutterError.onError = reporter.onFlutterError;
    PlatformDispatcher.instance.onError = reporter.onPlatformError;
    await initializeDateFormatting(AppFormat.locale);

    final secure = SecureStore();
    final prefs = await PrefsStore.open();
    if (!prefs.getBool(StorageKeys.installed)) {
      await secure.deleteAll(); // the Keychain survives an uninstall
      await prefs.setBool(StorageKeys.installed, value: true);
    }
    await configureDependencies(
      env: env,
      crash: reporter,
      secure: secure,
      db: AppDatabase(),
      theme: ThemeController.fromPrefs(prefs),
    );
    getIt<SyncTriggers>().start();
    runApp(const App());
  }, (error, stack) => crash?.record(error, stack));
}
