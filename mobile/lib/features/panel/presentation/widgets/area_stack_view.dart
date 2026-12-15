import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/app_motion.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/formatters.dart';
import 'package:planlayici/core/utils/life_area.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/presentation/models/today_labels.dart';
import 'package:planlayici/features/panel/presentation/widgets/today_item_row.dart';

/// One area's stack. Collapsed: the top card with the tucked cards showing
/// as plate edges in the area colour. Open: every card one under another.
class AreaStackView extends StatelessWidget {
  const AreaStackView({
    required this.stack,
    required this.open,
    required this.dimmed,
    required this.onToggle,
    required this.actions,
    super.key,
  });

  final AreaStack stack;
  final bool open;

  /// Another stack is open: this one recedes.
  final bool dimmed;
  final VoidCallback onToggle;
  final TodayActions actions;

  @override
  Widget build(BuildContext context) {
    final empty = stack.items.isEmpty;
    return AnimatedOpacity(
      opacity: dimmed ? 0.45 : 1,
      duration: AppMotion.of(context, AppMotion.dim),
      child: AnimatedSize(
        duration: AppMotion.of(context, AppMotion.expand),
        curve: AppMotion.easeOut,
        alignment: Alignment.topCenter,
        child: open && !empty ? _open(context) : _collapsed(context, empty),
      ),
    );
  }

  void _tap() {
    unawaited(HapticFeedback.selectionClick());
    onToggle();
  }

