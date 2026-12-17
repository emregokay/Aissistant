import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/app_motion.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/formatters.dart';
import 'package:planlayici/core/utils/life_area.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/presentation/models/today_labels.dart';
import 'package:planlayici/features/panel/presentation/widgets/today_item_row.dart';

/// Alanlar: one glass card with a row per life area (soft icon, name,
/// summary, value, thin progress). Tapping a row lists that area's items
/// under it, one under another; one area is open at a time.
class AreasCard extends StatelessWidget {
  const AreasCard({
    required this.stacks,
    required this.openArea,
    required this.onToggle,
    required this.actions,
    super.key,
  });

  final List<AreaStack> stacks;
  final LifeArea? openArea;
  final ValueChanged<LifeArea> onToggle;
  final TodayActions actions;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final inset = tokens.cardInsets.left;
    return AppCard(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.space.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < stacks.length; i++) ...[
              if (i > 0)
                Divider(
                  indent: inset + tokens.iconCircle + tokens.space.md,
                  endIndent: inset,
                ),
              _AreaRow(
                key: ValueKey(stacks[i].area),
                stack: stacks[i],
                open: openArea == stacks[i].area,
                onToggle: () => onToggle(stacks[i].area),
                actions: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AreaRow extends StatelessWidget {
  const _AreaRow({
    required this.stack,
    required this.open,
    required this.onToggle,
    required this.actions,
    super.key,
  });

  final AreaStack stack;
  final bool open;
  final VoidCallback onToggle;
  final TodayActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final text = context.text;
    final muted = context.colors.onSurfaceVariant;
    final inset = tokens.cardInsets.left;
    final empty = stack.items.isEmpty;
    final name = l10n.area(stack.area);
    final s = _summary(context);
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.2;
    final header = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: inset,
        vertical: tokens.space.md,
      ),
      child: Row(
        children: [
          AppAreaIcon(area: stack.area),
          SizedBox(width: tokens.space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(name, style: text.titleSmall)),
                    if (s.value != null) ...[
                      SizedBox(width: tokens.space.sm),
                      Text.rich(
                        s.value!,
                        style: text.titleMedium?.merge(AppTypography.tabular),
                      ),
                    ],
                    if (!empty) ...[
                      SizedBox(width: tokens.space.xs),
                      AnimatedRotation(
                        turns: open ? 0.5 : 0,
                        duration: AppMotion.of(context, AppMotion.expand),
                        curve: AppMotion.easeOut,
                        child: Icon(
                          LucideIcons500.chevronDown,
                          size: tokens.iconSm,
                          color: muted,
                        ),
                      ),
                    ],
                  ],
                ),
                SizedBox(height: tokens.space.xs / 2),
                Text.rich(
                  s.subtitle,
                  maxLines: large ? 3 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: muted),
                ),
                if (s.progress != null) ...[
                  SizedBox(height: tokens.space.sm + tokens.space.xs / 2),
                  AppProgressBar(value: s.progress!, area: stack.area),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Semantics(
            button: !empty,
            expanded: empty ? null : open,
            hint: empty
                ? null
                : open
                ? l10n.panelCloseStack(name)
                : l10n.panelOpenStack(name),
            child: InkWell(
              onTap: empty
                  ? null
                  : () {
                      unawaited(HapticFeedback.selectionClick());
                      onToggle();
                    },
              child: header,
            ),
          ),
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.expand),
          curve: AppMotion.easeOut,
          alignment: Alignment.topCenter,
          child: open && !empty
              ? Padding(
                  padding: EdgeInsetsDirectional.only(
                    start:
                        inset + (tokens.iconCircle - tokens.minTapTarget) / 2,
                    end: inset,
                    bottom: tokens.space.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < stack.items.length; i++)
                        _Rise(
                          index: i,
                          child: TodayItemRow(
                            item: stack.items[i],
                            actions: actions,
                          ),
                        ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  /// The row's value (bold, unit muted), its one-line summary and its
  /// progress (null = no bar).
  ({InlineSpan? value, InlineSpan subtitle, double? progress}) _summary(
    BuildContext context,
  ) {
    final l10n = context.l10n;
    final unit = context.text.labelMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    if (stack.items.isEmpty) {
      return (
        value: null,
        subtitle: TextSpan(text: l10n.panelAreaEmpty),
        progress: null,
      );
    }
    switch (stack.area) {
      case LifeArea.gym:
        final w = stack.items.whereType<WorkoutItem>().first;
        final day = w.day.toUpperCase();
        return (
          value: TextSpan(
            children: [
              TextSpan(text: '${w.weekDays}'),
              TextSpan(
                text: ' / ${w.weekTarget} ${l10n.panelDayUnit}',
                style: unit,
              ),
            ],
          ),
          subtitle: TextSpan(
            text: w.doneToday
                ? l10n.panelWorkoutDone(day)
                : l10n.panelWorkoutNext(day),
          ),
          progress: w.weekTarget == 0 ? null : w.weekDays / w.weekTarget,
        );
      case LifeArea.nutrition:
        final n = stack.items.whereType<NutritionItem>().first;
        return (
          value: TextSpan(
            children: [
              TextSpan(text: AppFormat.number(n.proteinG)),
              TextSpan(
                text:
                    ' / ${l10n.panelGrams(AppFormat.number(n.proteinTarget))}',
                style: unit,
              ),
            ],
          ),
          subtitle: TextSpan(
            text:
                '${l10n.panelProteinLabel} · '
                '${l10n.panelKcal(AppFormat.number(n.kcal))} · '
                '${l10n.panelMeals(n.meals)}',
          ),
          progress: n.proteinTarget == 0 ? null : n.proteinG / n.proteinTarget,
        );
      case LifeArea.work || LifeArea.course || LifeArea.personal:
        final blocks = stack.items.whereType<BlockItem>().toList();
        final done = blocks.where((b) => !b.isOpen).length;
        // Today's share of the area that is behind you: finished blocks
        // against finished + still open (blocks, tasks, deadlines).
        final total = done + stack.open;
        final overdue = stack.overdue;
        return (
          value: stack.open == 0
              ? null
              : TextSpan(
                  children: [
                    TextSpan(text: '${stack.open}'),
                    TextSpan(text: ' ${l10n.panelOpen}', style: unit),
                  ],
                ),
          subtitle: TextSpan(
            children: [
              if (overdue > 0) ...[
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      end: context.tokens.space.xs,
                    ),
                    child: Icon(
                      LucideIcons500.circleAlert,
                      size: context.tokens.iconSm - 2,
                      color: context.colors.error,
                    ),
                  ),
                ),
                TextSpan(
                  text: l10n.panelOverdueCount(overdue),
                  style: TextStyle(
                    color: context.colors.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const TextSpan(text: ' · '),
              ],
              TextSpan(text: _top(context, blocks, done)),
            ],
          ),
          progress: total == 0 ? null : done / total,
        );
    }
  }

  /// The most actionable item in a few words.
  String _top(BuildContext context, List<BlockItem> blocks, int done) {
    final l10n = context.l10n;
    for (final i in stack.items) {
      switch (i) {
        case BlockItem(:final isOpen, :final start, :final title) when isOpen:
          return '$start · $title';
        case TaskItem(:final title):
          return title;
        case DeadlineItem(:final title, :final daysLeft):
          final left = daysLeft == 0
              ? l10n.panelToday
              : l10n.panelDaysLeft(daysLeft);
          return '$title · $left';
        default:
      }
    }
    return l10n.panelDayProgress(done, blocks.length);
  }
}

/// An item rising into place as an area opens, later the deeper it sits.
class _Rise extends StatelessWidget {
  const _Rise({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final lift = context.tokens.space.md;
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
          offset: Offset(0, (1 - t) * lift),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
