# Example: app bootstrap and router

Reference implementation of `lib/main.dart` and `lib/app/`: `bootstrap()` in the order the startup doc fixes, the `App` widget (`MaterialApp.router` with theme,
locale and the `builder` wrappers), the single `GoRouter` with its tab shell, guard, error handler, observers and restoration, the splash gate, and the DI wiring.
Code, not rules: step order belongs to [architecture/app-startup.md](architecture/app-startup.md), routing to [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md),
registrations to [architecture/dependency-injection.md](architecture/dependency-injection.md); `AppEnv` is in [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) §2.
Versions: go_router 18.0.2 (2026-09) · go_router_builder 4.5.0 (2026-09, go_router 18 constraint unverified); state-library versions sit beside their wiring below.

## 1. `main.dart` and `bootstrap.dart`

```dart
// lib/main.dart: `Future<void> main() => bootstrap();` — flutter run --flavor dev --dart-define-from-file=config/dev.json
// lib/app/bootstrap.dart — steps 1–8 of architecture/app-startup.md, nothing else
import 'dart:async'; import 'dart:ui' show PlatformDispatcher; import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/app/app.dart'; import 'package:{{PACKAGE_NAME}}/app/env/app_env.dart';
// + core/logging/{app_logger,crash_reporter}.dart · core/storage/{prefs_store,secure_store,storage_keys}.dart
final _log = AppLogger('Bootstrap');
Future<void> bootstrap() async {
  await runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();                 // 1 — same zone as runApp
    final env = AppEnv.fromEnvironment();                       // 2 — asserts flavor + https base URL
    AppLogger.configure(env);                                   // 3
    final crash = CrashReporter.forEnv(env); CrashReporter.current = crash; await crash.init(env);   // 4 — soft-fails; SDK referenced only here
    FlutterError.onError = crash.onFlutterError; PlatformDispatcher.instance.onError = crash.onPlatformError;
    final secure = SecureStore(); final prefs = await PrefsStore.open();   // 5 — SharedPreferencesWithCache, allowList: StorageKeys.prefs
    if (!prefs.getBool(StorageKeys.installed)) { await secure.deleteAll(); await prefs.setBool(StorageKeys.installed, true); } // Keychain survives uninstall
    final navigationReady = ValueNotifier<bool>(false);         // 6 — flipped by StartupScreen, read by PendingNavigation
    runApp(await composeRoot(env, secure, prefs, crash, navigationReady));   // 7
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(deferredInit()));   // 8
  }, (error, stack) => CrashReporter.current?.onZoneError(error, stack));
}
Future<void> deferredInit() async {                             // each item ≤ 100 ms on the main isolate, else Isolate.run; one failure never blocks another
  for (final MapEntry(key: name, value: run) in _deferred.entries) { try { await run(); } on Object catch (e, s) { _log.error('deferred $name failed', e, s); } }
}
```
`_deferred` maps `'connectivity'` → `ConnectivityService.start()`, `'lifecycle'` → `AppLifecycle()`, `'imageCache'` → `AppImageCache.configure()`, `'remoteConfig'` → the 3 s fetch; the table of items and their gates is the startup doc's.

