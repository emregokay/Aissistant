import 'package:planlayici/core/utils/life_area.dart';
import 'package:planlayici/features/panel/domain/entities/today_goals.dart';

export 'package:planlayici/features/panel/domain/entities/today_goals.dart';

/// `time_block.status` (contracts.md).
enum BlockStatus { planned, doneAsPlanned, doneOther, skipped }

/// Double-progression advice for one exercise (APP_BRIEF §2).
enum LiftAdvice { first, increase, same }

/// One card in a Bugün stack.
sealed class TodayItem {
  const TodayItem(this.area);
  final LifeArea area;
}

/// A time block of today. [start]/[end] are `HH:MM`.
final class BlockItem extends TodayItem {
  const BlockItem({
    required this.id,
    required LifeArea area,
    required this.start,
    required this.end,
    required this.title,
    required this.status,
    this.doneTitle,
    this.projectName,
  }) : super(area);
  final String id;
  final String start;
  final String end;
  final String title;
  final BlockStatus status;
  final String? doneTitle;
  final String? projectName;

  bool get isOpen => status == BlockStatus.planned;
}

/// An open task due today ([overdueDays] 0) or earlier.
final class TaskItem extends TodayItem {
  const TaskItem({
    required this.id,
    required LifeArea area,
    required this.title,
    required this.overdueDays,
  }) : super(area);
  final String id;
  final String title;
  final int overdueDays;

  bool get isOverdue => overdueDays > 0;
}

/// The next course deadline (`kind` is the wire value).
final class DeadlineItem extends TodayItem {
  const DeadlineItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.daysLeft,
  }) : super(LifeArea.course);
  final String id;
  final String kind;
  final String title;
  final int daysLeft;
}

/// Spor summary: this week's gym days and the next (or today's) workout.
final class WorkoutItem extends TodayItem {
  const WorkoutItem({
    required this.day,
    required this.weekDays,
    required this.weekTarget,
    required this.doneToday,
  }) : super(LifeArea.gym);

  /// `a` · `b` · `c`.
  final String day;
  final int weekDays;
  final int weekTarget;
  final bool doneToday;
}

/// One exercise of the next workout with today's target.
final class ExerciseItem extends TodayItem {
  const ExerciseItem({
    required this.name,
    required this.sets,
    required this.repMin,
    required this.repMax,
    required this.advice,
    this.targetKg,
  }) : super(LifeArea.gym);
  final String name;
  final int sets;
  final int repMin;
  final int repMax;
  final LiftAdvice advice;
  final double? targetKg;
}

/// Beslenme summary: today's totals against the targets.
final class NutritionItem extends TodayItem {
  const NutritionItem({
    required this.proteinG,
    required this.proteinTarget,
    required this.kcal,
    required this.kcalTarget,
    required this.meals,
  }) : super(LifeArea.nutrition);
  final double proteinG;
  final double proteinTarget;
  final int kcal;
  final int kcalTarget;
  final int meals;
}

/// A meal logged today (`meal` is the wire value).
final class MealItem extends TodayItem {
  const MealItem({
    required this.id,
    required this.meal,
    required this.text,
    this.proteinG,
    this.kcal,
  }) : super(LifeArea.nutrition);
  final String id;
  final String meal;
  final String text;
  final double? proteinG;
  final int? kcal;
}

/// One area's cards, most actionable first.
final class AreaStack {
  const AreaStack({required this.area, required this.items});
  final LifeArea area;
  final List<TodayItem> items;

  int get overdue =>
      items.whereType<TaskItem>().where((t) => t.isOverdue).length;

  /// Cards that still ask for something (open blocks, tasks, deadlines).
  int get open => items.where((i) {
    return switch (i) {
      BlockItem(:final isOpen) => isOpen,
      TaskItem() || DeadlineItem() => true,
      _ => false,
    };
  }).length;
}

/// Everything Bugün shows, read from the local store.
final class TodayBoard {
  const TodayBoard({
    required this.day,
    required this.blocks,
    required this.stacks,
    required this.goals,
  });

  /// Local midnight of the day this board was read for.
  final DateTime day;

  /// Today's blocks in time order (all areas), for the Sıradaki card.
  final List<BlockItem> blocks;
  final List<AreaStack> stacks;

  /// The goal charts (this week's plan, gym, nutrition, weight).
  final TodayGoals goals;

  /// The block running at [hhmm] or the next planned one; null when none
  /// is left.
  BlockItem? nextAt(String hhmm) {
    for (final b in blocks) {
      if (b.isOpen && b.end.compareTo(hhmm) > 0) return b;
    }
    return null;
  }

  int get blocksDone =>
      blocks.where((b) => b.status == BlockStatus.doneAsPlanned).length;
}
