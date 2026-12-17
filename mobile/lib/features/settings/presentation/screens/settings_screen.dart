import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/auth/auth_state.dart';
import 'package:planlayici/core/auth/biometric_lock.dart';
import 'package:planlayici/core/l10n/generated/app_localizations.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/sync/sync_state.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/formatters.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/settings/presentation/bloc/settings_cubit.dart';
import 'package:planlayici/features/settings/presentation/bloc/settings_state.dart';

/// Daha fazla: appearance, sync, account, about.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static String _syncLabel(AppLocalizations l10n, SyncState s) => switch (s) {
    SyncIdle() => l10n.syncStateIdle,
    SyncRunning() => l10n.syncStateRunning,
    SyncPaused() => l10n.syncStatePaused,
    SyncError(:final failure) =>
      '${l10n.syncStateError}: '
          '${l10n.failure(failure)}',
  };

  Future<void> _confirmSignOut(BuildContext context, SettingsState s) async {
    final l10n = context.l10n;
    final cubit = context.read<SettingsCubit>();
    final ok = await showAppConfirm(
      context,
      title: l10n.moreSignOutTitle,
      body: l10n.moreSignOutPending(s.pending + s.failed),
      confirmLabel: l10n.moreSignOut,
      cancelLabel: l10n.cancel,
      destructive: true,
    );
    if (ok) await cubit.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const lock = BiometricLock();
    Widget count(int n) => Text('$n', style: AppTypography.tabular);
    return AppScaffold(
      title: l10n.tabMore,
      body: BlocBuilder<SettingsCubit, SettingsState>(
        builder: (context, s) {
          final cubit = context.read<SettingsCubit>();
          return CustomScrollView(
            slivers: [
              SliverList.list(
                children: [
                  AppSection(
                    header: l10n.moreAppearance,
                    children: [
                      Padding(
                        padding: EdgeInsets.all(context.tokens.space.md),
                        child: AppSegmentedControl<ThemeMode>(
                          segments: {
                            ThemeMode.system: l10n.themeSystem,
                            ThemeMode.light: l10n.themeLight,
                            ThemeMode.dark: l10n.themeDark,
                          },
                          selected: s.themeMode,
                          onChanged: cubit.setThemeMode,
                        ),
                      ),
                    ],
                  ),
                  AppSection(
                    header: l10n.moreSync,
                    children: [
                      AppListTile(title: Text(_syncLabel(l10n, s.sync))),
                      AppListTile(
                        title: Text(l10n.moreLastSync),
                        trailing: Text(
                          s.lastSyncedAt == null
                              ? l10n.moreNever
                              : AppFormat.dateTime(s.lastSyncedAt!),
                        ),
                      ),
                      AppListTile(
                        title: Text(l10n.morePending),
                        trailing: count(s.pending),
                      ),
                      AppListTile(
                        title: Text(l10n.moreFailed),
                        trailing: count(s.failed),
                      ),
                      AppListTile(
                        title: Text(l10n.moreConflicts),
                        trailing: count(s.conflicts),
                      ),
                      AppListTile(
                        title: Text(l10n.moreSyncNow),
                        trailing: const Icon(LucideIcons500.refreshCw),
                        onTap: s.sync is SyncRunning ? null : cubit.syncNow,
                      ),
                    ],
                  ),
                  AppSection(
                    header: l10n.moreAccount,
                    children: [
                      AppListTile(
                        title: Text(switch (s.auth) {
                          Authenticated(method: AuthMethod.devApiKey) =>
                            l10n.moreSignedInDev,
                          _ => l10n.moreSignedIn,
                        }),
                      ),
                      AppListTile(
                        title: Text(l10n.moreBiometric),
                        trailing: Text(
                          lock.available ? '' : l10n.moreComingSoon,
                        ),
                      ),
                      AppButton.destructive(
                        label: l10n.moreSignOut,
                        onPressed: s.signingOut
                            ? null
                            : () => _confirmSignOut(context, s),
                      ),
                    ],
                  ),
                  AppSection(
                    header: l10n.moreAbout,
                    children: [
                      AppListTile(
                        title: Text(l10n.moreVersion),
                        trailing: Text(
                          '${cubit.buildInfo.flavor} · '
                          '${cubit.buildInfo.apiHost}',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const AppBottomInset(),
            ],
          );
        },
      ),
    );
  }
}
