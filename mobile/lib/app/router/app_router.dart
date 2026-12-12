import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:planlayici/app/router/guards.dart';
import 'package:planlayici/app/router/routes.dart';

/// The single `GoRouter`; built once and provided through DI.
GoRouter buildRouter(RouteGuard guard) => GoRouter(
  navigatorKey: rootNavigatorKey,
  routes: $appRoutes,
  initialLocation: const SplashRoute().location,
  refreshListenable: guard.auth,
  onEnter: guard.onEnter,
  debugLogDiagnostics: kDebugMode,
);
