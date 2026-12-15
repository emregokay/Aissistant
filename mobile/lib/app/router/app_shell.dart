import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/widgets/widgets.dart';

/// Tab chrome lives here only: Bugün · Hafta · Görevler · Spor · Daha fazla.
class AppShell extends StatelessWidget {
  const AppShell({required this.shell, super.key});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppScaffold(
      body: shell,
      bottomBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: [
          NavigationDestination(
            icon: const Icon(CupertinoIcons.calendar),
            selectedIcon: const Icon(CupertinoIcons.calendar_today),
            label: l10n.tabToday,
          ),
          NavigationDestination(
            icon: const Icon(CupertinoIcons.rectangle_split_3x1),
            selectedIcon: const Icon(CupertinoIcons.rectangle_split_3x1_fill),
            label: l10n.tabWeek,
          ),
          NavigationDestination(
            icon: const Icon(CupertinoIcons.checkmark_square),
            selectedIcon: const Icon(CupertinoIcons.checkmark_square_fill),
            label: l10n.tabTasks,
          ),
          NavigationDestination(
            icon: const Icon(CupertinoIcons.flame),
            selectedIcon: const Icon(CupertinoIcons.flame_fill),
            label: l10n.tabWorkouts,
          ),
          NavigationDestination(
            icon: const Icon(CupertinoIcons.ellipsis),
            label: l10n.tabMore,
          ),
        ],
      ),
    );
  }
}
