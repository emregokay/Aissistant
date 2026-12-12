import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:planlayici/core/logging/app_logger.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Crash reporting facade. Sentry is the only SDK and is referenced only here;
/// without a DSN every call is a no-op.
final class CrashReporter {
  CrashReporter({this._dsn, this._environment});

  final String? _dsn;
  final String? _environment;
  static const _log = AppLogger('CrashReporter');

  bool get enabled => _dsn != null;

  /// Soft-fails: a broken reporter never blocks startup.
  Future<void> init() async {
    if (!enabled) return;
    try {
      await SentryFlutter.init((o) {
        o
          ..dsn = _dsn
          ..environment = _environment
          ..sendDefaultPii = false;
      });
    } on Object catch (e, s) {
      _log.error('init failed', e, s);
    }
  }

  void onFlutterError(FlutterErrorDetails details) {
    FlutterError.presentError(details);
    record(details.exception, details.stack);
  }

  bool onPlatformError(Object error, StackTrace stack) {
    record(error, stack);
    return true;
  }

  void record(Object error, StackTrace? stack) {
    _log.error('uncaught', error, stack);
    if (enabled) unawaited(Sentry.captureException(error, stackTrace: stack));
  }
}
