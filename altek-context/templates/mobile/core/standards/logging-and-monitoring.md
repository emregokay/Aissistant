# Logging and Monitoring

Logs are what the developer sees, the crash reporter is what the team sees, and both leave the device. This doc
owns the `AppLogger` API and levels, the REQ/RES/ERR pattern, the redaction list, the release policy, the
`CrashReporter` facade, user-id hashing, breadcrumbs, performance traces and alert basics. Error vs `Failure`: [standards/error-handling.md](standards/error-handling.md).

## 1. Logger API and levels

```dart
// lib/core/logging/app_logger.dart — the only logging surface; wraps package:logging
final class AppLogger {
  AppLogger(String name) : _log = Logger(name);
  final Logger _log;

  static void configure(AppEnv env) {                       // bootstrap step 3; before any other service
    Logger.root.level = (kReleaseMode || env.flavor == .prod) ? Level.WARNING : Level.ALL;
    Logger.root.onRecord.listen((r) => _sink(r));            // one listener; applies Redaction before every sink
  }

  void debug(String msg) => _log.fine(msg);
  void info(String Function() msg) => _log.info(msg);        // closure: skipped when the level is off
  void warn(String msg, [Object? error, StackTrace? stack]) => _log.warning(msg, error, stack);
  void error(String msg, Object error, StackTrace stack) => _log.severe(msg, error, stack);
}

final _log = AppLogger('{{RESOURCE_CLASS}}RemoteSource');     // one private logger per file, named after the class
```

| Level | `logging` level | Use | Debug | Release |
|---|---|---|---|---|
| debug | `FINE` | per-call detail, state transitions, cache hits | console | off |
| info | `INFO` | REQ/RES lines, lifecycle milestones (`init ready 480ms`), guard skips (`ignored: already loading`) | console | off |
| warn | `WARNING` | expected failures: `Err` results, retries, refresh outcomes, pin mismatch, threat events | console | breadcrumb |
| error | `SEVERE` | an operation did not complete: ERR lines, caught exceptions at a boundary | console | breadcrumb + `CrashReporter.record` |
| fatal | — | uncaught (`FlutterError.onError`, `PlatformDispatcher.onError`) | console | `CrashReporter.record(fatal: true)` |

HARD RULE: `print(`, `debugPrint(`, `developer.log(` and `stdout.write(` are forbidden outside
`lib/core/logging/`; every log line goes through an `AppLogger` instance so redaction and release policy apply
(lint `avoid_print` is an error; [standards/coding-style.md](standards/coding-style.md)).

## 2. REQ / RES / ERR

`LoggingInterceptor` (`core/network/interceptors/logging_interceptor.dart`) emits exactly three line shapes;
sources and repositories never log HTTP themselves ([standards/networking.md](standards/networking.md)).

| Line | Shape | Example |
|---|---|---|
| REQ | `REQ <METHOD> <path> rid=<requestId>` | `REQ GET /v1/{{RESOURCES}} rid=7f3a` |
| RES | `RES <METHOD> <path> rid=<requestId> status=<code> <ms>ms` | `RES GET /v1/{{RESOURCES}} rid=7f3a status=200 142ms` |
| ERR | `ERR <METHOD> <path> rid=<requestId> type=<DioExceptionType> status=<code?>` | `ERR POST /v1/{{RESOURCES}} rid=7f3b type=connectionTimeout` |

- `rid` is the `X-Request-Id` the identity interceptor set, so one id joins client log, server log and crash breadcrumb.
- Query strings are logged with values redacted (`?q=***&page=2`); paths keep ids (opaque, not PII); bodies and
  headers are logged only in debug at `FINE`, after `Redaction.apply`, truncated to 2 KB.
- View models log transitions at `debug` (`emit loading`, `emit data n=20`) and guards at `info`; a `Failure` that
  reaches the UI is logged once at `warn` by the view model, never again by the screen.

## 3. Redaction

```dart
// lib/core/logging/redaction.dart — applied in the root listener, in CrashReporter.beforeSend and in breadcrumbs
final class Redaction {
  static const headers = {'authorization', 'cookie', 'set-cookie', 'x-api-key', 'x-refresh-token'};
  static const jsonKeys = {'password', 'token', 'accessToken', 'refreshToken', 'otp', 'code', 'secret', 'iban', 'pan', 'cvv'};
  static final patterns = <RegExp>[
    RegExp(r'Bearer\s+[A-Za-z0-9\-_.=]+'),                 // tokens
    RegExp(r'[\w.+-]+@[\w-]+\.[\w.]+'),                    // email
    RegExp(r'\+?\d[\d\s().-]{8,}\d'),                      // phone
    RegExp(r'\b[A-Z]{2}\d{2}[A-Z0-9]{11,30}\b'),           // IBAN
    RegExp(r'\b\d{13,19}\b'),                              // PAN
  ];
  static String apply(String text) => patterns.fold(text, (t, re) => t.replaceAll(re, '***'));
  static Map<String, Object?> json(Map<String, Object?> m) =>
      {for (final e in m.entries) e.key: jsonKeys.contains(e.key) ? '***' : e.value};
}
```