<!-- IF:mobile.state=riverpod -->
```dart
// lib/app/bootstrap.dart (continued) — the composition root is the ProviderScope (flutter_riverpod 3.4.3, 2026-09)
Future<Widget> composeRoot(AppEnv env, SecureStore secure, PrefsStore prefs, CrashReporter crash, ValueNotifier<bool> navigationReady) async =>
    ProviderScope(
      overrides: [appEnvProvider.overrideWithValue(env), secureStoreProvider.overrideWithValue(secure), prefsStoreProvider.overrideWithValue(prefs),
          crashReporterProvider.overrideWithValue(crash), navigationReadyProvider.overrideWithValue(navigationReady)],
      retry: appRetryPolicy, child: const App(),                // Failure-aware retry: architecture/state-management.md §7
    );
// lib/app/env/app_env.dart (bottom) and lib/core/platform/navigation_ready.dart — satisfied only by the override above or a test
@Riverpod(keepAlive: true) AppEnv appEnv(Ref ref) => throw UnimplementedError('override appEnvProvider in bootstrap()');
@Riverpod(keepAlive: true) ValueNotifier<bool> navigationReady(Ref ref) => throw UnimplementedError('override in bootstrap()');
// lib/app/retry_policy.dart — Riverpod 3 provider retry: transient failures only, 200 ms → 800 ms, ≤ 3 attempts (state-management.md §7)
Duration? appRetryPolicy(int retryCount, Object error) =>
    (error is NetworkFailure || error is TimeoutFailure) && retryCount < 3 ? Duration(milliseconds: 200 << retryCount) : null;
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
// lib/app/bootstrap.dart (continued)
Future<Widget> composeRoot(AppEnv env, SecureStore secure, PrefsStore prefs, CrashReporter crash, ValueNotifier<bool> navigationReady) async {
  await configureDependencies(env.flavor.name, env: env, secure: secure, prefs: prefs, crash: crash, ready: navigationReady);
  await getIt.allReady(); return const App();                   // allReady: @preResolve singletons
}
// lib/app/di/injection.dart — get_it 9.3.0 (2026-09) + injectable 3.0.0 (2026-05); injection.config.dart is generated and committed
final getIt = GetIt.instance; const staging = Environment('staging');
@InjectableInit(preferRelativeImports: false) Future<void> configureDependencies(String environment, {required AppEnv env, required SecureStore secure,
    required PrefsStore prefs, required CrashReporter crash, required ValueNotifier<bool> ready}) {
  getIt..registerSingleton<AppEnv>(env)..registerSingleton<SecureStore>(secure)..registerSingleton<PrefsStore>(prefs)
      ..registerSingleton<CrashReporter>(crash)..registerSingleton<NavigationReady>(NavigationReady(ready));
  return getIt.init(environment: environment);                  // generated: ApiClient, SessionManager, repositories, cubits
}
final class NavigationReady { const NavigationReady(this.listenable); final ValueNotifier<bool> listenable; }
```
<!-- /IF -->

## 2. `app.dart`

```dart
// lib/app/app.dart — one MaterialApp.router; theme, locale and builder chain; no I/O, no navigation on mount
import 'package:dynamic_color/dynamic_color.dart'; import 'package:material_ui/material_ui.dart';
// + core/l10n/generated/app_localizations.dart · core/theme/app_theme.dart · core/widgets/{force_update_gate,offline_banner}.dart
class AppView extends StatelessWidget {
  const AppView({super.key, required this.router, required this.themeMode, required this.locale});
  final RouterConfig<Object> router; final ThemeMode themeMode; final Locale? locale;   // locale null = follow device
  @override Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    return DynamicColorBuilder(
      builder: (light, dark) => MaterialApp.router(
        restorationScopeId: 'app', routerConfig: router,          // restoration chain: app → router → shell → branch → page
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,   // '{{APP_DISPLAY_NAME}}' lives in the ARB
        theme: AppTheme.build(brightness: .light, dynamicScheme: light, highContrast: highContrast),
        darkTheme: AppTheme.build(brightness: .dark, dynamicScheme: dark, highContrast: highContrast),
        themeMode: themeMode, themeAnimationDuration: Durations.medium2,   // {{THEME_MODE}} default; user override under StorageKeys.themeMode
        locale: locale, localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => ForceUpdateGate(            // replaces the child when the cached flag is set; routes stay
          child: OfflineBanner(child: child ?? const SizedBox.shrink()),   // 40 dp strip above the Navigator, one instance
        ),
      ),
    );
  }
}
```

<!-- IF:mobile.state=riverpod -->
```dart
class App extends ConsumerWidget { const App({super.key});
  @override Widget build(BuildContext context, WidgetRef ref) =>
      AppView(router: ref.watch(appRouterProvider), themeMode: ref.watch(themeModeProvider), locale: ref.watch(localeControllerProvider));   // router keepAlive; built once
}
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
class App extends StatelessWidget { const App({super.key});
  @override Widget build(BuildContext context) => MultiBlocProvider(      // ≤ 5 app-wide cubits; everything else is route-scoped
        providers: [
          BlocProvider(create: (_) => getIt<AuthCubit>()), BlocProvider(create: (_) => getIt<ThemeCubit>()),
          BlocProvider(create: (_) => getIt<LocaleCubit>()), BlocProvider(create: (_) => getIt<ConnectivityCubit>()),
        ],
        child: Builder(builder: (context) => AppView(router: getIt<GoRouter>(), themeMode: context.watch<ThemeCubit>().state, locale: context.watch<LocaleCubit>().state)),
      );
}
```
<!-- /IF -->

## 3. Routes and the tab shell (`routes.dart`)