  Widget _collapsed(BuildContext context, bool empty) {
    final tokens = context.tokens;
    final style = context.style;
    final color = tokens.areas.of(stack.area);
    final label = context.l10n.area(stack.area);
    final edges = empty ? 0 : (stack.items.length - 1).clamp(0, 3);
    final body = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        tokens.space.xs,
        tokens.space.md,
        tokens.space.lg,
        tokens.space.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (empty)
            _Header(stack: stack)
          else
            Row(
              children: [
                Expanded(child: _Header(stack: stack)),
                SizedBox(width: tokens.space.sm),
                Icon(
                  CupertinoIcons.chevron_down,
                  size: tokens.iconSm,
                  color: context.colors.onSurfaceVariant,
                ),
              ],
            ),
          if (empty)
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                tokens.minTapTarget + tokens.space.xs,
                tokens.space.sm,
                0,
                tokens.space.md,
              ),
              child: Text(
                context.l10n.panelAreaEmpty,
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            )
          else
            _topRow(context),
        ],
      ),
    );
    return Column(
      children: [
        Semantics(
          button: !empty,
          label: empty ? null : context.l10n.panelOpenStack(label),
          child: _Card(onTap: empty ? null : _tap, child: body),
        ),
        for (var i = 0; i < edges; i++)
          FractionallySizedBox(
            widthFactor: 1,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.stackEdgeStep * (i + 1),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color.withValues(alpha: const [1.0, 0.7, 0.45][i]),
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(style.radiusMd),
                  ),
                ),
                child: SizedBox(height: tokens.stackEdge),
              ),
            ),
          ),
      ],
    );
  }

  /// The collapsed card's one row: the most actionable item, or for Spor
  /// and Beslenme the line under their measure.
  Widget _topRow(BuildContext context) {
    final l10n = context.l10n;
    final muted = context.colors.onSurfaceVariant;
    // The header already carries the dot; keep the text column aligned.
    final dot = SizedBox(width: context.tokens.minTapTarget);
    switch (stack.area) {
      case LifeArea.gym:
        final w = stack.items.whereType<WorkoutItem>().first;
        final first = stack.items.whereType<ExerciseItem>().firstOrNull;
        return TodayRowFrame(
          leading: dot,
          title: w.doneToday
              ? l10n.panelWorkoutDone(w.day.toUpperCase())
              : l10n.panelWorkoutNext(w.day.toUpperCase()),
          detail: first == null
              ? null
              : [
                  first.name,
                  if (first.targetKg != null)
                    l10n.panelKg(AppFormat.number(first.targetKg!)),
                ].join(' · '),
          trailing: first?.advice == LiftAdvice.increase
              ? TodayTrail(l10n.panelAdviceIncrease, rising: true)
              : null,
          muted: muted,
        );
      case LifeArea.nutrition:
        final n = stack.items.whereType<NutritionItem>().first;
        final meal = stack.items.whereType<MealItem>().firstOrNull;
        return TodayRowFrame(
          leading: dot,
          title: meal?.text ?? l10n.panelNoMeals,
          detail: meal == null ? null : l10n.meal(meal.meal),
          trailing: TodayTrail(l10n.panelKcal(AppFormat.number(n.kcal))),
          muted: muted,
        );
      case LifeArea.work || LifeArea.course || LifeArea.personal:
        return TodayItemRow(item: stack.items.first, actions: actions);
    }
  }

  Widget _open(BuildContext context) {
    final tokens = context.tokens;
    final label = context.l10n.area(stack.area);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: context.l10n.panelCloseStack(label),
          child: InkWell(
            borderRadius: context.style.cardRadius,
            onTap: _tap,
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                tokens.space.xs,
                tokens.space.sm,
                tokens.space.lg,
                tokens.space.sm,
              ),
              child: Row(
                children: [
                  Expanded(child: _Header(stack: stack)),
                  SizedBox(width: tokens.space.sm),
                  Icon(
                    CupertinoIcons.chevron_up,
                    size: tokens.iconSm,
                    color: context.colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        for (var i = 0; i < stack.items.length; i++)
          Padding(
            padding: EdgeInsets.only(top: tokens.space.sm),
            child: _Rise(
              index: i,
              child: _Card(
                child: Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    tokens.space.xs,
                    tokens.space.xs,
                    tokens.space.lg,
                    tokens.space.xs,
                  ),
                  child: TodayItemRow(item: stack.items[i], actions: actions),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Dot, label (with the overdue count in coral) and the big stamped count.
class _Header extends StatelessWidget {
  const _Header({required this.stack});
  final AreaStack stack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final text = context.text;
    final muted = context.colors.onSurfaceVariant;
    final big = text.headlineSmall;
    final small = big?.copyWith(color: muted);
    final (String? sub, List<InlineSpan>? count) = switch (stack.area) {
      LifeArea.gym => () {
        final w = stack.items.whereType<WorkoutItem>().first;
        return (
          l10n.panelThisWeek,
          [
            TextSpan(text: '${w.weekDays}'),
            TextSpan(text: ' / ${w.weekTarget}', style: small),
          ],
        );
      }(),
      LifeArea.nutrition => () {
        final n = stack.items.whereType<NutritionItem>().first;
        return (
          l10n.panelProtein,
          [
            TextSpan(text: AppFormat.number(n.proteinG)),
            TextSpan(
              text: ' / ${l10n.panelGrams(AppFormat.number(n.proteinTarget))}',
              style: small,
            ),
          ],
        );
      }(),
      _ => (
        null,
        stack.items.isEmpty ? null : [TextSpan(text: '${stack.open}')],
      ),
    };
    final overdue = stack.overdue;
    return Row(
      children: [
        SizedBox(
          width: tokens.minTapTarget,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.areas.of(stack.area),
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(dimension: tokens.areaDot),
            ),
          ),
        ),
        SizedBox(width: tokens.space.xs),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: l10n.area(stack.area),
                  style: TextStyle(color: context.colors.onSurface),
                ),
                if (sub != null) TextSpan(text: ' · $sub'),
                if (overdue > 0)
                  TextSpan(
                    text: ' · ${l10n.panelOverdueCount(overdue)}',
                    style: TextStyle(color: context.colors.error),
                  ),
              ],
            ),
            style: text.labelMedium?.copyWith(color: muted),
          ),
        ),
        if (count != null) Text.rich(TextSpan(children: count), style: big),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final light = Theme.of(context).brightness == Brightness.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: style.cardRadius,
        boxShadow: light ? style.shadow3 : null,
      ),
      child: Material(
        color: style.surface2,
        borderRadius: style.cardRadius,
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? child : InkWell(onTap: onTap, child: child),
      ),
    );
  }
}

/// A card sliding into place as an opened stack lays out, later the deeper
/// it sits.
class _Rise extends StatelessWidget {
  const _Rise({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final lift = context.tokens.space.lg;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.of(
        context,
        AppMotion.expand + AppMotion.stagger * index,
      ),
      curve: AppMotion.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * -lift * (index + 1).clamp(1, 4)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
