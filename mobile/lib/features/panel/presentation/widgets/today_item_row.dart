import 'package:lucide_icons_flutter/lucide_icons_500.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/formatters.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/presentation/models/today_labels.dart';
import 'package:planlayici/features/panel/presentation/widgets/state_mark.dart';

/// The quick actions a card can run.
final class TodayActions {
  const TodayActions({
    required this.onBlockOk,
    required this.onBlockUndo,
    required this.onTaskDone,
  });
  final ValueChanged<BlockItem> onBlockOk;
  final ValueChanged<BlockItem> onBlockUndo;
  final ValueChanged<TaskItem> onTaskDone;
}

/// One item's row: leading mark (or area dot), title + detail, and the
/// right-aligned time or measure.
class TodayItemRow extends StatelessWidget {
  const TodayItemRow({required this.item, required this.actions, super.key});

  final TodayItem item;
  final TodayActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = context.colors.onSurfaceVariant;
    final (lead, title, detail, trail) = switch (item) {
      final BlockItem b => (
        _blockMark(context, b),
        b.status == BlockStatus.doneOther ? (b.doneTitle ?? b.title) : b.title,
        switch (b.status) {
          BlockStatus.doneOther => '${l10n.panelBlockOther} · ${b.title}',
          _ => b.projectName,
        },
        TodayTrail('${b.start}–${b.end}'),
      ),
      final TaskItem t => (
        StateMark(
          state: MarkState.open,
          color: context.tokens.areas.of(t.area),
          label: l10n.panelCompleteTask,
          onTap: () => actions.onTaskDone(t),
        ),
        t.title,
        null,
        TodayTrail(l10n.due(t.overdueDays), alert: t.isOverdue),
      ),
      final DeadlineItem d => (
        null,
        d.title,
        l10n.deadlineKind(d.kind),
        TodayTrail(
          d.daysLeft == 0 ? l10n.panelToday : l10n.panelDaysLeft(d.daysLeft),
        ),
      ),
      final WorkoutItem w => (
        null,
        w.doneToday
            ? l10n.panelWorkoutDone(w.day.toUpperCase())
            : l10n.panelWorkoutNext(w.day.toUpperCase()),
        '${l10n.panelThisWeek} ${w.weekDays} / ${w.weekTarget}',
        null,
      ),
      final ExerciseItem e => (
        null,
        e.name,
        '${l10n.panelSetsReps(e.sets, e.repMin, e.repMax)} · '
            '${switch (e.advice) {
              LiftAdvice.first => l10n.panelAdviceFirst,
              LiftAdvice.increase => l10n.panelAdviceIncrease,
              LiftAdvice.same => l10n.panelAdviceSame,
            }}',
        e.targetKg == null
            ? null
            : TodayTrail(
                l10n.panelKg(AppFormat.number(e.targetKg!)),
                rising: e.advice == LiftAdvice.increase,
              ),
      ),
      final NutritionItem n => (
        null,
        '${l10n.panelGrams(_of(n.proteinG, n.proteinTarget))} '
            '${l10n.panelProtein}',
        '${l10n.panelKcal(_of(n.kcal, n.kcalTarget))} · '
            '${l10n.panelMeals(n.meals)}',
        null,
      ),
      final MealItem m => (
        null,
        m.text,
        l10n.meal(m.meal),
        TodayTrail(
          [
            if (m.proteinG != null)
              l10n.panelGrams(AppFormat.number(m.proteinG!)),
            if (m.kcal != null) l10n.panelKcal(AppFormat.number(m.kcal!)),
          ].join(' · '),
        ),
      ),
    };
    final skipped =
        item is BlockItem && (item as BlockItem).status == BlockStatus.skipped;
    final done = switch (item) {
      BlockItem(:final status) => status != BlockStatus.planned,
      _ => false,
    };
    return TodayRowFrame(
      leading: lead ?? AreaDot(color: context.tokens.areas.of(item.area)),
      title: title,
      detail: detail,
      trailing: trail,
      titleStyle: skipped ? AppTypography.struck : null,
      faded: done,
      muted: muted,
    );
  }

  /// `64 / 140`.
  static String _of(num value, num target) =>
      '${AppFormat.number(value)} / ${AppFormat.number(target)}';

  Widget _blockMark(BuildContext context, BlockItem b) {
    final l10n = context.l10n;
    final color = context.tokens.areas.of(b.area);
    return switch (b.status) {
      BlockStatus.planned => StateMark(
        state: MarkState.open,
        color: color,
        label: l10n.panelOkHint,
        onTap: () => actions.onBlockOk(b),
      ),
      BlockStatus.doneAsPlanned => StateMark(
        state: MarkState.done,
        color: color,
        label: l10n.panelOkDone,
        onTap: () => actions.onBlockUndo(b),
      ),
      BlockStatus.doneOther => StateMark(
        state: MarkState.other,
        color: color,
        label: l10n.panelBlockOther,
      ),
      BlockStatus.skipped => StateMark(
        state: MarkState.skipped,
        color: color,
        label: l10n.panelBlockSkipped,
      ),
    };
  }
}

