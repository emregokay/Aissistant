import 'dart:async';

import 'package:dio/dio.dart';
import 'package:planlayici/core/auth/session_signals.dart';
import 'package:planlayici/core/auth/token_refresher.dart';
import 'package:planlayici/core/auth/token_store.dart';
import 'package:planlayici/core/errors/error_mapper.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/network/api_envelope.dart';
import 'package:planlayici/core/network/interceptors/auth_interceptor.dart';
import 'package:planlayici/core/network/interceptors/identity_headers_interceptor.dart';
import 'package:planlayici/core/network/request_extras.dart';
import 'package:planlayici/core/utils/id_generator.dart';

typedef Decode<T> = T Function(Object? json);

/// The only HTTP layer: one `Dio`, a fixed interceptor chain, `Result<T>`
/// out. Base `{API_BASE_URL}/api/v1` (contracts.md §Transport).
final class ApiClient {
  ApiClient._(this._dio, this._ids);

  /// The only `Dio(` in lib/.
  factory ApiClient.build({
    required String baseUrl,
    required TokenStore tokens,
    required SessionSignals signals,
    required IdGenerator ids,
    String? devApiKey,
    HttpClientAdapter? adapter,
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        headers: {'Accept': 'application/json'},
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
      ),
    );
    if (adapter != null) dio.httpClientAdapter = adapter;
    final bare = dio.clone(interceptors: Interceptors());
    dio.interceptors.addAll([
      IdentityHeadersInterceptor(ids),
      AuthInterceptor(
        tokens: tokens,
        refresher: TokenRefresher(bare, tokens),
        signals: signals,
        bare: bare,
        devApiKey: devApiKey,
      ),
    ]);
    return ApiClient._(dio, ids);
  }

  final Dio _dio;
  final IdGenerator _ids;
  final _tokens = <CancelToken>{};

  Future<Result<T>> get<T>(
    String path, {
    required Decode<T> decode,
    Map<String, Object?>? query,
  }) => _run(
    (token) =>
        _dio.get<Object?>(path, queryParameters: query, cancelToken: token),
    (r) => decode(ApiEnvelope.parse(r.data).data),
  );

  /// Every write carries an `Idempotency-Key`; pass [idempotencyKey] to
  /// reuse one across retries (sync push).
  Future<Result<T>> post<T>(
    String path, {
    required Decode<T> decode,
    Object? body,
    String? idempotencyKey,
    bool skipAuth = false,
  }) => _run(
    (token) => _dio.post<Object?>(
      path,
      data: body,
      cancelToken: token,
      options: Options(
        headers: {'Idempotency-Key': idempotencyKey ?? _ids.v4()},
        extra: {RequestExtras.skipAuth: skipAuth},
      ),
    ),
    (r) => decode(ApiEnvelope.parse(r.data).data),
  );

  Future<Result<void>> delete(String path, {Duration? timeout}) => _run(
    (token) => _dio.delete<Object?>(
      path,
      cancelToken: token,
      options: Options(
        headers: {'Idempotency-Key': _ids.v4()},
        receiveTimeout: timeout,
        sendTimeout: timeout,
      ),
    ),
    (_) {},
  );

  Future<Result<T>> _run<T>(
    Future<Response<Object?>> Function(CancelToken token) call,
    T Function(Response<Object?> response) map,
  ) async {
    final token = CancelToken();
    _tokens.add(token);
    try {
      return Ok(map(await call(token)));
    } on DioException catch (e, st) {
      if (e.type != DioExceptionType.cancel) {
        return Err(ErrorMapper.toFailure(e, st));
      }
    } on Object catch (e, st) {
      return Err(ErrorMapper.toFailure(e, st));
    } finally {
      _tokens.remove(token);
    }
    // Only sign-out cancels: the caller is gone, the future never settles.
    return await Completer<Result<T>>().future;
  }

  /// Sign-out step 1: cancel every in-flight request.
  void cancelAll() {
    for (final t in _tokens.toList()) {
      t.cancel('logout');
    }
    _tokens.clear();
  }
}
