import 'package:go_router/go_router.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/app/router/app_router.dart';
import 'package:planlayici/app/router/guards.dart';
import 'package:planlayici/core/auth/session_manager.dart';

@module
abstract class RouterModule {
  @lazySingleton
  GoRouter router(SessionManager session) =>
      buildRouter(RouteGuard(session.state));
}
