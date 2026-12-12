# Example: API Client

Reference implementation of `lib/core/network/` and `lib/core/errors/error_mapper.dart`: one `Dio`,
the fixed interceptor chain, write coalescing, envelope unwrapping with 304 support, failure mapping and
the tests that pin the behaviour. Rules are normative in [standards/networking.md](standards/networking.md)
and [standards/error-handling.md](standards/error-handling.md); this file shows the shape. Versions:
dio 5.11.1 (2026-09), dio_smart_retry 7.0.1 (2024-11), mocktail 1.0.5 (2026-05).

## 1. Envelope

```dart
// lib/core/network/api_envelope.dart — the only place that knows the wire shape
final class ApiEnvelope {
  const ApiEnvelope({required this.data, required this.meta});
  final Object? data;
  final Map<String, Object?> meta;
  String? get requestId => switch (meta['request_id']) { final String s => s, _ => null };
  String? get nextCursor => switch (meta['next_cursor']) { final String s => s, _ => null };

  /// Throws [FormatException] on contract violation → ServerFailure(INVALID_RESPONSE) via ErrorMapper.
  static ApiEnvelope parse(Object? body) => switch (body) {
        {'data': final Object? data, 'meta': final Map<String, Object?> meta} => ApiEnvelope(data: data, meta: meta),
        {'data': final Object? data} => ApiEnvelope(data: data, meta: const {}),
        _ => throw const FormatException('body is not an envelope'),
      };
}

/// How response metadata reaches a source: value + ETag header + meta.request_id (networking.md).
final class Fetched<T> { const Fetched(this.value, {this.etag, this.requestId}); final T value; final String? etag, requestId; }

final class ApiErrorBody {
  const ApiErrorBody({this.code, this.message, this.fields, this.requestId});
  final String? code, message, requestId;
  final Map<String, List<String>>? fields; // error.details.fields → ValidationFailure.fields

  static ApiErrorBody? tryParse(Object? body) {
    if (body case {'error': final Map<String, Object?> e}) {
      final d = e['details'];
      final raw = d is Map<String, Object?> ? d['fields'] as Map<String, Object?>? : null;
      return ApiErrorBody(code: e['code'] as String?, message: e['message'] as String?,
          requestId: e['request_id'] as String?,
          fields: raw?.map((k, v) => MapEntry(k, (v as List?)?.cast<String>() ?? const [])));
    }
    return null;
  }
}
```

## 2. ApiClient

