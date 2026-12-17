import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';

/// One destination of [AppTabBar].
@immutable
class AppTab {
  const AppTab({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// The floating tab bar: a graphite pill with the middle tab raised as a
/// signal-orange circle. [tabs] are in visual order (an odd count); the
/// middle one is raised. Labels ignore Dynamic Type, as iOS tab bars do.
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    required this.tabs,
    required this.selected,
    required this.onSelect,
    super.key,
  });

  final List<AppTab> tabs;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final chrome = tokens.chrome;
    final safe = MediaQuery.paddingOf(context).bottom;
    final middle = tabs.length ~/ 2;
    return MediaQuery.withNoTextScaling(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.space.lg,
          tokens.space.sm,
          tokens.space.lg,
          math.max(safe - tokens.space.sm, tokens.space.md),
        ),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: chrome.bar,
            shape: StadiumBorder(
              side: BorderSide(
                color: chrome.barBorder,
                width: context.style.borderWidth,
              ),
            ),
            shadows: tokens.tabBarShadow,
          ),
          child: Container(
            height: tokens.tabBarHeight,
            padding: EdgeInsets.symmetric(horizontal: tokens.space.sm),
            child: Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  if (i == middle)
                    _Raised(
                      tab: tabs[i],
                      selected: i == selected,
                      onTap: () => onSelect(i),
                    )
                  else
                    Expanded(
                      child: _Side(
                        tab: tabs[i],
                        selected: i == selected,
                        onTap: () => onSelect(i),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({required this.tab, required this.selected, required this.onTap});
  final AppTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = selected ? tokens.chrome.active : tokens.chrome.idle;
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? tab.selectedIcon : tab.icon,
              size: tokens.iconMd,
              color: color,
            ),
            SizedBox(height: tokens.space.xs),
            Text(
              tab.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w600 : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Raised extends StatelessWidget {
  const _Raised({
    required this.tab,
    required this.selected,
    required this.onTap,
  });
  final AppTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      width: tokens.tabCenterSlot,
      child: Center(
        child: Semantics(
          button: true,
          selected: selected,
          label: tab.label,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: onTap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: tokens.signalFill,
                boxShadow: tokens.tabCenterShadow,
              ),
              child: SizedBox.square(
                dimension: tokens.tabCenter,
                child: Icon(
                  selected ? tab.selectedIcon : tab.icon,
                  size: tokens.iconMd,
                  color: tokens.chrome.onSignal,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Last sliver of a tab screen: room for the floating [AppTabBar].
class AppBottomInset extends StatelessWidget {
  const AppBottomInset({super.key});

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: SizedBox(
      height: MediaQuery.paddingOf(context).bottom + context.tokens.space.lg,
    ),
  );
}
