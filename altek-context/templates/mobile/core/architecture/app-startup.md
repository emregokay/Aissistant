# App startup

What runs between process start and the first routed screen, in which order, and how cold-start links, push
taps and 401s are held until the app is ready. Owns the startup order, the `authResolved` gate and the
navigation-ready + pending-navigation contract; flavors, error-handler semantics and routes are linked.

## Entry point and flavor

```dart
// lib/main.dart — the ONLY entry point; the flavor is a compile-time define, not a file
import 'package:{{PACKAGE_NAME}}/app/bootstrap.dart';

Future<void> main() => bootstrap();
```

`flutter run --flavor dev --dart-define-from-file=config/dev.json`; `AppEnv.fromEnvironment()` reads `String.fromEnvironment('API_BASE_URL')`, `FLAVOR`,
optional `SENTRY_DSN` — compile-time constants, extractable from the binary → never secrets. Flavors `{{FLAVORS}}`: [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md).

## `bootstrap()` ordering

| # | Step | Artifact | Runs | Budget | On failure |
|---|---|---|---|---|---|
| 1 | `runZonedGuarded` opens; `WidgetsFlutterBinding.ensureInitialized()` inside the same zone | `app/bootstrap.dart` | before `runApp` | — | — |
| 2 | `AppEnv.fromEnvironment()`; `assert(env.apiBaseUrl.isNotEmpty)` | `app/env/app_env.dart` | before | sync | throw — a misconfigured build never starts |
| 3 | `AppLogger.configure(env)` | `core/logging/app_logger.dart` | before | sync | — |
| 4 | `crash = CrashReporter.forEnv(env)`, `CrashReporter.current = crash`, `await crash.init(env)`; then `FlutterError.onError = crash.onFlutterError` + `PlatformDispatcher.instance.onError = crash.onPlatformError` | `core/logging/crash_reporter.dart` ([standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)) | before | ≤ 100 ms | log, continue (soft) |
| 5 | open `SecureStore` and `PrefsStore` (`SharedPreferencesWithCache`, `allowList: StorageKeys.prefs`); fresh-install guard (`StorageKeys.installed` absent → `SecureStore.deleteAll()`); read refresh-token presence ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)) | `core/storage/` | before | ≤ 50 ms | defaults; treat as signed out |
| 6 | `navigationReady = ValueNotifier(false)` + `composeRoot()` builds the DI graph from env, stores and the flag (library shape below; registrations in [architecture/dependency-injection.md](architecture/dependency-injection.md)) | `app/bootstrap.dart` | before | ≤ 20 ms | throw |
| 7 | `runApp(App)` → first frame; native splash dismisses | `app/app.dart` | — | first frame ≤ 1.0 s mid-tier Android · ≤ 0.4 s iOS | — |
| 8 | `addPostFrameCallback` → `unawaited(deferredInit())` (table below) | `app/bootstrap.dart` | after first frame | item ≤ 100 ms on the main isolate, else `Isolate.run` | per-item `try`/`catch` → `AppLogger`; never aborts startup |

HARD RULE: before `runApp` only steps 1–6 run — no network request, no database open or migration, no
plugin initialisation other than the crash reporter; any single `await` > 100 ms and any awaited sum
> 200 ms before `runApp` (`flutter run --profile --trace-startup`, `timeToFirstFrameMicros`;
[standards/performance-budgets.md](standards/performance-budgets.md)) is a defect.

```dart
// lib/app/bootstrap.dart (contract)
Future<void> bootstrap() async {
  await runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();           // same zone as runApp (zone mismatch otherwise)
    final env = AppEnv.fromEnvironment();
    AppLogger.configure(env);
    final crash = CrashReporter.forEnv(env); CrashReporter.current = crash; await crash.init(env);   // soft-fails; SDK referenced only here
    FlutterError.onError = crash.onFlutterError;          // semantics: standards/error-handling.md
    PlatformDispatcher.instance.onError = crash.onPlatformError;
    final secure = SecureStore();
    final prefs = await PrefsStore.open();
    final navigationReady = ValueNotifier<bool>(false);   // flipped by the splash gate, see below
    runApp(await composeRoot(env, secure, prefs, navigationReady));
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(deferredInit()));
  }, (error, stack) => CrashReporter.current?.onZoneError(error, stack));
}
```

