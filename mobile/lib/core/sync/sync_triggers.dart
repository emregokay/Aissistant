import 'dart:async';

import 'package:injectable/injectable.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/auth/auth_state.dart';
import 'package:planlayici/core/auth/session_manager.dart';
import 'package:planlayici/core/sync/sync_engine.dart';

/// App-level sync triggers: sign-in / app start and return to foreground.
/// Local writes call `SyncEngine.schedule()` (debounced); list screens sync
/// on pull-to-refresh.
///
/// STAND-IN(MS3): no background sync job; STAND-IN(MS2): no connectivity
/// listener, so network errors back off inside the engine.
@lazySingleton
class SyncTriggers {
  SyncTriggers(this._engine, this._session);
  final SyncEngine _engine;
  final SessionManager _session;
  AppLifecycleListener? _lifecycle;

  void start() {
    _session.state.addListener(_onAuth);
    _lifecycle = AppLifecycleListener(onResume: _sync);
    _onAuth();
  }

  void _onAuth() {
    if (_session.state.value is Authenticated) _sync();
  }

  void _sync() {
    if (_session.state.value is Authenticated) unawaited(_engine.sync());
  }

  @disposeMethod
  void dispose() {
    _session.state.removeListener(_onAuth);
    _lifecycle?.dispose();
  }
}
