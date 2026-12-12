import 'package:dio/dio.dart';
import 'package:planlayici/core/auth/session_bundle.dart';
import 'package:planlayici/core/auth/token_store.dart';
import 'package:planlayici/core/network/api_envelope.dart';
import 'package:planlayici/core/network/request_extras.dart';

/// Outcome of one refresh attempt.
enum RefreshOutcome {
  refreshed,

  /// 401/403 from `/auth/refresh` (reused, revoked, invalid): session over.
  rejected,

  /// Offline, timeout, 5xx: the session stays.
  transient,
}

/// Single-flight `POST /auth/refresh` on the bare Dio clone (no chain).
class TokenRefresher {
  TokenRefresher(this._bare, this._tokens);
  final Dio _bare;
  final TokenStore _tokens;
  Future<RefreshOutcome>? _inflight;

  Future<RefreshOutcome> refresh() =>
      _inflight ??= _once().whenComplete(() => _inflight = null);

  Future<RefreshOutcome> _once() async {
    final refreshToken = await _tokens.refreshToken();
    if (refreshToken == null) return RefreshOutcome.rejected;
    try {
      final response = await _bare.post<Object?>(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
        options: Options(extra: {RequestExtras.skipAuth: true}),
      );
      final data = ApiEnvelope.parse(response.data).data;
      await _tokens.save(SessionBundle.fromJson(data! as Map<String, Object?>));
      return RefreshOutcome.refreshed;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401 || status == 403) {
        await _tokens.clearTokens();
        return RefreshOutcome.rejected;
      }
      return RefreshOutcome.transient;
    } on Object {
      return RefreshOutcome.transient;
    }
  }
}
