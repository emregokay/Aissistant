import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_motion.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/widgets/app_glyph.dart';

/// One destination of [AppTabBar]: line glyph when idle, duotone when
/// selected; [label] is for VoiceOver only.
class AppTab {
  const AppTab({required this.glyph, required this.label});
  final AppGlyph glyph;
  final String label;
}

/// The floating tab bar: a white glass pill (graphite in dark), the app's
/// own glyphs only; the selected destination sits in a filled ink circle
/// and its glyph turns duotone with a small pop.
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
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return MediaQuery.withNoTextScaling(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: math.max(safeBottom - tokens.space.sm, tokens.space.md),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: chrome.bar,
                shape: StadiumBorder(side: BorderSide(color: chrome.barEdge)),
                shadows: tokens.tabBarShadow,
              ),
              child: Padding(
                padding: EdgeInsets.all(tokens.space.sm),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.space.xs,
                        ),
                        child: _Item(
                          tab: tabs[i],
                          selected: i == selected,
                          onTap: () {
                            unawaited(HapticFeedback.selectionClick());
                            onSelect(i);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.tab, required this.selected, required this.onTap});
  final AppTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final chrome = tokens.chrome;
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        customBorder: const CircleBorder(),
        radius: tokens.tabItem / 2,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.dim),
          curve: AppMotion.easeOut,
          width: tokens.tabItem,
          height: tokens.tabItem,
          decoration: BoxDecoration(
            color: selected
                ? chrome.selected
                : chrome.selected.withValues(alpha: 0),
            shape: BoxShape.circle,
          ),
          child: IconTheme(
            data: IconThemeData(
              size: tokens.iconMd,
              color: selected ? chrome.onSelected : chrome.idle,
            ),
            child: AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.dim),
              switchInCurve: AppMotion.easeOut,
              transitionBuilder: (child, t) => FadeTransition(
                opacity: t,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.7, end: 1).animate(t),
                  child: child,
                ),
              ),
              child: AppGlyphIcon(
                tab.glyph,
                key: ValueKey(selected),
                duotone: selected,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The last sliver of a tab screen: room for the floating tab bar.
class AppBottomInset extends StatelessWidget {
  const AppBottomInset({super.key});

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: SizedBox(
      height: MediaQuery.paddingOf(context).bottom + context.tokens.space.lg,
    ),
  );
}
