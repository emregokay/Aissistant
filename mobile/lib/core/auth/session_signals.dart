import 'dart:async';

import 'package:injectable/injectable.dart';

/// The network layer tells the session layer that the server ended the
/// session (refresh rejected, session revoked). Breaks the
/// ApiClient ↔ SessionManager cycle.
@lazySingleton
class SessionSignals {
  final _rejected = StreamController<void>.broadcast();

  Stream<void> get rejected => _rejected.stream;
  void reject() => _rejected.add(null);

  @disposeMethod
  Future<void> dispose() => _rejected.close();
}