<!-- IF:mobile.crash_reporter=sentry -->
sentry_flutter 9.30.1 (~2026-09): `CrashReporter.init` wraps `SentryFlutter.init(appRunner:)`, which installs its own zone and handlers; `bootstrap.dart` keeps the shape above so the reporter can change without touching startup.
<!-- /IF -->
<!-- IF:mobile.crash_reporter=crashlytics -->
firebase_crashlytics 5.4.0 (~2026-09): `Firebase.initializeApp()` runs inside `CrashReporter.init` as part of step 4 — the only plugin initialisation allowed before `runApp`; push-notifications' `onBackgroundMessage` registration needs no Firebase init.
<!-- /IF -->
<!-- IF:mobile.state=riverpod -->
```dart
Future<Widget> composeRoot(AppEnv env, SecureStore secure, PrefsStore prefs, ValueNotifier<bool> ready) async =>
    ProviderScope(
      overrides: [
        appEnvProvider.overrideWithValue(env), secureStoreProvider.overrideWithValue(secure),
        prefsStoreProvider.overrideWithValue(prefs), navigationReadyProvider.overrideWithValue(ready),
      ],
      child: const App(),
    );
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
Future<Widget> composeRoot(AppEnv env, SecureStore secure, PrefsStore prefs, ValueNotifier<bool> ready) async {
  await configureDependencies(env.flavor.name, env: env, secure: secure, prefs: prefs, navigationReady: ready);
  return const App();                     // App mounts MultiBlocProvider for ≤ 5 app-wide cubits
}
```
<!-- /IF -->

HARD RULE: `App.builder` wrappers (`ForceUpdateGate` → `OfflineBanner` ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)) → child)
perform no I/O and no navigation on mount; the first frame renders from cached state only.

## Splash gate

The native splash (Android 12+ `SplashScreen` API, iOS `LaunchScreen.storyboard` — [operations/platform-config.md](operations/platform-config.md))
covers the gap to the first frame; the Flutter `SplashRoute` (`StartupScreen`) shows the brand mark only while
`StartupGate.decide()` runs. No artificial minimum display time; the gate's hard cap is 3 s.

| Check, in order | Reads | Outcome → `router.go` |
|---|---|---|
| `onboardingCompleted == false` | `PrefsStore` | `OnboardingRoute` |
<!-- IF:auth.enabled -->
| no refresh token | `SecureStore` | `LoginRoute` (consumer guest mode may route `HomeRoute` as unauthenticated — [standards/session-and-auth.md](standards/session-and-auth.md)) |
| refresh token present → `SessionManager.resolve(timeout: 3 s)` — single-flight, the same mutex as the 401 interceptor | network | success → `HomeRoute` authenticated · transient (offline, timeout, 5xx) → `HomeRoute` with cached session marked stale · expired (401 / `invalid_grant`) → clear session, `LoginRoute`, session-expired message |
<!-- /IF -->
| cached force-update / maintenance flag | remote-config cache | `ForceUpdateGate` covers the child, which stays mounted under `Offstage` + `TickerMode(enabled: false)` — replacing it unmounts the router's `Navigator` and every screen's state; its Retry re-reads the config, never exits the app |

Every branch runs the same three steps: (1) `markAuthResolved(outcome)` in a `finally`; (2) `router.go(target)`;
(3) inside `addPostFrameCallback`, `navigationReady.value = true` — a flush in the same frame as the stack-replacing `go()` is wiped by it.

<!-- IF:auth.enabled -->
## `authResolved` gate

```dart
// lib/core/auth/session_manager.dart — startup-relevant surface
enum AuthOutcome { authenticated, unauthenticated }

abstract interface class SessionResolution {
  Future<AuthOutcome> get authResolved;        // completes exactly once per process; first call wins
  void markAuthResolved(AuthOutcome outcome);  // called by StartupGate in a finally
  Future<AuthOutcome> resolve({Duration timeout = const Duration(seconds: 3)});
}
```

| Consumer | Before `authResolved` | After |
|---|---|---|
| `SessionManager.expire(SessionExpiredReason.rejected)` (definitive 401 after a failed refresh) | no-op — a stale-token 401 from an early request must not show "session expired" to a valid user | clear session, `LoginRoute`, message |
| authed bootstrap: push-token registration, permission/role sync, consent sync, crash-reporter user scope | not started | runs only on `authenticated` |

HARD RULE: `markAuthResolved` runs in a `finally` on every `StartupGate` path, including exceptions and the
3 s timeout; a launch in which `authResolved` never completes is a release blocker because 401 handling
stays suppressed for the whole session.

HARD RULE: no authenticated request leaves the app before `authResolved` completes, except the refresh
inside `SessionManager.resolve()`; push-token registration is never called from `bootstrap()`. Token storage, refresh leeway and 401 paths: [standards/session-and-auth.md](standards/session-and-auth.md).
<!-- /IF -->

## Navigation-ready contract and pending navigation

One flag, one queue. `navigationReady` (`ValueNotifier<bool>` created in `bootstrap()`, registered in the DI graph by `composeRoot()`) is the
only readiness signal; `PendingNavigation` (`core/platform/pending_navigation.dart`) is the only queue. Every programmatic entry — cold-start link
(go_router 18.0.2 (~2026-09) initial location via built-in deep linking), warm link, push tap, OAuth callback — ends in `enqueue`.