```dart
// lib/app/router/routes.dart — every route class; `dart run build_runner build -d` → routes.g.dart (committed)
import 'package:go_router/go_router.dart'; import 'package:material_ui/material_ui.dart';
part 'routes.g.dart';
final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
@TypedGoRoute<SplashRoute>(path: '/splash', name: 'splash')
class SplashRoute extends GoRouteData with $SplashRoute {
  const SplashRoute({this.from}); final String? from;         // URL-encoded location parked by guard step 2
  @override Widget build(BuildContext context, GoRouterState state) => StartupScreen(from: from);
}
// LoginRoute('/login', {from}), NotFoundRoute('/not-found'), UpdateRoute('/update'), OnboardingRoute('/onboarding'), ForbiddenRoute('/forbidden'): same shape
@TypedStatefulShellRoute<AppShellRoute>(branches: [
  TypedStatefulShellBranch<HomeBranch>(routes: [TypedGoRoute<HomeRoute>(path: '/', name: 'home')]),
  TypedStatefulShellBranch<{{RESOURCE_CLASS}}Branch>(routes: [TypedGoRoute<{{RESOURCE_CLASS}}ListRoute>(path: '/{{RESOURCES}}', name: '{{RESOURCES}}_list',
      routes: [TypedGoRoute<{{RESOURCE_CLASS}}DetailRoute>(path: ':id', name: '{{RESOURCE}}_detail')])]),
  TypedStatefulShellBranch<SettingsBranch>(routes: [TypedGoRoute<SettingsRoute>(path: '/settings', name: 'settings')]),
])
class AppShellRoute extends StatefulShellRouteData {
  const AppShellRoute(); static const String $restorationScopeId = 'appShell';
  @override Widget builder(BuildContext context, GoRouterState state, StatefulNavigationShell shell) => AppShell(shell: shell);
}
class HomeBranch extends StatefulShellBranchData {               // {{RESOURCE_CLASS}}Branch and SettingsBranch: same two statics with their own labels and ids
  const HomeBranch(); static const String $restorationScopeId = 'homeBranch'; static final GlobalKey<NavigatorState> $navigatorKey = GlobalKey(debugLabel: 'home');
}
class AppPage<T> extends MaterialPage<T> { const AppPage({required super.child, super.key, super.restorationId, super.fullscreenDialog}); }   // the only page helper: platform transition from PageTransitionsTheme, restoration id per instance
```

```dart
// lib/app/router/app_shell.dart — chrome lives here only; branch screens never add a bottom bar
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell}); final StatefulNavigationShell shell;
  @override Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppScaffold(body: shell,
      bottomBar: NavigationBar(                                  // ≤ 5 labelled destinations; rail ≥ 600 dp: responsive-and-adaptive.md
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex), // re-tap pops to root
        destinations: [NavigationDestination(icon: const Icon(Symbols.home), label: l10n.tabHome), NavigationDestination(icon: const Icon(Symbols.list_alt), label: l10n.{{RESOURCES}}Title),
            NavigationDestination(icon: const Icon(Symbols.settings), label: l10n.tabSettings)],
      ),
    );
  }
}
```

## 4. Router, guard, observers (`app_router.dart`, `guards.dart`, `observers.dart`)

```dart
// lib/app/router/app_router.dart — the single GoRouter; built once, provided through DI
GoRouter buildRouter({required RouteGuard guard, required AppLogger log, required List<NavigatorObserver> observers}) => GoRouter(
      navigatorKey: rootNavigatorKey, routes: $appRoutes,        // $appRoutes is generated
      initialLocation: const SplashRoute().location, restorationScopeId: 'router',
      refreshListenable: guard.refresh,                          // Listenable.merge of auth, onboarding, remote config
      onEnter: guard.onEnter,
      onException: (context, state, router) { log.error('route error ${state.uri.path}', state.error ?? 'unknown', StackTrace.current); router.go(const NotFoundRoute().location); },   // path only, never the query
      observers: observers, debugLogDiagnostics: kDebugMode,      // exactly one NavigatorObserver per concern, root only
    );
```

