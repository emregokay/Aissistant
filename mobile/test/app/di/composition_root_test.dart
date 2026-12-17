import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:planlayici/app/di/injection.dart';
import 'package:planlayici/app/env/app_env.dart';
import 'package:planlayici/app/env/flavor.dart';
import 'package:planlayici/core/auth/dev_access.dart';
import 'package:planlayici/core/auth/session_manager.dart';
import 'package:planlayici/core/logging/crash_reporter.dart';
import 'package:planlayici/core/network/api_client.dart';
import 'package:planlayici/core/storage/secure_store.dart';
import 'package:planlayici/core/sync/sync_api.dart';
import 'package:planlayici/core/sync/sync_engine.dart';
import 'package:planlayici/core/sync/sync_triggers.dart';
import 'package:planlayici/core/theme/theme_controller.dart';
import 'package:planlayici/features/tasks/domain/repositories/task_repository.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_list_cubit.dart';

import '../../helpers/test_db.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  tearDown(getIt.reset);

  Future<void> compose(Flavor flavor, {String? key}) => configureDependencies(
    env: AppEnv(flavor: flavor, apiBaseUrl: 'https://api.test', devApiKey: key),
    crash: CrashReporter(),
    secure: SecureStore(),
    db: testDatabase(),
    theme: ThemeController(initial: ThemeMode.system, save: (_) async {}),
  );

  test('the graph resolves every app-lifetime object', () async {
    await compose(Flavor.dev, key: 'k');
    expect(getIt<ApiClient>(), isNotNull);
    expect(getIt<SyncApi>(), isNotNull);
    expect(getIt<SyncEngine>(), same(getIt<SyncEngine>()));
    expect(getIt<SessionManager>(), isNotNull);
    expect(getIt<TaskRepository>(), isNotNull);
    expect(getIt<SyncTriggers>(), isNotNull);
    expect(getIt<GoRouter>(), isNotNull);
    expect(getIt<TaskListCubit>(), isNot(same(getIt<TaskListCubit>())));
    expect(getIt<DevAccess>().apiKey, 'k');
  });

  test('prod never carries the dev key', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await compose(Flavor.prod, key: 'leaked');
    expect(getIt<DevAccess>().apiKey, isNull);
  });
}
