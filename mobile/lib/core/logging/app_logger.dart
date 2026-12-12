import 'dart:developer' as developer;

/// Tagged logger. Never log tokens, passwords or record contents.
final class AppLogger {
  const AppLogger(this.tag);
  final String tag;

  void info(String message) => developer.log(message, name: tag, level: 800);

  void warning(String message) => developer.log(message, name: tag, level: 900);

  void error(String message, [Object? error, StackTrace? stack]) => developer
      .log(message, name: tag, level: 1000, error: error, stackTrace: stack);
}
