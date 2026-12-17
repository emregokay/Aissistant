import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/widgets/widgets.dart';

/// Tab chrome lives here only. Visual order Hafta · Görevler · [Bugün] ·
/// Spor · Daha fazla, with Bugün raised in the middle; branches keep their
/// route order (Bugün is branch 0).
class AppShell extends StatelessWidget {
  const AppShell({required this.shell, super.key});
  final StatefulNavigationShell shell;

  /// Visual slot → branch index.
  static const _branchOf = [1, 2, 0, 3, 4];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppScaffold(
      body: shell,
      bottomBar: AppTabBar(
        selected: _branchOf.indexOf(shell.currentIndex),
        onSelect: (slot) {
          final branch = _branchOf[slot];
          shell.goBranch(branch, initialLocation: branch == shell.currentIndex);
        },
        tabs: [
          AppTab(
            icon: LucideIcons300.calendarDays,
            selectedIcon: LucideIcons500.calendarDays,
            label: l10n.tabWeek,
          ),
          AppTab(
            icon: LucideIcons300.listChecks,
            selectedIcon: LucideIcons500.listChecks,
            label: l10n.tabTasks,
          ),
          AppTab(
            icon: LucideIcons300.sun,
            selectedIcon: LucideIcons500.sun,
            label: l10n.tabToday,
          ),
          AppTab(
            icon: LucideIcons300.dumbbell,
            selectedIcon: LucideIcons500.dumbbell,
            label: l10n.tabWorkouts,
          ),
          AppTab(
            icon: LucideIcons300.layoutGrid,
            selectedIcon: LucideIcons500.layoutGrid,
            label: l10n.tabMore,
          ),
        ],
      ),
    );
  }
}
