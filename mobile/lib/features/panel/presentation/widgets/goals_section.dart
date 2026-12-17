import 'package:lucide_icons_flutter/lucide_icons_500.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/generated/app_localizations.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/date_only.dart';
import 'package:planlayici/core/utils/formatters.dart';
import 'package:planlayici/core/utils/life_area.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/presentation/models/today_labels.dart';

/// Hedefler: this week's plan, gym days, weight and nutrition, each its own
/// glass card. Gym and weight share a row unless the text is large.
class GoalsSection extends StatelessWidget {
  const GoalsSection({
    required this.goals,
    required this.today,
    required this.onLogWeight,
    super.key,
  });

  final TodayGoals goals;

  /// Opens today's weight entry.
  final VoidCallback onLogWeight;

  /// Local midnight of the board's day.
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final space = context.tokens.space;
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    final gym = _GymCard(goal: goals.gym, today: today, fill: !large);
    final weight = _WeightCard(
      goal: goals.weight,
      fill: !large,
      onAdd: onLogWeight,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PlanCard(goal: goals.plan, today: today),
        SizedBox(height: space.md),
        if (large) ...[
          gym,
          SizedBox(height: space.md),
          weight,
        ] else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: gym),
                SizedBox(width: space.md),
                Expanded(child: weight),
              ],
            ),
          ),
        SizedBox(height: space.md),
        _NutritionCard(goal: goals.nutrition, today: today),
      ],
    );
  }
}

/// A goal's glass card: title (and a grey note) over its chart. VoiceOver
/// reads [semantics] instead of the drawn parts.
class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.title,
    required this.semantics,
    required this.children,
    this.note,
    this.onTap,
    this.tapHint,
  });

  final String title;
  final String? note;
  final String semantics;
  final List<Widget> children;

  /// Makes the whole card a button; a "+" shows in the header.
  final VoidCallback? onTap;
  final String? tapHint;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = context.text;
    return Semantics(
      container: true,
      button: onTap != null,
      label: '$title. $semantics',
      hint: tapHint,
      child: ExcludeSemantics(
        child: AppCard(
          onTap: onTap,
          child: Padding(
            padding: tokens.cardInsets,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(title, style: text.titleSmall)),
                    if (note case final n?)
                      Text(
                        n,
                        style: text.labelMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    if (onTap != null)
                      Icon(
                        LucideIcons500.plus,
                        size: tokens.iconSm,
                        color: context.colors.onSurfaceVariant,
                      ),
                  ],
                ),
                SizedBox(height: tokens.space.lg),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `28` bold with ` / 140 g` muted.
InlineSpan _valueOf(
  BuildContext context,
  String value,
  String rest, {
  TextStyle? style,
}) => TextSpan(
  style: (style ?? context.text.titleMedium)?.merge(AppTypography.tabular),
  children: [
    TextSpan(text: value),
    TextSpan(
      text: rest,
      style: context.text.labelMedium?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  ],
);

/// `Pzt`, or `P` when large text would make the seven labels touch.
String _dayLabel(BuildContext context, DateTime d) =>
    MediaQuery.textScalerOf(context).scale(1) >= 1.3
    ? AppFormat.weekdayNarrow(d)
    : AppFormat.weekdayShort(d);

// ── Haftalık plan ───────────────────────────────────────────────────────

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.goal, required this.today});
  final PlanGoal goal;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final text = context.text;
    final muted = context.colors.onSurfaceVariant;
    final grey = text.labelMedium?.copyWith(color: muted);
    final range = AppFormat.dayRange(goal.days.first.date, goal.days.last.date);
    final summary = goal.planned == 0
        ? l10n.goalsPlanEmpty
        : l10n.panelBlocksOk(goal.planned, goal.ok);
    final days = [
      for (final d in goal.days)
        if (d.planned > 0)
          l10n.goalsPlanDay(AppFormat.weekday(d.date), d.planned, d.ok),
    ];
    return _GoalCard(
      title: l10n.goalsPlan,
      note: range,
      semantics: [range, summary, ...days].join('. '),
      children: [
        Center(
          child: AppGauge(
            segments: goal.okByArea,
            total: goal.planned,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.goalsPlanOk, style: grey),
                Text(
                  '${goal.ok}',
                  style: text.displayMedium?.merge(AppTypography.tabular),
                ),
                Text(
                  goal.planned == 0
                      ? l10n.goalsPlanEmpty
                      : l10n.goalsPlanOf(goal.planned),
                  style: grey,
                ),
              ],
            ),
          ),
        ),
        if (goal.okByArea.isNotEmpty) ...[
          SizedBox(height: tokens.space.md),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: tokens.space.lg,
            runSpacing: tokens.space.xs,
            children: [
              for (final (area, n) in goal.okByArea)
                _Key(area: area, label: '${l10n.area(area)} $n'),
            ],
          ),
        ],
        SizedBox(height: tokens.space.xl),
        AppColumnChart(
          columns: [
            for (final d in goal.days)
              AppColumn(
                label: _dayLabel(context, d.date),
                value: d.ok,
                capacity: d.planned,
                emphasized: d.date == today,
              ),
          ],
        ),
      ],
    );
  }
}

