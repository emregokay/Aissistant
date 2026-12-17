import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/app/di/injection.dart';
import 'package:planlayici/app/router/app_shell.dart';
import 'package:planlayici/core/auth/session_manager.dart';
import 'package:planlayici/features/auth/auth.dart';
import 'package:planlayici/features/auth/presentation/bloc/login_cubit.dart';
import 'package:planlayici/features/panel/panel.dart';
import 'package:planlayici/features/panel/presentation/bloc/panel_cubit.dart';
import 'package:planlayici/features/settings/presentation/bloc/settings_cubit.dart';
import 'package:planlayici/features/settings/settings.dart';
import 'package:planlayici/features/startup/startup.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_form_cubit.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_list_cubit.dart';
import 'package:planlayici/features/tasks/tasks.dart';
import 'package:planlayici/features/week/presentation/bloc/week_cubit.dart';
import 'package:planlayici/features/week/week.dart';
import 'package:planlayici/features/workouts/presentation/bloc/workouts_cubit.dart';
import 'package:planlayici/features/workouts/workouts.dart';

part 'routes.g.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

@TypedGoRoute<SplashRoute>(path: '/splash', name: 'splash')
class SplashRoute extends GoRouteData with $SplashRoute {
  const SplashRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      StartupScreen(onStart: getIt<SessionManager>().resolve);
}

@TypedGoRoute<LoginRoute>(path: '/login', name: 'login')
class LoginRoute extends GoRouteData with $LoginRoute {
  const LoginRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => BlocProvider(
    create: (_) => getIt<LoginCubit>(),
    child: const LoginScreen(),
  );
}

@TypedStatefulShellRoute<AppShellRoute>(
  branches: [
    TypedStatefulShellBranch<PanelBranch>(
      routes: [TypedGoRoute<PanelRoute>(path: '/', name: 'panel')],
    ),
    TypedStatefulShellBranch<WeekBranch>(
      routes: [TypedGoRoute<WeekRoute>(path: '/week', name: 'week')],
    ),
    TypedStatefulShellBranch<TasksBranch>(
      routes: [
        TypedGoRoute<TaskListRoute>(
          path: '/tasks',
          name: 'tasks',
          routes: [
            TypedGoRoute<TaskNewRoute>(path: 'new', name: 'task_new'),
            TypedGoRoute<TaskEditRoute>(path: ':id', name: 'task_edit'),
          ],
        ),
      ],
    ),
    TypedStatefulShellBranch<WorkoutsBranch>(
      routes: [
        TypedGoRoute<WorkoutsRoute>(path: '/workouts', name: 'workouts'),
      ],
    ),
    TypedStatefulShellBranch<MoreBranch>(
      routes: [TypedGoRoute<MoreRoute>(path: '/more', name: 'more')],
    ),
  ],
)
class AppShellRoute extends StatefulShellRouteData {
  const AppShellRoute();

  @override
  Widget builder(
    BuildContext context,
    GoRouterState state,
    StatefulNavigationShell navigationShell,
  ) => AppShell(shell: navigationShell);
}

class PanelBranch extends StatefulShellBranchData {
  const PanelBranch();
}

class WeekBranch extends StatefulShellBranchData {
  const WeekBranch();
}

class TasksBranch extends StatefulShellBranchData {
  const TasksBranch();
}

class WorkoutsBranch extends StatefulShellBranchData {
  const WorkoutsBranch();
}

class MoreBranch extends StatefulShellBranchData {
  const MoreBranch();
}

class PanelRoute extends GoRouteData with $PanelRoute {
  const PanelRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => BlocProvider(
    create: (_) => getIt<PanelCubit>()..start(),
    child: PanelScreen(
      onAddTask: () => unawaited(const TaskNewRoute().push<void>(context)),
    ),
  );
}

class WeekRoute extends GoRouteData with $WeekRoute {
  const WeekRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => BlocProvider(
    create: (_) => getIt<WeekCubit>()..start(),
    child: const WeekScreen(),
  );
}

class TaskListRoute extends GoRouteData with $TaskListRoute {
  const TaskListRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => BlocProvider(
    create: (_) => getIt<TaskListCubit>()..start(),
    child: TaskListScreen(
      onOpen: (id) => unawaited(
        id == null
            ? const TaskNewRoute().push<void>(context)
            : TaskEditRoute(id: id).push<void>(context),
      ),
    ),
  );
}

/// Full-screen form above the tab bar.
class TaskNewRoute extends GoRouteData with $TaskNewRoute {
  const TaskNewRoute();

  static final GlobalKey<NavigatorState> $parentNavigatorKey = rootNavigatorKey;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      _taskForm(context, null);
}

class TaskEditRoute extends GoRouteData with $TaskEditRoute {
  const TaskEditRoute({required this.id});
  final String id;

  static final GlobalKey<NavigatorState> $parentNavigatorKey = rootNavigatorKey;

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      _taskForm(context, id);
}

Widget _taskForm(BuildContext context, String? id) => BlocProvider(
  create: (_) {
    final cubit = getIt<TaskFormCubit>();
    unawaited(cubit.load(id));
    return cubit;
  },
  child: TaskFormScreen(onDone: () => context.pop()),
);

class WorkoutsRoute extends GoRouteData with $WorkoutsRoute {
  const WorkoutsRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => BlocProvider(
    create: (_) => getIt<WorkoutsCubit>()..start(),
    child: const WorkoutsScreen(),
  );
}

class MoreRoute extends GoRouteData with $MoreRoute {
  const MoreRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) => BlocProvider(
    create: (_) => getIt<SettingsCubit>()..start(),
    child: const SettingsScreen(),
  );
}
