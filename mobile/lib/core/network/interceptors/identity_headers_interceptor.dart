import 'package:dio/dio.dart';
import 'package:planlayici/core/utils/id_generator.dart';

/// Adds `X-Request-Id` (new per logical request, kept on replays) and
/// `Accept-Language`.
class IdentityHeadersInterceptor extends Interceptor {
  IdentityHeadersInterceptor(this._ids);
  final IdGenerator _ids;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers.putIfAbsent('X-Request-Id', _ids.v4);
    options.headers.putIfAbsent('Accept-Language', () => 'tr-TR');
    handler.next(options);
  }
}