```dart
// lib/core/platform/pending_navigation.dart — public surface (full code in the example)
final class PendingNavigation {
  PendingNavigation({required this.router, required this.navigationReady}) { navigationReady.addListener(_flush); }
  final GoRouter router;
  final ValueListenable<bool> navigationReady;              // flips to true once per session; flush runs on the change
  void enqueue(GoRouteData? route, {Uri? source}) { /* depth 1, newest wins; same Uri within 2 s ignored */ }
  void clear() { /* logout cleanup list */ }
  void _flush() { /* addPostFrameCallback → route.go(context) through the normal onEnter guards */ }
}
```

| Rule | Value |
|---|---|
| Router guard while `!navigationReady.value` | `onEnter` parks the request in `SplashRoute(from:)` and `enqueue`s it ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)) |
| Queue depth · entry TTL | 1 (newest wins) · 10 min — an older target is dropped, never replayed |
| Validation | allowlist + slug normalisation before `enqueue`; an invalid target is logged and dropped (the navigation doc owns the allowlist) |
| On auth screens | the enqueued route runs through the guards, lands on `LoginRoute(from:)` and resumes after sign-in — never dropped |
| Flush | only inside `addPostFrameCallback`, only while `navigationReady.value == true` |
| Logout | `navigationReady.value = false` then `clear()` — a warm link cannot push content over `LoginRoute` |
<!-- IF:mobile.push -->
| Push tap | `PushRouter` validates `data['route']` and calls the same `enqueue` — no second queue ([standards/push-notifications.md](standards/push-notifications.md)) |
<!-- /IF -->

HARD RULE: `router.go` / `push` is never called from `bootstrap()`, a core service, or a plugin callback
(`getInitialMessage`, `onMessageOpenedApp`, `uriLinkStream`); programmatic entry navigation goes through
`PendingNavigation` and flushes only after `navigationReady`.

<!-- IF:mobile.deep_links or mobile.push -->
Worked example: [examples/push-and-deep-link-routing.md](examples/push-and-deep-link-routing.md).
<!-- /IF -->

## Deferred init (after first frame)

| Item | Trigger | Gate |
|---|---|---|
| `ConnectivityService.start()`; `AppLifecycleListener` in `core/platform/app_lifecycle.dart` | post-frame | — ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) |
| `AppDatabase` open + migrations (drift 2.35.1 (~2026-10), background isolate) | first repository query, lazily | — |
| `DeviceClass` resolved once (`low` / `mid` / `high`; `mid` until known) from RAM + CPU count + Android API via device_info_plus 13.3.0 (2026) | post-frame, first | criteria and consumers owned by [standards/performance-budgets.md](standards/performance-budgets.md) |
| `AppImageCache.configure()` (50 MB on `DeviceClass.low`); `AppImageFallback.keepResident()` | post-frame | after `DeviceClass` ([standards/images-and-assets.md](standards/images-and-assets.md)) |
| remote-config / force-update fetch | post-frame | 3 s timeout; cached value first |
<!-- IF:mobile.push -->
| push: `Firebase.initializeApp()` (no `options:`; a no-op when the crash-reporter step already initialised Firebase), `PushService.init()`, `PushRouter.start()` (`getInitialMessage()`, `onMessageOpenedApp`) | post-frame | no prompt, no registration; a tap is enqueued and held by the guards, never dropped for an anonymous user |
| push token registration | `authResolved` | `authenticated`; permission prompt never at launch |
<!-- /IF -->
<!-- IF:mobile.analytics -->
| `AnalyticsService.init()` | consent record present | after consent ([standards/analytics-and-consent.md](standards/analytics-and-consent.md)) |
<!-- /IF -->

Each item is `unawaited` in its own `try`/`catch` logging to `AppLogger`; one failing item never blocks another; CPU work > 4 ms moves to `Isolate.run`.

## Anti-patterns

- `await Future.wait([db.open(), remoteConfig.fetch()])` before `runApp`; `Firebase.initializeApp()` before `runApp` outside the crash-reporter step.
- `main_dev.dart` / `main_prod.dart` entry files; `flutter_dotenv` at startup.
- `WidgetsFlutterBinding.ensureInitialized()` outside the zone that calls `runApp`.
- `Future.delayed(const Duration(seconds: 1))` as a splash minimum.
- `router.go(` inside `onMessageOpenedApp`, `getInitialMessage().then`, or `uriLinkStream.listen`.
- `expire(` reachable before `markAuthResolved`; `registerPushToken()` in `bootstrap()`.
- A second `appReady` / `_readyToRoute` flag or queue in push or deep-link code.

See also: [architecture/architecture.md](architecture/architecture.md) · [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [architecture/dependency-injection.md](architecture/dependency-injection.md) · [standards/error-handling.md](standards/error-handling.md) · [standards/performance-budgets.md](standards/performance-budgets.md) · [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) · [examples/app-bootstrap-and-router.md](examples/app-bootstrap-and-router.md)
