import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/app/router/routes.dart';
import 'package:planlayici/core/auth/auth_state.dart';

/// Every redirect in the app.
final class RouteGuard {
  RouteGuard(this.auth);
  final ValueListenable<AuthState> auth;

  FutureOr<OnEnterResult> onEnter(
    BuildContext _,
    GoRouterState current,
    GoRouterState next,
    GoRouter router,
  ) {
    final path = next.uri.path;
    OnEnterResult to(String location) => location == path
        ? const Allow()
        : Block.then(() => router.go(location));
    return switch (auth.value) {
      AuthUnknown() => to(const SplashRoute().location),
      Unauthenticated() => to(const LoginRoute().location),
      Authenticated() when path == '/splash' || path == '/login' => to(
        const PanelRoute().location,
      ),
      Authenticated() => const Allow(),
    };
  }
}
