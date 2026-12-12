# Error Handling

Every failure in the app is one of nine `Failure` types, travels as `Result<T>` from the data layer to the
view model, and reaches the screen as state with a localized message. No exception type from dio, Drift,
the platform or JSON parsing is visible above `data/`.

## Failure hierarchy

```dart
// lib/core/errors/failure.dart — the ONLY error vocabulary above data/
sealed class Failure {
  const Failure({this.cause, this.stackTrace});
  final Object? cause;          // original exception, for logs only — never shown
  final StackTrace? stackTrace;
  String get messageKey;        // ARB key resolved via AppLocalizations
  bool get isReportable => false;
}
final class NetworkFailure      extends Failure { const NetworkFailure({super.cause, super.stackTrace}); String get messageKey => 'errorNetwork'; }
final class TimeoutFailure      extends Failure { /* 'errorTimeout' */ }
final class UnauthorizedFailure extends Failure { /* 'errorSessionExpired' */ }
final class ForbiddenFailure    extends Failure { /* 'errorForbidden' */ }
final class NotFoundFailure     extends Failure { /* 'errorNotFound' */ }
final class ValidationFailure   extends Failure { const ValidationFailure(this.fields, {this.code}); final Map<String, List<String>> fields; final String? code; /* 'errorValidation' */ }
final class ServerFailure       extends Failure { const ServerFailure({required this.code, this.status, this.retryAfter, super.cause, super.stackTrace}); final String code; final int? status;
                                                  final Duration? retryAfter; /* 429 / 503 */ bool get isReportable => status == null || status! >= 500; /* 'errorServer' or a per-code key */ }
final class CacheFailure        extends Failure { bool get isReportable => true; /* 'errorStorage' */ }
final class UnknownFailure      extends Failure { bool get isReportable => true; /* 'errorUnexpected' */ }
```

HARD RULE: `Failure` has exactly these nine leaves in `lib/core/errors/failure.dart`; a new business
condition is a `ServerFailure(code)` with a new row in the message table, never a tenth class in a feature.
Branch on type and `code` — never on `cause.toString()` or server `message` text.

## Result<T>

```dart
// lib/core/errors/result.dart
sealed class Result<T> {
  const Result();
  R when<R>({required R Function(T value) ok, required R Function(Failure f) err}) =>
      switch (this) { Ok(:final value) => ok(value), Err(:final failure) => err(failure) };
  Result<R> map<R>(R Function(T value) f) =>
      switch (this) { Ok(:final value) => Ok(f(value)), Err(:final failure) => Err(failure) };
}
final class Ok<T> extends Result<T> { const Ok(this.value); final T value; }
final class Err<T> extends Result<T> { const Err(this.failure); final Failure failure; }

// view model usage — exhaustive, no default branch
switch (await repo.load(id)) {
  case Ok(:final value): state = AsyncData(value);
  case Err(:final failure): state = AsyncError(failure, StackTrace.current); // UnauthorizedFailure too: the session layer already ran the expiry flow
}
```

HARD RULE: every repository method returns `Future<Result<T>>` or `Stream<T>`; remote sources return `Result`
straight from `ApiClient`, local sources throw typed exceptions, repositories map, view models switch.
`try`/`catch` in `presentation/` is a defect.

## Source → Failure mapping

`ErrorMapper.toFailure(Object error, StackTrace st)` in `lib/core/errors/error_mapper.dart` is the single mapper.

