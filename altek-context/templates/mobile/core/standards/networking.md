# Networking

One `ApiClient` wrapping one `Dio` is the only HTTP layer. Every cross-cutting behaviour (identity
headers, auth, retry, logging, error normalization) is an interceptor on that instance, so a repository
never knows about tokens, backoff or `DioException`.

## One client

HARD RULE: exactly one `Dio` is constructed, inside `lib/core/network/api_client.dart`; `Dio(` appears
nowhere else in `lib/`. Variants (upload client, refresh client) derive from it with `dio.clone()`.
HARD RULE: `package:dio` is imported only under `lib/core/network/` and `lib/core/auth/`; features,
repositories and widgets call `ApiClient` and receive `Result<T>`, never `Response`.

```dart
// lib/core/network/api_client.dart — public contract (dio 5.11.1, 2026-09)
import 'package:dio/dio.dart';
import 'package:{{PACKAGE_NAME}}/core/errors/result.dart';
import 'package:{{PACKAGE_NAME}}/core/network/api_envelope.dart';

final class ApiClient {
  /// The only `Dio(` in lib/; baseUrl = AppEnv.apiBaseUrl + '{{API_VERSION_PREFIX}}'.
  factory ApiClient.build(AppEnv env, DeviceIdentity identity, ConnectivityService connectivity, {QueuedInterceptor Function(Dio bare)? auth});

  Future<Result<Fetched<T>?>> get<T>(String path, {Map<String, Object?>? query, // Ok(null) = 304, cache is fresh
      CancelToken? cancelToken, String? etag, required T Function(Object? json) decode});
  Future<Result<PagedResult<T>?>> getPage<T>(String path, {Map<String, Object?>? query, CancelToken? cancelToken,
      String? etag, required T Function(Object? json) decodeItem});  // data: list → items; meta.next_cursor, meta.request_id, ETag
  Future<Result<T>> post<T>(String path, {Object? body, CancelToken? cancelToken,
      String? idempotencyKey, required T Function(Object? json) decode});
  Future<Result<T>> put<T>(String path, {Object? body, CancelToken? cancelToken, required T Function(Object? json) decode});
  Future<Result<T>> patch<T>(String path, {Object? body, CancelToken? cancelToken, required T Function(Object? json) decode});
  Future<Result<void>> delete(String path, {CancelToken? cancelToken});
  Future<Result<T>> upload<T>(String path, FormData Function() buildForm, {void Function(int sent, int total)? onProgress,
      CancelToken? cancelToken, required T Function(Object? json) decode});
  void cancelAll();   // logout step 1: cancels every token handed out through the client
}
```

`decode` receives the unwrapped envelope `data` and calls `XxxDto.fromJson`; the client never knows DTO
types ([standards/models-and-serialization.md](standards/models-and-serialization.md)). Response metadata reaches a
source only through `Fetched<T>` (`value`, `etag` from the `ETag` header, `requestId` from `meta.request_id`; in
`api_envelope.dart`) and `PagedResult<T>` ([standards/repositories-and-caching.md](standards/repositories-and-caching.md)). DI exposes one
app-lifetime instance ([architecture/dependency-injection.md](architecture/dependency-injection.md)).

## Interceptor chain (fixed order)

| # | Interceptor | File | Does |
|---|---|---|---|
| 1 | `IdentityHeadersInterceptor` | `interceptors/identity_headers_interceptor.dart` | adds the headers table below with `putIfAbsent` (a per-call header wins); new `X-Request-Id` per request, copied unchanged onto retries |
| 2 | `AuthInterceptor extends QueuedInterceptor` | `interceptors/auth_interceptor.dart` | attaches `Authorization`, proactive refresh, 401 refresh-and-retry once (only when the app has a session) |
| 3 | `RetryInterceptor` (dio_smart_retry 7.0.1, 2024-11) | configured in `api_client.dart` | idempotent retries, table below |
| 4 | `LoggingInterceptor` | `interceptors/logging_interceptor.dart` | REQ/RES/ERR lines through `AppLogger`, redacted; added only when `kDebugMode` |
| — | `ErrorMapper` | `core/errors/error_mapper.dart` | not an interceptor: `ApiClient` wraps every call and maps to `Failure` |

Order matters: identity first so the refresh call and every retry carry the same request id; auth before
retry so a retried request gets a fresh token; logging last so it sees the final headers and the final
outcome. Every `QueuedInterceptor` path ends in exactly one of `handler.next` / `resolve` / `reject`,
including `catch` blocks — a missed call stalls the queue.

## Identity headers

| Header | Value | Source |
|---|---|---|
| `Accept` | `application/json` | `BaseOptions.headers` |
| `Accept-Language` | active app locale BCP-47 (`tr-TR`), read per request | `DeviceIdentity.locale` |
| `X-Request-Id` | UUID v4, new per logical request; the server echoes it as `meta.request_id` / `error.request_id` | `IdentityHeadersInterceptor` |
| `X-Device-Id` | UUID v4 generated once, kept in secure storage under `StorageKeys.deviceId` | `DeviceIdentity` |
| `X-App-Version` | `package_info_plus` `version+buildNumber` | `DeviceIdentity` |
| `X-App-Platform` | `ios` \| `android` (lowercase) | `DeviceIdentity` |
| `X-Os-Version`, `X-Device-Model` | `device_info_plus`, omitted when empty | `DeviceIdentity` |
| `X-Timezone` | IANA name when available, else UTC offset `+03:00` | `DeviceIdentity` |

HARD RULE: every header value built from device, locale or user data passes `headerSafe()` (transliterate,
then strip to printable ASCII 0x20–0x7E, max 128 chars) before it is set. `HttpClient` encodes header
values as latin1; one `İ` or `Ş` in a device name throws on every request for that user.

Never send: FCM tokens, geo data, session keys or consent flags on every request — those travel in the
body of the endpoint that needs them (push-token registration is its own POST).

## Timeouts

| Phase | Default | Override |
|---|---|---|
| `connectTimeout` | 15 s | never |
| `receiveTimeout` | 30 s | downloads: per request via `Options(receiveTimeout:)`, max 120 s |
| `sendTimeout` | 60 s | uploads: per request, max 300 s |
| Reachability probe (`HEAD /health`) | 3 s | never |

Timeout overrides live in the call site's `Options`, never in `BaseOptions`.

<!-- IF:auth.enabled -->
## Auth and refresh

`AuthInterceptor` owns no token logic: `onRequest` attaches `await SessionManager.accessToken()` (which refreshes
proactively when < 30 s remain); on a 401 for a required-auth request it calls `SessionManager.refresh()` (the
single-flight lives there), and on `Refreshed` retries the original request once through a clone WITHOUT the
auth interceptor (`extra['retried'] = true`); on `RefreshRejected`/`RefreshTransient` it passes the 401 on — the
manager has already run the expiry flow. Requests marked `extra['skipAuth']` (the refresh call itself) or
`extra['authOptional']` are never refreshed here. Token storage, the 401 decision table, refresh-failure
classification and session-expired UX are owned by [standards/session-and-auth.md](standards/session-and-auth.md).
<!-- /IF -->

## Retry policy

| Case | Rule |
|---|---|
| GET / HEAD / OPTIONS + connection error, timeout, 408, 429, 500, 502, 503, 504 | 3 tries, delays 1 s · 2 s · 4 s + jitter ≤ 250 ms; `Retry-After` wins when present |
| PUT / DELETE | same table (idempotent by contract) |
| POST / PATCH | never — unless the request carries `Idempotency-Key`, then as GET |
| 401 | handled by `AuthInterceptor`, never by retry |
| Upload (`FormData` body) | a sent `FormData` is single-use (dio refuses it as already finalized), so `upload` stores `buildForm` in `extra['buildForm']` and every resend (the 401 retry, a user retry) sends a fresh `buildForm()` |
| `CancelToken` cancelled | never retried, never reported |

HARD RULE: a POST or PATCH without `Idempotency-Key` is never auto-retried; a retry loop without a
max-attempts bound is forbidden.
<!-- IF:mobile.offline=offline-first -->
Outbox rows send `<seq>-<deviceId>` as `Idempotency-Key`, so their POSTs retry like GETs ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)).
<!-- /IF -->

