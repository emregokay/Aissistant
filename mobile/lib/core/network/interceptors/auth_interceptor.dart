import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:planlayici/core/auth/session_signals.dart';
import 'package:planlayici/core/auth/token_refresher.dart';
import 'package:planlayici/core/auth/token_store.dart';
import 'package:planlayici/core/network/api_envelope.dart';
import 'package:planlayici/core/network/request_extras.dart';

/// Bearer token (proactive refresh < 30 s), or — dev flavor, no token pair —
/// `X-Api-Key`. Never both (the server answers 400). A 401 `TOKEN_EXPIRED`
/// refreshes once and replays once.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this._tokens,
    required this._refresher,
    required this._signals,
    required this._bare,
    this._devApiKey,
  });

  final TokenStore _tokens;
  final TokenRefresher _refresher;
  final SessionSignals _signals;
  final Dio _bare;
  final String? _devApiKey;

  static const _endSession = {
    'SESSION_REVOKED',
    'REFRESH_TOKEN_REUSED',
    'TOKEN_INVALID',
  };

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[RequestExtras.skipAuth] == true) {
      return handler.next(options);
    }
    var token = await _tokens.accessToken();
    if (token != null) {
      final expiresAt = await _tokens.accessExpiresAt();
      final soon = clock.now().add(const Duration(seconds: 30));
      if (expiresAt != null && expiresAt.isBefore(soon)) {
        final outcome = await _refresher.refresh();
        if (outcome == RefreshOutcome.rejected) _signals.reject();
        token = await _tokens.accessToken();
      }
    }
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    } else if (_devApiKey != null) {
      options.headers['X-Api-Key'] = _devApiKey;
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final request = err.requestOptions;
    final sentBearer = request.headers.containsKey('Authorization');
    if (err.response?.statusCode != 401 ||
        !sentBearer ||
        request.extra[RequestExtras.skipAuth] == true ||
        request.extra[RequestExtras.retried] == true) {
      return handler.next(err);
    }
    final code = ApiErrorBody.tryParse(err.response?.data)?.code;
    if (code != 'TOKEN_EXPIRED') {
      if (_endSession.contains(code)) _signals.reject();
      return handler.next(err);
    }
    switch (await _refresher.refresh()) {
      case RefreshOutcome.refreshed:
        final token = await _tokens.accessToken();
        request
          ..headers['Authorization'] = 'Bearer $token'
          ..extra[RequestExtras.retried] = true;
        try {
          return handler.resolve(await _bare.fetch<Object?>(request));
        } on DioException catch (retryError) {
          return handler.next(retryError);
        }
      case RefreshOutcome.rejected:
        _signals.reject();
        return handler.next(err);
      case RefreshOutcome.transient:
        return handler.next(err);
    }
  }
}
