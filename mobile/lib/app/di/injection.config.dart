// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// InjectableConfigGenerator
// **************************************************************************

// ignore_for_file: type=lint
// coverage:ignore-file

// ignore_for_file: no_leading_underscores_for_library_prefixes

import 'package:get_it/get_it.dart' as _i174;
import 'package:go_router/go_router.dart' as _i583;
import 'package:injectable/injectable.dart' as _i526;
import 'package:planlayici/app/di/app_module.dart' as _i759;
import 'package:planlayici/app/di/router_module.dart' as _i854;
import 'package:planlayici/app/env/app_env.dart' as _i296;
import 'package:planlayici/core/auth/dev_access.dart' as _i110;
import 'package:planlayici/core/auth/session_manager.dart' as _i756;
import 'package:planlayici/core/auth/session_manager_impl.dart' as _i297;
import 'package:planlayici/core/auth/session_signals.dart' as _i406;
import 'package:planlayici/core/auth/token_store.dart' as _i103;
import 'package:planlayici/core/network/api_client.dart' as _i517;
import 'package:planlayici/core/platform/build_info.dart' as _i1053;
import 'package:planlayici/core/storage/app_database.dart' as _i105;
import 'package:planlayici/core/storage/secure_store.dart' as _i34;
import 'package:planlayici/core/storage/storage_wiper.dart' as _i119;
import 'package:planlayici/core/sync/outbox_queue.dart' as _i623;
import 'package:planlayici/core/sync/remote_sync_api.dart' as _i32;
import 'package:planlayici/core/sync/sync_api.dart' as _i933;
import 'package:planlayici/core/sync/sync_engine.dart' as _i765;
import 'package:planlayici/core/sync/sync_triggers.dart' as _i1007;
import 'package:planlayici/core/theme/theme_controller.dart' as _i884;
import 'package:planlayici/core/utils/id_generator.dart' as _i737;
import 'package:planlayici/features/auth/presentation/bloc/login_cubit.dart'
    as _i780;
import 'package:planlayici/features/panel/data/repositories/panel_repository_impl.dart'
    as _i359;
import 'package:planlayici/features/panel/data/sources/panel_local_source.dart'
    as _i163;
import 'package:planlayici/features/panel/domain/repositories/panel_repository.dart'
    as _i887;
import 'package:planlayici/features/panel/presentation/bloc/panel_cubit.dart'
    as _i941;
import 'package:planlayici/features/settings/presentation/bloc/settings_cubit.dart'
    as _i148;
import 'package:planlayici/features/tasks/data/repositories/task_repository_impl.dart'
    as _i205;
import 'package:planlayici/features/tasks/data/sources/task_local_source.dart'
    as _i889;
import 'package:planlayici/features/tasks/domain/repositories/task_repository.dart'
    as _i333;
import 'package:planlayici/features/tasks/presentation/bloc/task_form_cubit.dart'
    as _i258;
import 'package:planlayici/features/tasks/presentation/bloc/task_list_cubit.dart'
    as _i835;
import 'package:planlayici/features/week/data/repositories/week_repository_impl.dart'
    as _i493;
import 'package:planlayici/features/week/data/sources/week_local_source.dart'
    as _i369;
import 'package:planlayici/features/week/domain/repositories/week_repository.dart'
    as _i758;
import 'package:planlayici/features/week/presentation/bloc/week_cubit.dart'
    as _i885;
import 'package:planlayici/features/workouts/data/repositories/workout_repository_impl.dart'
    as _i909;
import 'package:planlayici/features/workouts/data/sources/workout_local_source.dart'
    as _i54;
import 'package:planlayici/features/workouts/domain/repositories/workout_repository.dart'
    as _i385;
import 'package:planlayici/features/workouts/presentation/bloc/workouts_cubit.dart'
    as _i603;