/// A small area dot and its label.
class _Key extends StatelessWidget {
  const _Key({required this.area, required this.label});
  final LifeArea area;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.areas.of(area),
            shape: BoxShape.circle,
          ),
          child: SizedBox.square(dimension: tokens.areaDot),
        ),
        SizedBox(width: tokens.space.xs + tokens.space.xs / 2),
        Text(
          label,
          style: context.text.labelMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

// ── Spor ────────────────────────────────────────────────────────────────

class _GymCard extends StatelessWidget {
  const _GymCard({required this.goal, required this.today, required this.fill});
  final GymGoal goal;
  final DateTime today;

  /// Stretched to its row's height: the week sits at the bottom.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final text = context.text;
    final muted = context.colors.onSurfaceVariant;
    final day = goal.next.toUpperCase();
    final next = goal.doneToday
        ? l10n.panelWorkoutDone(day)
        : l10n.panelWorkoutNext(day);
    final weekStart = DateOnly.addDays(today, 1 - today.weekday);
    final trained = [
      for (var i = 0; i < goal.week.length; i++)
        if (goal.week[i])
          l10n.goalsGymDay(AppFormat.weekday(DateOnly.addDays(weekStart, i))),
    ];
    return _GoalCard(
      title: l10n.goalsGym,
      semantics: [
        l10n.goalsGymWeek(goal.target, goal.days),
        ...trained,
        next,
      ].join('. '),
      children: [
        Center(
          child: AppSegmentRing(
            area: LifeArea.gym,
            done: goal.days,
            target: goal.target,
            child: Text.rich(
              _valueOf(
                context,
                '${goal.days}',
                '/${goal.target}',
                style: text.headlineSmall,
              ),
            ),
          ),
        ),
        if (fill) const Spacer(),
        SizedBox(height: tokens.space.lg),
        Row(
          children: [
            for (var i = 0; i < goal.week.length; i++)
              Expanded(
                child: _WeekDot(
                  date: DateOnly.addDays(weekStart, i),
                  trained: goal.week[i],
                  isToday: DateOnly.addDays(weekStart, i) == today,
                ),
              ),
          ],
        ),
        SizedBox(height: tokens.space.md),
        Text(
          next,
          textAlign: TextAlign.center,
          style: text.bodySmall?.copyWith(color: muted),
        ),
      ],
    );
  }
}

/// One weekday: a filled dot on a gym day, a ring for today, its letter.
class _WeekDot extends StatelessWidget {
  const _WeekDot({
    required this.date,
    required this.trained,
    required this.isToday,
  });
  final DateTime date;
  final bool trained;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final strong = tokens.areas.of(LifeArea.gym);
    final label = context.text.labelSmall;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: trained ? strong : tokens.areas.tint(LifeArea.gym),
            border: isToday && !trained
                ? Border.all(color: strong, width: tokens.chartLine)
                : null,
          ),
          child: SizedBox.square(dimension: tokens.chartDot),
        ),
        SizedBox(height: tokens.space.xs + tokens.space.xs / 2),
        Text(
          AppFormat.weekdayNarrow(date),
          style: isToday
              ? label?.copyWith(
                  color: context.colors.onSurface,
                  fontWeight: FontWeight.w700,
                )
              : label?.copyWith(
                  color: context.colors.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
        ),
      ],
    );
  }
}

// ── Kilo ────────────────────────────────────────────────────────────────

class _WeightCard extends StatelessWidget {
  const _WeightCard({
    required this.goal,
    required this.fill,
    required this.onAdd,
  });
  final WeightGoal goal;
  final bool fill;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final text = context.text;
    final muted = context.colors.onSurfaceVariant;
    final latest = goal.latest;
    final points = goal.points;
    final note = _note(l10n);
    final value = latest == null
        ? null
        : _valueOf(
            context,
            AppFormat.number(latest.kg),
            ' kg',
            style: text.headlineSmall,
          );
    final first = points.isEmpty ? null : points.first.date;
    final spanDays = first == null || latest == null
        ? 0
        : latest.date.difference(first).inDays;
    return _GoalCard(
      title: l10n.goalsWeight,
      onTap: onAdd,
      tapHint: l10n.goalsWeightAddHint,
      semantics: [
        if (latest != null) l10n.panelKg(AppFormat.number(latest.kg)),
        note,
      ].join('. '),
      children: [
        if (value != null) Text.rich(value),
        SizedBox(height: tokens.space.xs),
        Text(note, style: text.bodySmall?.copyWith(color: muted)),
        if (fill) const Spacer(),
        if (latest == null) ...[
          SizedBox(height: tokens.space.lg),
          _AddPill(label: l10n.goalsWeightAdd),
        ],
        if (points.length >= 2) ...[
          SizedBox(height: tokens.space.lg),
          AppLineChart(
            area: LifeArea.nutrition,
            values: [for (final p in points) p.kg],
            at: spanDays == 0
                ? null
                : [
                    for (final p in points)
                      p.date.difference(first!).inDays / spanDays,
                  ],
          ),
        ],
      ],
    );
  }

  String _note(AppLocalizations l10n) {
    final change = goal.change;
    if (goal.latest == null) return l10n.goalsWeightNone;
    if (change == null) return l10n.goalsWeightFirst;
    final days = goal.latest!.date.difference(goal.points.first.date).inDays;
    return l10n.goalsWeightChange(days, AppFormat.signed(change));
  }
}