| Never logged at any level | Logged as | Owner of the data rule |
|---|---|---|
| passwords, access/refresh tokens, OTP/2FA/reset codes, `idToken`, API keys, DB keys | `***` or field name + length (`password len=12`) | [standards/security-and-privacy.md](standards/security-and-privacy.md) |
| email, phone, name, precise location, government id, raw device ids | `***`; user as `hashedUserId` | [standards/security-and-privacy.md](standards/security-and-privacy.md) |
| request/response bodies of auth, profile, payment and support endpoints | field names only | this doc |
| `TextField` input values, form drafts | never, including breadcrumbs | this doc |

HARD RULE: redaction runs before every sink (console, file, breadcrumb, crash event) and is unit-tested with one
fixture per pattern; a value in `Redaction.jsonKeys` is never written to a log at any level — redaction covers
mistakes, it is not a licence to log secrets.

## 4. Release policy

| Build | Console | Bodies/headers | Breadcrumbs | Crash events | Debug tooling |
|---|---|---|---|---|---|
| debug | all levels, ANSI via `developer.log` | `FINE`, redacted, ≤ 2 KB | yes | to the reporter's `debug` environment, or disabled | debug panel from `lib/features/debug/` (gitignored) |
| profile | `WARNING`+ | never | yes | yes (`profile` environment) | DevTools only |
| release | none | never | `WARNING`+ structured only | yes | none; `kDebugMode` gates every capture interceptor |

Level is derived from `AppEnv.flavor` and `kReleaseMode`; a release build cannot be made verbose by config, a
remote flag or a hidden gesture. Temporary instrumentation is `kDebugMode`-gated AND removed before merge; a
`#region debug` or `// TODO remove` block fails review ([development/dev-workflow.md](development/dev-workflow.md)).

HARD RULE: no diagnostics leave the device except through `CrashReporter` and `AnalyticsService`; an ad-hoc
`HttpClient`, `Socket` or loopback (`127.0.0.1`) trace in `lib/` is forbidden in every build mode.

## 5. Crash reporter

```dart
// lib/core/logging/crash_reporter.dart — one facade; the SDK is referenced only here and in bootstrap
abstract interface class CrashReporter {
  static CrashReporter? current;                                 // set by bootstrap: `current = forEnv(env)..init(env)`; handlers call `current?.onZoneError`
  static CrashReporter forEnv(AppEnv env) => _select(env);       // one switch over `{{CRASH_REPORTER}}`: Sentry / Crashlytics / Noop (IF blocks below)
  Future<void> init(AppEnv env);                                 // bootstrap step 4, BEFORE runApp
  void onFlutterError(FlutterErrorDetails details);              // installed as FlutterError.onError → record(fatal: !details.silent)
  bool onPlatformError(Object error, StackTrace stack);          // installed as PlatformDispatcher.instance.onError; returns true (handled)
  void onZoneError(Object error, StackTrace stack);              // runZonedGuarded onError; semantics: standards/error-handling.md
  void record(Object error, StackTrace stack, {bool fatal = false, Map<String, Object?> context = const {}});
  void breadcrumb(String category, String message, {Map<String, Object?> data = const {}});
  void setUser(String? hashedUserId);                            // null on logout; never email/name
  void setTag(String key, String value);                         // flavor, screen, abi, deviceClass
}
```

| Rule | Value |
|---|---|
| Identity | `setUser(hashedUserId)` after `authResolved`, `setUser(null)` in the logout cleanup list; the hash is `SessionManager.hashedUserId` (SHA-256 of user id + app-level salt from `AppEnv`, first 16 hex chars) |
| PII | `sendDefaultPii = false`; `beforeSend` runs `Redaction.apply` on message, exception value, breadcrumbs and request URLs; screenshots and view-hierarchy attachments off |
| Grouping | throw typed errors (`Failure`, `StateError`), never `throw 'string'`; no interpolated ids in messages (ids go to `context`); which `Failure`s become non-fatal events (`isReportable`) versus `warn` breadcrumbs is the Reporting table of [standards/error-handling.md](standards/error-handling.md) |
| Noise | ignore `SocketException`, `connectionTimeout`, cancelled requests, `RenderFlex overflowed` in debug; alert thresholds in §8 |
| Symbols | every `--obfuscate` build uploads symbols in the same CI step or traces are unreadable ([operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)) |
| Environment | `release = {{APP_ID}}@<version>+<build>`, `environment = AppEnv.flavor`; staff/dev devices tagged `internal=true` and excluded from alert rates |