| Source | Failure |
|---|---|
| `DioExceptionType.connectionError`; `SocketException`, `HttpException` (connection closed before the full header) or `HandshakeException` inside any `DioException` | `NetworkFailure` — never `UnknownFailure`, which reports and shows the generic error for a dropped connection |
| `connectionTimeout` · `sendTimeout` · `receiveTimeout` | `TimeoutFailure` |
| `badCertificate` (pin mismatch) | `NetworkFailure` + security event logged (host, no body) |
| `badResponse` 401 | `UnauthorizedFailure` |
| `badResponse` 403 | `ForbiddenFailure` |
| `badResponse` 404 | `NotFoundFailure` |
| `badResponse` 400 / 422 with `error.details.fields` | `ValidationFailure(fields, code: error.code)` |
| `badResponse` 409 · 429 · other 4xx | `ServerFailure(code: error.code ?? 'HTTP_<status>', status)`; a 429 carries `retryAfter` from `parseRetryAfter` ([standards/request-pacing.md](standards/request-pacing.md)) |
| `badResponse` 5xx | `ServerFailure(code: error.code ?? 'HTTP_<status>', status)` — reportable; a 503 carries `retryAfter` |
| 2xx body not `{ "data": … }`, `CheckedFromJsonException`, `FormatException`, `TypeError` in `fromJson` | `ServerFailure(code: 'INVALID_RESPONSE', status)` — reportable |
| `DriftWrappedException`, `SqliteException`, `StorageException` (the `core/storage/` wrappers' typed exception around `PlatformException`) | `CacheFailure` |
| `DioExceptionType.cancel` | no Failure — the future never completes; only dispose/close or a superseding request may cancel ([standards/networking.md](standards/networking.md)) |
| anything else | `UnknownFailure` — reportable |

HARD RULE: `DioException`, `SocketException`, `PlatformException`, `DriftWrappedException` and
`FormatException` are caught only inside `lib/core/network/`, `lib/core/storage/` and
`features/*/data/`; the mapper is called there and nowhere else.

## User-facing messages

`messageKey` is an ARB key in `lib/core/l10n/arb/app_*.arb`; the screen resolves it through one extension
`failure.message(context.l10n)` (`lib/core/errors/failure.dart`), which also handles per-code
`ServerFailure` keys (`CONFLICT` → `errorConflict`, `RATE_LIMITED` → `errorTooManyRequests`, unknown code →
`errorServer`) and the `ValidationFailure` generic line. Field texts in `ValidationFailure.fields` are
server-localized via `Accept-Language` and shown verbatim only next to their field
([standards/forms-and-validation.md](standards/forms-and-validation.md)). ARB workflow:
[standards/i18n-and-formatting.md](standards/i18n-and-formatting.md).

HARD RULE: presentation never renders `failure.toString()`, `error.toString()`, `e.message`, or server
`message` text as a user-facing string; the only path is `messageKey` → `AppLocalizations`.

## Global handlers

Set once in `bootstrap()` before `runApp` (position owned by [architecture/app-startup.md](architecture/app-startup.md)); the
three handlers are instance methods of the `CrashReporter` facade (`crash = CrashReporter.forEnv(env)..init(env)`, published as
`CrashReporter.current` by bootstrap — [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)):

```dart
FlutterError.onError = crash.onFlutterError;              // build/layout/paint: presentError(details) + record(details.exception, details.stack)
PlatformDispatcher.instance.onError = crash.onPlatformError; // uncaught async, any isolate: record(error, stack, fatal: true); returns true → app keeps running
runZonedGuarded(() { ...; runApp(...); }, (e, s) => CrashReporter.current?.onZoneError(e, s)); // zone errors; ensureInitialized() and runApp in the SAME zone
ErrorWidget.builder = (details) => kReleaseMode
    ? const AppErrorView.compact()           // never the red/grey error box in release
    : ErrorWidget(details.exception);
```

`PlatformDispatcher.onError` (Flutter 3.3, 2022-08, unverified) makes the zone optional for error capture; `bootstrap()`
still uses `runZonedGuarded` and a zone mismatch between `ensureInitialized()` and `runApp` is a framework error.

## No hanging spinner

HARD RULE: every loading state has a terminal transition: a view model that sets loading must set data
or `Err` on every code path, including `catch`, cancellation and `mounted == false`; the maximum time a
spinner can stay without a transition is the request timeout (30 s receive). A view-model test asserts
the error transition for each mutation. Keep the last good data on refresh/pagination errors
([architecture/state-management.md](architecture/state-management.md)).

## Error surface decision

| Situation | Surface | Owner |
|---|---|---|
| Initial load failed, nothing to show | full-screen `AppErrorView(failure, onRetry)`; `NetworkFailure` → `offline` variant with auto-retry on reconnect | [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) |
| Refresh or next page failed with data on screen | keep data; `showAppSnackBar(…, variant: .error)` for refresh, inline footer retry for pagination | [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) |
| Mutation failed (save, toggle, delete) | `showAppSnackBar(…, variant: .error)` + optimistic rollback; button returns to idle | [standards/notification-and-feedback.md](standards/notification-and-feedback.md) |
| `ValidationFailure` | inline per-field errors, scroll to first; generic line only when no field matched | [standards/forms-and-validation.md](standards/forms-and-validation.md) |
| `ForbiddenFailure` on a screen | `no-permission` empty state, never a spinner or blank | [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) |
| Device offline (any screen) | persistent banner, not a snackbar | [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) |
<!-- IF:auth.enabled -->
`UnauthorizedFailure` after a failed refresh opens the session-expired flow once (one modal, never one
per failing request) — [standards/session-and-auth.md](standards/session-and-auth.md).
<!-- /IF -->

## Reporting

| Failure | Crash reporter | Log level |
|---|---|---|
| `Network`, `Timeout`, `NotFound`, `Forbidden`, `Validation`, `ServerFailure` 4xx | breadcrumb only | `info` |
| `UnauthorizedFailure` | breadcrumb; counter metric on refresh failure | `warning` |
| `ServerFailure` 5xx / `INVALID_RESPONSE`, `CacheFailure`, `UnknownFailure` | non-fatal event with `code`, `path`, `requestId`, no body | `severe` |
| Uncaught (global handlers) | fatal | `shout` |

`isReportable` drives the first column; report with the `Failure` as the exception and `cause` as extra so
grouping is by type + `code`, not by interpolated ids.

## Anti-patterns

- `catch (e)` writing `e.toString()` into state — raw text to the user and an unreportable string.
- `if (e.message.contains('already exists'))` — branch on `ServerFailure.code`.
- `on DioException` outside `core/network/`, `core/storage/`, `features/*/data/`.
- `Result` with a `default:` branch in a `switch` — exhaustiveness is the point.
- `return Err(UnknownFailure())` for a parsed 4xx — map the status.
- `throw Exception('...')` in a repository — repositories return, local sources throw typed exceptions.
- `catch (_) {}` or `.ignore()` on a user-triggered future — silent failure.
- Resetting state to `initial` right after an error — the error view flashes and the page reads "empty".

See also: [standards/networking.md](standards/networking.md) · [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) · [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md) · [architecture/state-management.md](architecture/state-management.md) · [examples/api-client.md](examples/api-client.md)