```dart
// lib/core/network/api_client.dart
import 'dart:async'; import 'dart:convert';
import 'package:dio/dio.dart'; import 'package:dio_smart_retry/dio_smart_retry.dart'; import 'package:flutter/foundation.dart' show kDebugMode;
// + core/errors/{error_mapper,result,failure}.dart · core/network/{api_envelope,paged_result,interceptors/*}.dart · core/platform/connectivity_service.dart · app/env/app_env.dart

typedef Decode<T> = T Function(Object? json);
const _idempotent = {'GET', 'HEAD', 'OPTIONS', 'PUT', 'DELETE'};

final class ApiClient {
  ApiClient._(this._dio, this._connectivity);

  /// The only `Dio(` in lib/. [auth] builds the QueuedInterceptor from a bare clone (null for session-less apps).
  factory ApiClient.build(AppEnv env, DeviceIdentity identity, ConnectivityService connectivity, {QueuedInterceptor Function(Dio bare)? auth}) {
    final dio = Dio(BaseOptions(baseUrl: '${env.apiBaseUrl}{{API_VERSION_PREFIX}}', headers: {'Accept': 'application/json'},
        connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 30), sendTimeout: const Duration(seconds: 60)));
    final bare = dio.clone(interceptors: Interceptors()); // same adapter + pinning, no chain: used for the 401 retry
    dio.interceptors.addAll([
      IdentityHeadersInterceptor(identity),
      if (auth != null) auth(bare),
      RetryInterceptor(
        dio: dio, retries: 3, retryDelays: const [Duration(seconds: 1), Duration(seconds: 2), Duration(seconds: 4)],
        retryEvaluator: (e, attempt) =>
            (_idempotent.contains(e.requestOptions.method) || e.requestOptions.headers.containsKey('Idempotency-Key')) &&
            DefaultRetryEvaluator(defaultRetryableStatuses).evaluate(e, attempt),
      ),
      if (kDebugMode) LoggingInterceptor(),
    ]);
    return ApiClient._(dio, connectivity);
  }

  final Dio _dio;
  final ConnectivityService _connectivity;          // status.value == offline → writes fast-fail (standards/networking.md)
  final _inflightWrites = <String, Future<Response<Object?>>>{};
  final _tokens = <CancelToken>{};                  // registered in _run; cancelAll() cancels them (logout step 1)

  Future<Response<Object?>> _conditionalGet(String path, Map<String, Object?>? query, CancelToken? t, String? etag) =>
      _dio.get<Object?>(path, queryParameters: query, cancelToken: t, options: Options(
          headers: {if (etag != null) 'If-None-Match': etag}, validateStatus: (s) => s != null && (s < 400 || s == 304)));

  Future<Result<Fetched<T>?>> get<T>(String path, {Map<String, Object?>? query, CancelToken? cancelToken, String? etag,
      required Decode<T> decode}) => _run(() => _conditionalGet(path, query, cancelToken, etag), cancelToken, (r) {
        if (r.statusCode == 304) return null;                                   // cache is fresh
        final env = ApiEnvelope.parse(r.data);
        return Fetched(decode(env.data), etag: r.headers.value('etag'), requestId: env.requestId);
      });

  Future<Result<PagedResult<T>?>> getPage<T>(String path, {Map<String, Object?>? query, CancelToken? cancelToken, String? etag,
      required Decode<T> decodeItem}) => _run(() => _conditionalGet(path, query, cancelToken, etag), cancelToken, (r) {
        if (r.statusCode == 304) return null;
        final env = ApiEnvelope.parse(r.data);
        if (env.data case final List<Object?> items) {
          return PagedResult(items: items.map(decodeItem).toList(growable: false), nextCursor: env.nextCursor,
              requestId: env.requestId, etag: r.headers.value('etag'));
        }
        throw const FormatException('data is not a list');                      // → ServerFailure(INVALID_RESPONSE)
      });

  Future<Result<T>> post<T>(String path, {Object? body, CancelToken? cancelToken, String? idempotencyKey, required Decode<T> decode}) =>
      _write('POST', path, body, cancelToken, decode, headers: {if (idempotencyKey != null) 'Idempotency-Key': idempotencyKey});
  // put / patch / delete / upload follow post through _write; upload sends buildForm() + extra['buildForm'] (never coalesced) + onSendProgress.

  Future<Result<T>> _write<T>(String method, String path, Object? body, CancelToken? token, Decode<T> decode,
      {Map<String, Object?> headers = const {}}) {
    if (_connectivity.status.value == NetworkStatus.offline) return Future.value(const Err(NetworkFailure())); // no 15 s wait
    final key = body is FormData ? null : '$method|$path|${_canonical(body)}';  // coalescing key: stable JSON key order
    Future<Response<Object?>> send() => _dio.request<Object?>(path, data: body, cancelToken: token, options: Options(method: method, headers: headers));
    final future = key == null ? send() : _inflightWrites.putIfAbsent(key, () => send()..whenComplete(() => _inflightWrites.remove(key)).ignore());
    return _run(() => future, token, (r) => decode(ApiEnvelope.parse(r.data).data));
  }

  Future<Result<T>> _run<T>(Future<Response<Object?>> Function() call, CancelToken? token, T Function(Response<Object?>) map) async {
    if (token != null) _tokens.add(token);
    try { return Ok(map(await call())); }
    on DioException catch (e) when e.type == DioExceptionType.cancel { return Completer<Result<T>>().future; } // never completes: only dispose/close/supersede cancel
    on Object catch (e, st) { return Err(ErrorMapper.toFailure(e, st)); }
    finally { if (token != null) _tokens.remove(token); }
  }

  void cancelAll() { for (final t in _tokens.toList()) t.cancel('logout'); _tokens.clear(); }
  static String _canonical(Object? body) => body is Map<String, Object?>
      ? jsonEncode(Map.fromEntries(body.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) : jsonEncode(body);
  // Bodies > 50 KB: ResponseType.plain + decodeBody() in Isolate.run (standards/performance-budgets.md).
}
```

## 3. Identity headers

```dart
// lib/core/network/interceptors/identity_headers_interceptor.dart
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

/// Transliterate, then keep printable ASCII only — HttpClient encodes header values as latin1.
String headerSafe(String value, {int max = 128}) {
  const map = {'ı': 'i', 'İ': 'I', 'ş': 's', 'Ş': 'S', 'ğ': 'g', 'Ğ': 'G', 'ü': 'u', 'Ü': 'U', 'ö': 'o', 'Ö': 'O', 'ç': 'c', 'Ç': 'C', 'ß': 'ss'};
  final ascii = value.split('').map((c) => map[c] ?? c).join().replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
  return ascii.length > max ? ascii.substring(0, max) : ascii;
}

final class IdentityHeadersInterceptor extends Interceptor {
  IdentityHeadersInterceptor(this._id, {Uuid uuid = const Uuid()}) : _uuid = uuid;
  final DeviceIdentity _id; // deviceId, appVersion, platform, osVersion, model, timezone, locale
  final Uuid _uuid;

  @override
  void onRequest(RequestOptions o, RequestInterceptorHandler h) {
    final h0 = o.headers;
    h0.putIfAbsent('X-Request-Id', () => _uuid.v4()); // kept on retry: retry copies RequestOptions
    for (final (name, value) in [('X-Device-Id', _id.deviceId), ('X-App-Version', _id.appVersion),
        ('X-App-Platform', _id.platform), ('X-Os-Version', _id.osVersion), ('X-Device-Model', _id.model),
        ('X-Timezone', _id.timezone), ('Accept-Language', _id.locale)]) {
      final safe = headerSafe(value ?? '');
      if (safe.isNotEmpty) h0.putIfAbsent(name, () => safe);
    }
    h.next(o);
  }
}
```

<!-- IF:auth.enabled -->
## 4. Auth interceptor (single-flight refresh)

```dart
// lib/core/network/interceptors/auth_interceptor.dart
import 'package:dio/dio.dart';
import 'package:{{PACKAGE_NAME}}/core/auth/session_manager.dart';

final class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor(this._session, this._bare); // _bare = dio.clone() WITHOUT this interceptor
  final SessionManager _session;              // owns tokens, proactive + single-flight refresh(), expire(): session-and-auth.md
  final Dio _bare;

  @override
  Future<void> onRequest(RequestOptions o, RequestInterceptorHandler h) async {
    if (o.extra['skipAuth'] == true || o.extra['anonymous'] == true) return h.next(o); // the refresh call; CDN-cached public reads
    try {
      final token = await _session.accessToken();              // refreshes when < 30 s remain; null for guests
      if (token != null) o.headers['Authorization'] = 'Bearer $token';
      h.next(o);
    } on Object catch (e, st) {
      h.reject(DioException(requestOptions: o, error: e, stackTrace: st)); // every path ends in one handler call
    }
  }

  @override
  Future<void> onError(DioException e, ErrorInterceptorHandler h) async {
    final o = e.requestOptions;
    if (e.response?.statusCode != 401 || o.extra['retried'] == true || o.extra['skipAuth'] == true || o.extra['anonymous'] == true ||
        o.extra['authOptional'] == true) return h.next(e);       // optional-auth retry without the header: session-and-auth §401 table
    try {
      var fresh = await _session.accessToken();                // rotated by an earlier queued 401? then no second refresh
      if (fresh == null || 'Bearer $fresh' == o.headers['Authorization']) {
        fresh = switch (await _session.refresh()) {            // single-flight inside SessionManager
          Refreshed(:final pair) => pair.accessToken, RefreshRejected() || RefreshTransient() => null };
      }
      if (fresh == null) return h.next(e);                     // the manager already classified it (expire() or surface)
      o..extra['retried'] = true..headers['Authorization'] = 'Bearer $fresh';
      if (o.extra['buildForm'] case final FormData Function() build) o.data = build(); // a sent FormData is single-use
      h.resolve(await _bare.fetch<Object?>(o));
    } on DioException catch (err) {
      h.reject(err);
    }
  }
}
```

Refresh-failure classification, the 401 decision table, token storage and the session-expired UX: [standards/session-and-auth.md](standards/session-and-auth.md).
<!-- /IF -->

## 5. Logging interceptor

`LoggingInterceptor extends Interceptor` stamps `extra['t0']` in `onRequest`, then logs through
`AppLogger('http')` the three shapes owned by [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md):
`REQ <METHOD> <path> rid=<requestId>` · `RES <METHOD> <path> rid=<requestId> status=<code> <ms>ms` ·
`ERR <METHOD> <path> rid=<requestId> type=<DioExceptionType> status=<code?>`; every method ends in `h.next(...)`.
It never logs headers or bodies, and `ApiClient.build` adds it only under `kDebugMode`.

## 6. Error mapper

```dart
// lib/core/errors/error_mapper.dart — imports: dio, dart:io, json_annotation, drift, sqlite3, core/storage, core/network/retry_after
abstract final class ErrorMapper {
  static Failure toFailure(Object error, StackTrace st) => switch (error) {
        DioException(type: .connectionError || .badCertificate) => NetworkFailure(cause: error, stackTrace: st),
        DioException(type: .connectionTimeout || .sendTimeout || .receiveTimeout) => TimeoutFailure(cause: error, stackTrace: st),
        DioException(type: .badResponse, :final response?) => _fromResponse(response, error, st),
        DioException(error: SocketException() || HttpException() || HandshakeException()) => NetworkFailure(cause: error, stackTrace: st),
        DioException(error: final inner?) => toFailure(inner, st),
        FormatException() || CheckedFromJsonException() || TypeError() =>
          ServerFailure(code: 'INVALID_RESPONSE', cause: error, stackTrace: st),
        DriftWrappedException() || SqliteException() || StorageException() => CacheFailure(cause: error, stackTrace: st),
        _ => UnknownFailure(cause: error, stackTrace: st),
      };

  static Failure _fromResponse(Response<Object?> r, Object cause, StackTrace st) {
    final body = ApiErrorBody.tryParse(r.data);
    final status = r.statusCode ?? 0;
    return switch (status) {
      401 => UnauthorizedFailure(cause: cause, stackTrace: st),
      403 => ForbiddenFailure(cause: cause, stackTrace: st),
      404 => NotFoundFailure(cause: cause, stackTrace: st),
      400 || 422 when body?.fields != null => ValidationFailure(body!.fields!, code: body.code),
      _ => ServerFailure(code: body?.code ?? 'HTTP_$status', status: status, retryAfter: status == 429 || status == 503 ? parseRetryAfter(r.headers.value('retry-after')) : null, cause: cause, stackTrace: st),
    };
  }
}
```

## 7. Wiring

<!-- IF:mobile.state=riverpod -->
```dart
// lib/core/network/api_client.dart (bottom) — keepAlive: app-wide singleton
@Riverpod(keepAlive: true)
ApiClient apiClient(Ref ref) => ApiClient.build(
      ref.watch(appEnvProvider), ref.watch(deviceIdentityProvider), ref.watch(connectivityServiceProvider),
      auth: (bare) => AuthInterceptor(ref.watch(sessionManagerProvider), bare), // omit when auth is disabled
    );
```
Tests override `apiClientProvider.overrideWithValue(FakeApiClient())` in `ProviderContainer.test`.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
// lib/app/di/network_module.dart
@module
abstract class NetworkModule {
  @lazySingleton
  ApiClient apiClient(AppEnv env, DeviceIdentity identity, ConnectivityService connectivity, SessionManager session) =>
      ApiClient.build(env, identity, connectivity, auth: (bare) => AuthInterceptor(session, bare)); // omit when auth is disabled
}
```
Tests register a `FakeApiClient` in `getIt` inside `setUp` and `getIt.reset()` in `tearDown`.
<!-- /IF -->

## 8. Tests

```dart
// test/core/network/identity_headers_test.dart
test('headerSafe strips non-latin1 and transliterates Turkish', () {
  expect(headerSafe('İzmir Şanlıurfa'), 'Izmir Sanliurfa');
  expect(headerSafe('Pixel 9 — ❤'), 'Pixel 9');
});

// test/core/errors/error_mapper_test.dart
test('422 with fields maps to ValidationFailure', () {
  final e = DioException.badResponse(statusCode: 422, requestOptions: RequestOptions(),
      response: Response(requestOptions: RequestOptions(), statusCode: 422,
          data: {'error': {'code': 'VALIDATION_FAILED', 'details': {'fields': {'email': ['invalid']}}}}));
  expect(ErrorMapper.toFailure(e, StackTrace.empty),
      isA<ValidationFailure>().having((f) => f.fields['email'], 'email', ['invalid']));
});
```

<!-- IF:auth.enabled -->
```dart
// test/core/network/auth_interceptor_test.dart — three concurrent 401s spend ONE refresh, each retries once
test('queued 401s refresh once and retry with the rotated token', () async {
  final session = FakeSessionManager(accessToken: 'old', refreshTo: 'new'); // test/fakes/; counts refresh() calls
  final adapter = SequencedAdapter([401, 401, 401, 200, 200, 200]); // fake HttpClientAdapter in test/helpers/
  final dio = Dio()..httpClientAdapter = adapter;
  dio.interceptors.add(AuthInterceptor(session, dio.clone(interceptors: Interceptors())));
  await Future.wait([dio.get<Object?>('/a'), dio.get<Object?>('/b'), dio.get<Object?>('/c')]);
  expect(session.refreshCalls, 1);                                 // the 2nd and 3rd see the rotated token and skip refresh()
  expect(adapter.requests.where((r) => r.headers['Authorization'] == 'Bearer new' && r.extra['retried'] == true).length, 3);
});
```
<!-- /IF -->

See also: [standards/networking.md](standards/networking.md) · [standards/error-handling.md](standards/error-handling.md) · [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md) · [examples/feature-example.md](examples/feature-example.md)