<!-- IF:mobile.crash_reporter=sentry -->
sentry_flutter 9.30.1 (2026-09): `forEnv` returns `SentryCrashReporter`; its `init` wraps `SentryFlutter.init(appRunner:)` with
`tracesSampleRate` 0.2 release / 1.0 debug, `profilesSampleRate` 0.1, `attachScreenshot = false`,
`enableAutoPerformanceTracing = true`; `sentry_dio` adds HTTP spans; `SentryNavigatorObserver` goes in
`GoRouter.observers`; symbol upload via `sentry_dart_plugin` (version unverified).
<!-- /IF -->
<!-- IF:mobile.crash_reporter=crashlytics -->
firebase_crashlytics 5.4.0 (2026-09): `forEnv` returns `CrashlyticsCrashReporter`; its `init` sets `setCrashlyticsCollectionEnabled(!kDebugMode)`,
`record` → `recordError(error, stack, fatal: fatal)`, `breadcrumb` → `log('$category: $message')`,
`setUser` → `setUserIdentifier`; Dart symbols via `firebase crashlytics:symbols:upload` (syntax unverified) plus the
Xcode dSYM run script; performance via `firebase_performance` traces.
<!-- /IF -->
<!-- IF:mobile.crash_reporter=none -->
`forEnv` returns `NoopCrashReporter`: `record` forwards to `AppLogger.error` so the global handlers in
[standards/error-handling.md](standards/error-handling.md) stay unchanged; no crash visibility — revisit before the first store release.
<!-- /IF -->

HARD RULE: exactly one crash SDK is initialised per build (`{{CRASH_REPORTER}}`); `sentry_flutter` and
`firebase_crashlytics` never coexist in `pubspec.yaml`, and no SDK type appears outside `lib/core/logging/`
and `app/bootstrap.dart`.

## 6. Breadcrumbs

| Category | Message | Data | Emitter |
|---|---|---|---|
| `navigation` | `OrderDetailRoute` | `from`, `to` (route names, no params) | route observer in `app/router/observers.dart` |
| `http` | `GET /v1/{{RESOURCES}} 200` | `rid`, `status`, `ms` (no query values, no body) | `LoggingInterceptor` |
| `state` | `{{RESOURCE_CLASS}}List → error` | `failure` type name | view model base class |
| `user` | `tap submit` | widget key only | `AppButton` (`analyticsId`), never text or input values |
| `security` | `pin mismatch api` / `threat root` | `host`, `pinPrefix`, `threat` | `PinningPolicy`, `ThreatPolicy` |

Keep the last 100 breadcrumbs; a breadcrumb is ≤ 200 chars and passes `Redaction.apply`.

## 7. Performance traces

| Trace | Start → end | Budget | Source |
|---|---|---|---|
| `app.start.cold` | process start → first frame | ≤ 1.0 s mid-tier Android, ≤ 0.4 s iOS | SDK auto + `bootstrap()` marks |
| `app.start.tti` | first frame → `navigationReady` | ≤ 2.0 s | `app/bootstrap.dart` |
| `screen.<Route>` | route push → first data frame | ≤ 1.0 s on cache, ≤ 3.0 s on network | router observer + view model `data` transition |
| `http.<METHOD> <path>` | request → response | p95 ≤ 1.5 s | `sentry_dio` / `firebase_performance` HTTP metric |

Sample 20 % of sessions in release, 100 % in debug; budgets and the CI timeline gate: [standards/performance-budgets.md](standards/performance-budgets.md).

## 8. Alert basics

| Alert | Condition | Action |
|---|---|---|
| crash-free users | < 99.5 % over 24 h on the newest release | halt staged rollout ([operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)) |
| new issue | first seen in a release < 7 days old, ≥ 10 users | triage within 1 business day |
| auth | refresh failures > 2 % of refresh attempts in 1 h | page on-call |
| security | > 50 `pin mismatch` or `threat` events in 1 h | page on-call; check certificate deploy |
| startup | `app.start.cold` p75 regresses > 20 % release over release | block rollout step |

Never alert on a single occurrence, on 4xx `Failure`s or on debug/internal devices.

## Anti-patterns

- `print(` · `debugPrint(` · `developer.log(` outside `lib/core/logging/` · `LogInterceptor(` from dio.
- `Logger.root.level = Level.ALL` reached in release · a remote flag or secret gesture that raises the level.
- `log.info('RES ... body=${response.data}')` without a closure, redaction and the 2 KB cap · logging `request.toJson()` on auth endpoints.
- `Sentry.captureException(` / `FirebaseCrashlytics.instance.` outside `lib/core/logging/`.
- `setUser(SentryUser(email:` · `setUserIdentifier(user.email)` · `setCustomKey('phone'`.
- Both `sentry_flutter:` and `firebase_crashlytics:` in `pubspec.yaml`.
- `throw 'something went wrong'` · `'Order $id failed'` as the exception message (id belongs in `context`).
- `HttpClient()` / `Socket.connect(` posting diagnostics to `127.0.0.1` or any non-`ApiClient` endpoint.
- A `kDebugMode`-gated block with `// remove after verification` merged to `main`.

See also: [standards/error-handling.md](standards/error-handling.md) · [standards/networking.md](standards/networking.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md) · [standards/performance-budgets.md](standards/performance-budgets.md) · [architecture/app-startup.md](architecture/app-startup.md) · [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)