```dart
// lib/app/router/guards.dart — every redirect in the app; the six-step order is the navigation doc's
final class RouteGuard {
  RouteGuard({required this.auth, required this.onboarding, required this.remoteConfig});
  final ValueListenable<AuthState> auth; final ValueListenable<bool> onboarding; final ValueListenable<RemoteConfigState> remoteConfig;
  late final Listenable refresh = Listenable.merge([auth, onboarding, remoteConfig]);
  static const public = {'/splash', '/login', '/signup', '/reset-password', '/legal', '/update', '/not-found'};
  FutureOr<OnEnterResult> onEnter(BuildContext _, GoRouterState current, GoRouterState next, GoRouter router) {
    final path = next.uri.path; final isPublic = public.any(path.startsWith); final from = next.uri.toString();
    OnEnterResult to(GoRouteData route) => Block.then(() => router.go(route.location));   // never router.go() directly
    if (remoteConfig.value.forceUpdate && path != '/update') return to(const UpdateRoute());
    return switch (auth.value) {
      AuthUnknown() when !isPublic => to(SplashRoute(from: from)),                      // session not resolved yet: park
      Unauthenticated() || AuthGuest() when !isPublic && !_guestAllowed(path) => to(LoginRoute(from: from)),
      Authenticated() when !onboarding.value && !path.startsWith('/onboarding') => to(const OnboardingRoute()),
<!-- IF:auth.rbac -->
      Authenticated(:final permissions) when !_permitted(next, permissions) => to(const ForbiddenRoute()),
<!-- /IF -->
      _ => const Allow(),
    };
  }
  static bool _guestAllowed(String path) => path == '/' || path.startsWith('/{{RESOURCES}}');   // consumer guest mode; empty set when auth is required everywhere
<!-- IF:auth.rbac -->
  static bool _permitted(GoRouterState next, Set<Permission> granted) => switch (next.topRoute?.metadata?['permission']) { final Permission p => granted.contains(p), _ => true };
<!-- /IF -->
}
```

```dart
// lib/app/router/observers.dart — screen name = route name, never the path
class AnalyticsRouteObserver extends NavigatorObserver {
  AnalyticsRouteObserver(this._analytics); final AnalyticsService _analytics;
  void _track(Route<dynamic>? route) { final name = route?.settings.name; if (name != null) _analytics.screen(name); }
  @override void didPush(Route<dynamic> route, Route<dynamic>? previous) => _track(route);
  @override void didPop(Route<dynamic> route, Route<dynamic>? previous) => _track(previous);
  @override void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _track(newRoute);
}
```

## 5. The splash gate (`StartupScreen`)

<!-- IF:mobile.state=riverpod -->
```dart
// lib/features/startup/presentation/screens/startup_screen.dart — brand mark only; hard cap 3 s
class _StartupScreenState extends ConsumerState<StartupScreen> {
  @override void initState() { super.initState(); unawaited(_decide()); }
  Future<void> _decide() async {
    final gate = ref.read(startupGateProvider);                   // reads prefs + SecureStore, resolves the session (3 s timeout)
    GoRouteData target;
    try { target = await gate.decide(from: widget.from); }        // Onboarding · Login(from) · the parked `from` route · Home
    finally { gate.markAuthResolved(); }                          // ALWAYS — 401 handling stays suppressed until this runs
    if (!mounted) return;
    target.go(context);                                           // (2) replace the stack
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(navigationReadyProvider).value = true);   // (3) next frame
  }
  @override Widget build(BuildContext context) => const AppScaffold(body: Center(child: BrandMark()));
}
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
// lib/features/startup/presentation/screens/startup_screen.dart — brand mark only; hard cap 3 s
class _StartupScreenState extends State<StartupScreen> {
  late final StartupGate _gate = getIt<StartupGate>();            // @lazySingleton; not a cubit, so no BlocProvider
  @override void initState() { super.initState(); unawaited(_decide()); }
  Future<void> _decide() async {                                  // same three steps: decide → markAuthResolved in finally → go, then flip ready next frame
    GoRouteData target;
    try { target = await _gate.decide(from: widget.from); } finally { _gate.markAuthResolved(); }
    if (!mounted) return; target.go(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => getIt<NavigationReady>().listenable.value = true);
  }
  @override Widget build(BuildContext context) => const AppScaffold(body: Center(child: BrandMark()));
}
```
<!-- /IF -->
`StartupGate.decide()` is the table in [architecture/app-startup.md](architecture/app-startup.md) § Splash gate; the parked `from` is resolved through `ExternalRouteResolver.fromSegments` and falls back to `HomeRoute`.

## 6. Wiring