/// A right-aligned time or measure; coral when overdue, an up arrow when
/// the weight goes up.
class TodayTrail {
  const TodayTrail(this.text, {this.alert = false, this.rising = false});
  final String text;
  final bool alert;
  final bool rising;
}

/// The small dot that names an area on a row without an action.
class AreaDot extends StatelessWidget {
  const AreaDot({required this.color, super.key});
  final Color color;

  @override
  Widget build(BuildContext context) {
    final d = context.tokens.areaDot;
    return SizedBox.square(
      dimension: context.tokens.minTapTarget,
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: SizedBox.square(dimension: d),
        ),
      ),
    );
  }
}

/// Layout shared by every card row.
class TodayRowFrame extends StatelessWidget {
  const TodayRowFrame({
    required this.leading,
    required this.title,
    required this.muted,
    this.detail,
    this.trailing,
    this.titleStyle,
    this.faded = false,
    super.key,
  });

  final Widget leading;
  final String title;
  final String? detail;
  final TodayTrail? trailing;
  final TextStyle? titleStyle;
  final bool faded;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = context.text;
    final t = trailing;
    final titleColor = faded ? muted : context.colors.onSurface;
    // At large Dynamic Type the trailing value moves under the title so the
    // title keeps its width.
    // iOS XXL is ~1.24×.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.2;
    final trail = t == null || t.text.isEmpty
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (t.rising)
                Icon(
                  LucideIcons500.arrowUp,
                  size: tokens.iconSm,
                  color: context.colors.onSurface,
                ),
              Flexible(
                child: Text(
                  t.text,
                  style: text.bodySmall
                      ?.merge(AppTypography.tabular)
                      .copyWith(
                        color: t.alert ? context.colors.error : muted,
                        fontWeight: t.alert || t.rising
                            ? FontWeight.w600
                            : null,
                      ),
                ),
              ),
            ],
          );
    return Row(
      children: [
        leading,
        // Aligns the title with the area name above the list.
        SizedBox(
          width:
              tokens.space.md - (tokens.minTapTarget - tokens.iconCircle) / 2,
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.space.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: large ? 3 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium
                      ?.merge(titleStyle)
                      .copyWith(color: titleColor),
                ),
                if (detail != null && detail!.isNotEmpty) ...[
                  SizedBox(height: tokens.space.xs / 2),
                  Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: muted),
                  ),
                ],
                if (large && trail != null) ...[
                  SizedBox(height: tokens.space.xs / 2),
                  trail,
                ],
              ],
            ),
          ),
        ),
        if (!large && trail != null) ...[
          SizedBox(width: tokens.space.md),
          trail,
        ],
      ],
    );
  }
}
