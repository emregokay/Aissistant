import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:planlayici/core/auth/session_manager.dart';
import 'package:planlayici/core/platform/build_info.dart';
import 'package:planlayici/core/storage/outbox_state.dart';
import 'package:planlayici/core/sync/outbox_queue.dart';
import 'package:planlayici/core/sync/sync_engine.dart';
import 'package:planlayici/core/sync/sync_state.dart';
import 'package:planlayici/core/theme/theme_controller.dart';
import 'package:planlayici/features/settings/presentation/bloc/settings_state.dart';

/// Daha fazla: appearance, sync status, manual sync, account, sign-out.
@injectable
class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit(
    this._session,
    this._sync,
    this._outbox,
    this._theme,
    this.buildInfo,
  ) : super(
        SettingsState(
          auth: _session.state.value,
          sync: _sync.state.value,
          themeMode: _theme.value,
        ),
      );

  final SessionManager _session;
  final SyncEngine _sync;
  final OutboxQueue _outbox;
  final ThemeController _theme;
  final BuildInfo buildInfo;
  final _subs = <StreamSubscription<int>>[];

  void start() {
    _sync.state.addListener(_onSync);
    _theme.addListener(_onTheme);
    _subs.addAll([
      _outbox
          .watchCount(state: OutboxState.pending)
          .listen((n) => _emit(state.copyWith(pending: n))),
      _outbox
          .watchCount(state: OutboxState.failed)
          .listen((n) => _emit(state.copyWith(failed: n))),
      _outbox.watchConflictCount().listen(
        (n) => _emit(state.copyWith(conflicts: n)),
      ),
    ]);
    unawaited(_loadLastSynced());
  }

  Future<void> _loadLastSynced() async {
    final at = await _sync.lastSyncedAt();
    _emit(state.copyWith(lastSyncedAt: at));
  }

  void _onSync() {
    final s = _sync.state.value;
    _emit(
      state.copyWith(
        sync: s,
        lastSyncedAt: s is SyncIdle ? s.lastSyncedAt : state.lastSyncedAt,
      ),
    );
  }

  void _onTheme() => _emit(state.copyWith(themeMode: _theme.value));

  /// Light, dark or the system's; the whole app follows at once.
  Future<void> setThemeMode(ThemeMode mode) => _theme.select(mode);

  void _emit(SettingsState next) {
    if (!isClosed) emit(next);
  }

  Future<void> syncNow() => _sync.sync(force: true);

  Future<void> signOut() async {
    _emit(state.copyWith(signingOut: true));
    await _session.logout();
    _emit(state.copyWith(signingOut: false));
  }

  @override
  Future<void> close() async {
    _sync.state.removeListener(_onSync);
    _theme.removeListener(_onTheme);
    for (final s in _subs) {
      await s.cancel();
    }
    return await super.close();
  }
}