extension GetItInjectableX on _i174.GetIt {
  // initializes the registration of main-scope dependencies inside of GetIt
  _i174.GetIt init({
    String? environment,
    _i526.EnvironmentFilter? environmentFilter,
  }) {
    final gh = _i526.GetItHelper(this, environment, environmentFilter);
    final appModule = _$AppModule();
    final routerModule = _$RouterModule();
    gh.lazySingleton<_i406.SessionSignals>(
      () => _i406.SessionSignals(),
      dispose: (i) => i.dispose(),
    );
    gh.lazySingleton<_i737.IdGenerator>(() => _i737.IdGenerator());
    gh.lazySingleton<_i110.DevAccess>(
      () => appModule.devAccess(gh<_i296.AppEnv>()),
    );
    gh.lazySingleton<_i1053.BuildInfo>(
      () => appModule.buildInfo(gh<_i296.AppEnv>()),
    );
    gh.lazySingleton<_i623.OutboxQueue>(
      () => _i623.OutboxQueue(gh<_i105.AppDatabase>()),
    );
    gh.lazySingleton<_i369.WeekLocalSource>(
      () => _i369.WeekLocalSource(gh<_i105.AppDatabase>()),
    );
    gh.lazySingleton<_i54.WorkoutLocalSource>(
      () => _i54.WorkoutLocalSource(gh<_i105.AppDatabase>()),
    );
    gh.lazySingleton<_i385.WorkoutRepository>(
      () => _i909.WorkoutRepositoryImpl(gh<_i54.WorkoutLocalSource>()),
    );
    gh.lazySingleton<_i119.StorageWiper>(
      () => _i119.StorageWiper(gh<_i105.AppDatabase>(), gh<_i34.SecureStore>()),
    );
    gh.lazySingleton<_i163.PanelLocalSource>(
      () => _i163.PanelLocalSource(
        gh<_i105.AppDatabase>(),
        gh<_i623.OutboxQueue>(),
      ),
    );
    gh.lazySingleton<_i889.TaskLocalSource>(
      () => _i889.TaskLocalSource(
        gh<_i105.AppDatabase>(),
        gh<_i623.OutboxQueue>(),
      ),
    );
    gh.lazySingleton<_i758.WeekRepository>(
      () => _i493.WeekRepositoryImpl(gh<_i369.WeekLocalSource>()),
    );
    gh.lazySingleton<_i103.TokenStore>(
      () => _i103.TokenStore(gh<_i34.SecureStore>()),
    );
    gh.lazySingleton<_i517.ApiClient>(
      () => appModule.apiClient(
        gh<_i296.AppEnv>(),
        gh<_i103.TokenStore>(),
        gh<_i406.SessionSignals>(),
        gh<_i737.IdGenerator>(),
        gh<_i110.DevAccess>(),
      ),
    );
    gh.factory<_i885.WeekCubit>(
      () => _i885.WeekCubit(gh<_i758.WeekRepository>()),
    );
    gh.factory<_i603.WorkoutsCubit>(
      () => _i603.WorkoutsCubit(gh<_i385.WorkoutRepository>()),
    );
    gh.lazySingleton<_i933.SyncApi>(
      () => _i32.RemoteSyncApi(gh<_i517.ApiClient>()),
    );
    gh.lazySingleton<_i765.SyncEngine>(
      () => _i765.SyncEngine(
        gh<_i105.AppDatabase>(),
        gh<_i933.SyncApi>(),
        gh<_i737.IdGenerator>(),
      ),
    );
    gh.lazySingleton<_i887.PanelRepository>(
      () => _i359.PanelRepositoryImpl(
        gh<_i163.PanelLocalSource>(),
        gh<_i765.SyncEngine>(),
        gh<_i737.IdGenerator>(),
      ),
    );
    gh.factory<_i941.PanelCubit>(
      () => _i941.PanelCubit(gh<_i887.PanelRepository>()),
    );
    gh.lazySingleton<_i333.TaskRepository>(
      () => _i205.TaskRepositoryImpl(
        gh<_i889.TaskLocalSource>(),
        gh<_i765.SyncEngine>(),
        gh<_i737.IdGenerator>(),
      ),
    );
    gh.lazySingleton<_i756.SessionManager>(
      () => _i297.SessionManagerImpl(
        gh<_i517.ApiClient>(),
        gh<_i103.TokenStore>(),
        gh<_i406.SessionSignals>(),
        gh<_i119.StorageWiper>(),
        gh<_i765.SyncEngine>(),
        gh<_i110.DevAccess>(),
      ),
    );
    gh.factory<_i148.SettingsCubit>(
      () => _i148.SettingsCubit(
        gh<_i756.SessionManager>(),
        gh<_i765.SyncEngine>(),
        gh<_i623.OutboxQueue>(),
        gh<_i884.ThemeController>(),
        gh<_i1053.BuildInfo>(),
      ),
    );
    gh.factory<_i780.LoginCubit>(
      () => _i780.LoginCubit(gh<_i756.SessionManager>()),
    );
    gh.factory<_i258.TaskFormCubit>(
      () => _i258.TaskFormCubit(gh<_i333.TaskRepository>()),
    );
    gh.factory<_i835.TaskListCubit>(
      () => _i835.TaskListCubit(gh<_i333.TaskRepository>()),
    );
    gh.lazySingleton<_i1007.SyncTriggers>(
      () => _i1007.SyncTriggers(
        gh<_i765.SyncEngine>(),
        gh<_i756.SessionManager>(),
      ),
      dispose: (i) => i.dispose(),
    );
    gh.lazySingleton<_i583.GoRouter>(
      () => routerModule.router(gh<_i756.SessionManager>()),
    );
    return this;
  }
}

class _$AppModule extends _i759.AppModule {}

class _$RouterModule extends _i854.RouterModule {}
