/// The only error vocabulary above `data/`: exactly nine leaves.
sealed class Failure {
  const Failure({this.cause, this.stackTrace});

  /// Original exception, for logs only — never shown.
  final Object? cause;
  final StackTrace? stackTrace;

  /// ARB key resolved through `AppLocalizations` (see `failure_message.dart`).
  String get messageKey;
  bool get isReportable => false;
}

final class NetworkFailure extends Failure {
  const NetworkFailure({super.cause, super.stackTrace});
  @override
  String get messageKey => 'errorNetwork';
}

final class TimeoutFailure extends Failure {
  const TimeoutFailure({super.cause, super.stackTrace});
  @override
  String get messageKey => 'errorTimeout';
}

final class UnauthorizedFailure extends Failure {
  const UnauthorizedFailure({this.code, super.cause, super.stackTrace});

  /// Server code, e.g. `INVALID_CREDENTIALS`, `TOKEN_EXPIRED`.
  final String? code;
  @override
  String get messageKey => switch (code) {
    'INVALID_CREDENTIALS' => 'errorInvalidCredentials',
    _ => 'errorSessionExpired',
  };
}

final class ForbiddenFailure extends Failure {
  const ForbiddenFailure({this.code, super.cause, super.stackTrace});
  final String? code;
  @override
  String get messageKey => switch (code) {
    'USER_LOCKED' => 'errorUserLocked',
    _ => 'errorForbidden',
  };
}

final class NotFoundFailure extends Failure {
  const NotFoundFailure({super.cause, super.stackTrace});
  @override
  String get messageKey => 'errorNotFound';
}

final class ValidationFailure extends Failure {
  const ValidationFailure(this.fields, {this.code, super.cause});

  /// Field path → messages (server `fieldErrors`, or local form checks).
  final Map<String, List<String>> fields;
  final String? code;
  @override
  String get messageKey => 'errorValidation';
}

final class ServerFailure extends Failure {
  const ServerFailure({
    required this.code,
    this.status,
    this.retryAfter,
    super.cause,
    super.stackTrace,
  });
  final String code;
  final int? status;
  final Duration? retryAfter;
  @override
  bool get isReportable => status == null || status! >= 500;
  @override
  String get messageKey => switch (code) {
    'LOGIN_RATE_LIMITED' || 'RATE_LIMITED' => 'errorRateLimited',
    _ => 'errorServer',
  };
}

final class CacheFailure extends Failure {
  const CacheFailure({super.cause, super.stackTrace});
  @override
  bool get isReportable => true;
  @override
  String get messageKey => 'errorStorage';
}

final class UnknownFailure extends Failure {
  const UnknownFailure({super.cause, super.stackTrace});
  @override
  bool get isReportable => true;
  @override
  String get messageKey => 'errorUnexpected';
}
