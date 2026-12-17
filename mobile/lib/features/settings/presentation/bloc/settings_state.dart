import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:planlayici/core/auth/auth_state.dart';
import 'package:planlayici/core/sync/sync_state.dart';

part 'settings_state.freezed.dart';

@freezed
abstract class SettingsState with _$SettingsState {
  const factory SettingsState({
    required AuthState auth,
    required SyncState sync,
    DateTime? lastSyncedAt,
    @Default(0) int pending,
    @Default(0) int failed,
    @Default(0) int conflicts,
    @Default(false) bool signingOut,
    @Default(ThemeMode.system) ThemeMode themeMode,
  }) = _SettingsState;
}