/// The empty weight card's call to action (the card itself is the button).
class _AddPill extends StatelessWidget {
  const _AddPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final strong = tokens.areas.of(LifeArea.nutrition);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.areas.tint(LifeArea.nutrition),
        borderRadius: BorderRadius.circular(context.style.radiusMd),
      ),
      child: SizedBox(
        height: tokens.minTapTarget - tokens.space.xs,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(LucideIcons500.plus, size: tokens.iconSm, color: strong),
            SizedBox(width: tokens.space.xs),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelLarge?.copyWith(
                  color: strong,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Beslenme ────────────────────────────────────────────────────────────

class _NutritionCard extends StatelessWidget {
  const _NutritionCard({required this.goal, required this.today});
  final NutritionGoal goal;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final text = context.text;
    final muted = context.colors.onSurfaceVariant;
    final t = goal.today;
    final protein = AppFormat.number(t.proteinG);
    final proteinOf = l10n.panelGrams(AppFormat.number(goal.proteinTarget));
    final kcal = AppFormat.number(t.kcal);
    final kcalOf = l10n.panelKcal(AppFormat.number(goal.kcalTarget));
    final target = l10n.goalsTarget(proteinOf);
    return _GoalCard(
      title: l10n.goalsNutrition,
      semantics: [
        '${l10n.panelProteinLabel} $protein / $proteinOf',
        '${l10n.goalsKcal} $kcal / $kcalOf',
        '${l10n.goalsProteinWeek}, $target',
        for (final d in goal.days)
          l10n.goalsProteinDay(
            AppFormat.weekday(d.date),
            AppFormat.number(d.proteinG),
          ),
      ].join('. '),
      children: [
        Row(
          children: [
            AppRings(
              area: LifeArea.nutrition,
              values: [
                if (goal.proteinTarget > 0) t.proteinG / goal.proteinTarget,
                if (goal.kcalTarget > 0) t.kcal / goal.kcalTarget,
              ],
              child: IconTheme(
                data: IconThemeData(
                  size: tokens.areaGlyph,
                  color: tokens.areas.of(LifeArea.nutrition),
                ),
                child: const AppGlyphIcon(AppGlyph.nutrition, duotone: true),
              ),
            ),
            SizedBox(width: tokens.space.xl),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _RingKey(
                    index: 0,
                    label: l10n.panelProteinLabel,
                    value: _valueOf(context, protein, ' / $proteinOf'),
                  ),
                  SizedBox(height: tokens.space.md),
                  _RingKey(
                    index: 1,
                    label: l10n.goalsKcal,
                    value: _valueOf(context, kcal, ' / $kcalOf'),
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.space.xl),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: tokens.space.sm,
          children: [
            Text(
              l10n.goalsProteinWeek,
              style: text.labelMedium?.copyWith(color: muted),
            ),
            Text(target, style: text.labelMedium?.copyWith(color: muted)),
          ],
        ),
        SizedBox(height: tokens.space.md),
        AppColumnChart(
          area: LifeArea.nutrition,
          columns: [
            for (final d in goal.days)
              AppColumn(
                label: _dayLabel(context, d.date),
                value: d.proteinG,
                capacity: goal.proteinTarget,
                emphasized: d.date == today,
              ),
          ],
        ),
      ],
    );
  }
}

/// A ring's key: its colour dot, grey label, then the value.
class _RingKey extends StatelessWidget {
  const _RingKey({
    required this.index,
    required this.label,
    required this.value,
  });
  final int index;
  final String label;
  final InlineSpan value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppRings.colorOf(context, LifeArea.nutrition, index),
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(dimension: tokens.areaDot),
            ),
            SizedBox(width: tokens.space.xs + tokens.space.xs / 2),
            Text(
              label,
              style: context.text.labelMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.space.xs / 2),
        Text.rich(value),
      ],
    );
  }
}
