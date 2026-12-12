/// `RequestOptions.extra` keys understood by the interceptor chain.
abstract final class RequestExtras {
  /// Credential submission or the refresh call: no auth header, no refresh.
  static const skipAuth = 'skipAuth';

  /// Set on the single replay after a refresh; prevents loops.
  static const retried = 'retried';
}
