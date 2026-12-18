import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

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

/// The floating tab bar: a frosted glass pill (graphite in dark) with the
/// app's own glyphs in a quiet grey. The selected destination sits in a
/// lens of faint Altek vermilion with a soft bloom; the lens slides to a new
/// destination, its leading edge first, so it stretches and settles. The
/// selected glyph turns vermilion duotone with a small pop and wiggles once
/// (no slide or wiggle under reduced motion).
class AppTabBar extends StatefulWidget {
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
  State<AppTabBar> createState() => _AppTabBarState();
}

class _AppTabBarState extends State<AppTabBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: AppMotion.slide,
    value: 1,
  );

  /// The lens's edges in slots, where the current slide started.
  late double _fromLeft = widget.selected.toDouble();
  late double _fromRight = _fromLeft + 1;

  @override
  void didUpdateWidget(AppTabBar old) {
    super.didUpdateWidget(old);
    if (widget.selected == old.selected) return;
    final (left, right) = _edges(old.selected);
    _fromLeft = left;
    _fromRight = right;
    if (MediaQuery.disableAnimationsOf(context)) {
      _slide.value = 1;
    } else {
      _slide.forward(from: 0);
    }
  }

  /// The lens's edges now, sliding toward slot [target]: the edge on the
  /// side it travels to leads, the other trails, so it stretches.
  (double, double) _edges(int target) {
    final to = target.toDouble();
    final t = _slide.value;
    final lead = Curves.easeOutCubic.transform(t);
    final trail = Curves.easeInOutCubic.transform(t);
    final right = to >= _fromLeft;
    return (
      lerpDouble(_fromLeft, to, right ? trail : lead)!,
      lerpDouble(_fromRight, to + 1, right ? lead : trail)!,
    );
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final chrome = tokens.chrome;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final slot = tokens.tabSlot;
    final blur = tokens.tabBarBlur;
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
                shape: const StadiumBorder(),
                shadows: tokens.tabBarShadow,
              ),
              child: ClipPath(
                clipper: const ShapeBorderClipper(shape: StadiumBorder()),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: chrome.bar,
                      shape: StadiumBorder(
                        side: BorderSide(color: chrome.barEdge),
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(tokens.space.sm),
                      child: SizedBox(
                        width: slot * widget.tabs.length,
                        height: tokens.tabItem,
                        child: Stack(
                          children: [
                            AnimatedBuilder(
                              animation: _slide,
                              builder: (context, _) {
                                final (left, right) = _edges(widget.selected);
                                return Positioned(
                                  left: left * slot,
                                  width: (right - left) * slot,
                                  top: 0,
                                  bottom: 0,
                                  child: DecoratedBox(
                                    decoration: ShapeDecoration(
                                      color: chrome.selected,
                                      shape: const StadiumBorder(),
                                      shadows: tokens.tabLensGlow,
                                    ),
                                  ),
                                );
                              },
                            ),
                            Row(
                              children: [
                                for (var i = 0; i < widget.tabs.length; i++)
                                  _Item(
                                    tab: widget.tabs[i],
                                    selected: i == widget.selected,
                                    onTap: () {
                                      unawaited(
                                        HapticFeedback.selectionClick(),
                                      );
                                      widget.onSelect(i);
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Item extends StatefulWidget {
  const _Item({required this.tab, required this.selected, required this.onTap});
  final AppTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Item> createState() => _ItemState();
}

class _ItemState extends State<_Item> with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: AppMotion.shake,
  );

  /// A damped wiggle in turns: left, right, smaller each swing, rest.
  late final Animation<double> _turns = TweenSequence<double>([
    for (final (a, b) in const [
      (0.0, -0.04),
      (-0.04, 0.035),
      (0.035, -0.022),
      (-0.022, 0.01),
      (0.01, 0.0),
    ])
      TweenSequenceItem(
        tween: Tween(
          begin: a,
          end: b,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
  ]).animate(_shake);

  bool _pressed = false;

  @override
  void didUpdateWidget(_Item old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) {
      if (MediaQuery.disableAnimationsOf(context)) return;
      _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _press(bool down) {
    if (_pressed != down) setState(() => _pressed = down);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final chrome = tokens.chrome;
    final selected = widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.tab.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: SizedBox(
          width: tokens.tabSlot,
          height: tokens.tabItem,
          child: Center(
            child: AnimatedScale(
              scale: _pressed ? 0.86 : 1,
              duration: AppMotion.of(context, AppMotion.press),
              curve: AppMotion.easeOut,
              child: RotationTransition(
                turns: _turns,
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
                  child: IconTheme(
                    key: ValueKey(selected),
                    data: IconThemeData(
                      size: tokens.iconMd,
                      color: selected ? chrome.onSelected : chrome.idle,
                    ),
                    child: AppGlyphIcon(widget.tab.glyph, duotone: selected),
                  ),
                ),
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