<!-- IF:mobile.state=riverpod -->
```dart
// lib/app/router/app_router.dart (bottom)
@Riverpod(keepAlive: true) GoRouter appRouter(Ref ref) {
  final session = ref.watch(sessionManagerProvider);
  final guard = RouteGuard(auth: session.state, onboarding: ref.watch(onboardingStateProvider), remoteConfig: ref.watch(remoteConfigStateProvider));
  final router = buildRouter(guard: guard, log: AppLogger('Router'), observers: [
    AnalyticsRouteObserver(ref.watch(analyticsServiceProvider)),
<!-- IF:mobile.crash_reporter=sentry -->
    SentryNavigatorObserver(),                                   // sentry_flutter 9.30.1 (2026-09): breadcrumbs + transactions
<!-- /IF -->
  ]);
  ref.onDispose(router.dispose); return router;
}
```
Tests: `ProviderContainer.test(overrides: [sessionManagerProvider.overrideWithValue(FakeSessionManager(Authenticated('u1')))])`, then `container.read(appRouterProvider)` and `router.go(...)`; `router.routerDelegate.currentConfiguration.uri` is the assertion.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
// lib/app/di/router_module.dart
@module abstract class RouterModule {
  @lazySingleton RouteGuard guard(SessionManager session, OnboardingState onboarding, RemoteConfigState remoteConfig) =>
      RouteGuard(auth: session.state, onboarding: onboarding.listenable, remoteConfig: remoteConfig.listenable);
  @lazySingleton GoRouter router(RouteGuard guard, AnalyticsService analytics) => buildRouter(guard: guard, log: AppLogger('Router'), observers: [
        AnalyticsRouteObserver(analytics),
<!-- IF:mobile.crash_reporter=sentry -->
        SentryNavigatorObserver(),                               // sentry_flutter 9.30.1 (2026-09)
<!-- /IF -->
      ]);
}
```
Tests: `configureDependencies(Environment.test, …)` in `setUp` with a `FakeSessionManager` registered in a pushed scope, `getIt.reset()` in `tearDown`.
<!-- /IF -->

## 7. Tests that pin this file

| File | Pins |
|---|---|
| `test/app/router/guards_test.dart` | every route × {`AuthUnknown`, anonymous, authenticated-no-onboarding, authenticated, force-update} ends in `Allow` or one `Block` — no loop reaches `redirectLimit` (5) |
| `test/app/router/routes_test.dart` | `$appRoutes` contains `/`; every route has a unique `name`; `SplashRoute(from: x).location` round-trips `from` |
| `test/app/bootstrap_test.dart` | `composeRoot` with the `test` environment resolves every app-lifetime object; no `AppDatabase` or network call before `runApp` (fake clients record zero calls) |
| `test/features/startup/startup_screen_test.dart` | `markAuthResolved` runs when `decide()` throws or times out; `navigationReady` flips only after the frame that performs `go` |
| `integration_test/cold_start_test.dart` | cold start to `HomeRoute` ≤ 2.0 s TTI on the CI device; "Don't keep activities" restores the `{{RESOURCES}}` branch stack |

## Anti-patterns

- `main_dev.dart` / `main_prod.dart`; `if (kDebugMode)` or `env.flavor ==` anywhere below `lib/app/`; `await AppDatabase().open()`, `Firebase.initializeApp()` (outside the crash-reporter step) or a network call before `runApp`.
- `GoRouter(` inside a `build()`; a second `MaterialApp`; `MaterialApp(home:` beside the router.
- `router.go(` inside `onEnter`; `redirect:` on a route for anything but a local alias; `errorBuilder:` without `onException:`; `state.uri.toString()` in the log line; `Scaffold(bottomNavigationBar:` in a branch screen; a `NavigatorObserver` passed per branch.
- `navigationReady.value = true` in the same frame as `target.go(context)`; a second readiness flag; `restorationScopeId` missing on any link of app → router → shell → branch → page.

See also: [architecture/app-startup.md](architecture/app-startup.md) · [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [architecture/dependency-injection.md](architecture/dependency-injection.md) · [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) · [standards/design-tokens.md](standards/design-tokens.md) · [standards/i18n-and-formatting.md](standards/i18n-and-formatting.md) · [examples/feature-example.md](examples/feature-example.md)
<!-- IF:mobile.deep_links or mobile.push -->
· [examples/push-and-deep-link-routing.md](examples/push-and-deep-link-routing.md)
<!-- /IF -->