## Cancellation

Every list/detail fetch takes a `CancelToken` owned by the view model and cancelled in its dispose
hook or when a newer request supersedes it. `ApiClient` turns
`DioExceptionType.cancel` into a future that never completes (no `Result`, no `Failure`, logged at `fine`,
never reported) — legal only because the awaiting view model is gone or has moved on. Cancelling for
any other reason hangs a spinner; a GET token cancelled on `AppLifecycleState.paused`
([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) is legal only when its owner
re-issues the request on resume. The stale-response guard (request id compared after `await`) is owned
by [architecture/state-management.md](architecture/state-management.md).

Offline fast-fail: while `ConnectivityService.status.value == NetworkStatus.offline`, `ApiClient` fails
POST/PUT/PATCH/DELETE immediately with `NetworkFailure` instead of waiting out the connect timeout; GETs still go
out so the cache path can answer (offline modes: [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)).

## Write coalescing

`ApiClient` coalesces identical in-flight writes (POST/PUT/PATCH/DELETE) onto one `Future` keyed by
`method|path|canonicalJson(query)|canonicalJson(body)`; GET and `FormData` are never coalesced; the slot
is freed in `whenComplete`. Build body maps in stable key order; when two identical writes must both
reach the server, add a client nonce to the body. Debounce/`droppable()` on the button remains the first
line of defence ([standards/forms-and-validation.md](standards/forms-and-validation.md)).

## Envelope and conditional requests

Success bodies are `{ "data": …, "meta": { "next_cursor"?, "request_id" } }`; error bodies are
`{ "error": { "code", "message", "details": { "fields"? }, "request_id" } }` (`core/network/api_envelope.dart`).
`ApiClient` unwraps `data`; `meta` is read only by `getPage` (cursor, request id) and `get` (request id). `get(etag:)` sends
`If-None-Match` and sets `validateStatus` so 304 returns `Ok(null)` meaning "cache is fresh"; the
repository decides TTLs and storage ([standards/repositories-and-caching.md](standards/repositories-and-caching.md)).
A 2xx body that is not a map with `data` is a contract violation → `ServerFailure(code: 'INVALID_RESPONSE')`.

## Error normalization and logging

HARD RULE: `ApiClient` returns `Err(failure)` for every failure; a `DioException`, `SocketException` or
`FormatException` never leaves `lib/core/network/`. The source → `Failure` mapping table lives in
[standards/error-handling.md](standards/error-handling.md).

`LoggingInterceptor` emits the three `REQ` / `RES` / `ERR` line shapes, never bodies in release; the exact shapes,
redaction list, levels and sinks are owned by
[standards/logging-and-monitoring.md](standards/logging-and-monitoring.md). JSON bodies > 50 KB decode in
`Isolate.run` ([standards/performance-budgets.md](standards/performance-budgets.md)). TLS minimum 1.2 and
SPKI pinning are configured on the same `Dio` adapter and owned by
[standards/security-and-privacy.md](standards/security-and-privacy.md).

<!-- IF:mobile.backend=graphql -->
## GraphQL delta

`graphql_flutter` 5.3 (2026-04): ONE `GraphQLClient` built in `api_client.dart` over the same `Dio`-backed
`HttpLink` (`DioLink`) so interceptors 1–4 still apply; `HiveStore` cache, `FetchPolicy.cacheAndNetwork`
for lists; `OperationException` maps to `Failure` in the same `ErrorMapper` (`graphqlErrors[0].extensions['code']` → `ServerFailure(code)`).
<!-- /IF -->
<!-- IF:mobile.backend=firebase or mobile.backend=supabase -->
## BaaS delta

SDK calls (`FirebaseFirestore`, `SupabaseClient`) are wrapped by the same remote sources and mapped in
`ErrorMapper` (`FirebaseException.code` / `PostgrestException.code` → `Failure`); the SDK is never called
from presentation. supabase_flutter 2.18 (2026) must use a `flutter_secure_storage`-backed
`LocalStorage` — the default persists the session in plain preferences. REST calls that remain go through
`ApiClient` unchanged.
<!-- /IF -->

## Anti-patterns

- `Dio(` or `import 'package:dio/dio.dart'` outside `lib/core/network/` and `lib/core/auth/`.
- `Interceptor` (not `QueuedInterceptor`) for token refresh — parallel 401s spend the rotating refresh token twice.
- `dio.fetch(e.requestOptions)` on the SAME instance from inside `onError` — re-enters the chain.
- `RetryInterceptor` without `retryEvaluator` restricting methods — retries POSTs.
- `LogInterceptor(requestBody: true, responseBody: true)` reachable in release.
- `headers['X-Device-Model'] = deviceInfo.model` without `headerSafe()`.
- `receiveTimeout: Duration(minutes: 5)` in `BaseOptions` "because uploads".
- `on DioException catch` in a repository, view model or widget.

See also: [standards/error-handling.md](standards/error-handling.md) · [standards/repositories-and-caching.md](standards/repositories-and-caching.md) · [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md) · [examples/api-client.md](examples/api-client.md)
