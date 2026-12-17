import 'package:planlayici/core/utils/life_area.dart';

/// One day of this week's plan.
final class PlanDay {
  const PlanDay({required this.date, required this.planned, required this.ok});

  /// Local midnight.
  final DateTime date;

  /// Every block of the day, whatever its status.
  final int planned;

  /// Blocks marked "ok" (done as planned).
  final int ok;
}

/// This week's blocks against the plan, Monday first (7 days).
final class PlanGoal {
  const PlanGoal({required this.days, required this.okByArea});
  final List<PlanDay> days;

  /// Ok blocks per area in [LifeArea] order; areas with none are left out.
  final List<(LifeArea, int)> okByArea;

  int get planned => days.fold(0, (t, d) => t + d.planned);
  int get ok => days.fold(0, (t, d) => t + d.ok);
}

/// This week's gym days against the weekly target, Monday first (7 days).
final class GymGoal {
  const GymGoal({
    required this.week,
    required this.target,
    required this.next,
    required this.doneToday,
  });

  /// True on a day with at least one logged set.
  final List<bool> week;
  final int target;

  /// The next (or today's) workout: `a` · `b` · `c`.
  final String next;
  final bool doneToday;

  int get days => week.where((d) => d).length;
}

/// One day's nutrition totals.
final class NutritionDay {
  const NutritionDay({
    required this.date,
    required this.proteinG,
    required this.kcal,
  });
  final DateTime date;
  final double proteinG;
  final int kcal;
}

/// The last seven days of nutrition, oldest first; the last one is today.
final class NutritionGoal {
  const NutritionGoal({
    required this.days,
    required this.proteinTarget,
    required this.kcalTarget,
  });
  final List<NutritionDay> days;
  final double proteinTarget;
  final int kcalTarget;

  NutritionDay get today => days.last;
}

/// One body-weight reading.
final class WeightPoint {
  const WeightPoint({required this.date, required this.kg});
  final DateTime date;
  final double kg;
}

/// Body-weight readings of the last [WeightGoal.windowDays] days, oldest
/// first.
final class WeightGoal {
  const WeightGoal({required this.points});
  static const windowDays = 90;
  final List<WeightPoint> points;

  WeightPoint? get latest => points.isEmpty ? null : points.last;

  /// Latest minus the first reading of the window; null under two readings.
  double? get change =>
      points.length < 2 ? null : points.last.kg - points.first.kg;
}

/// The goal charts under Sıradaki, each its own card.
final class TodayGoals {
  const TodayGoals({
    required this.plan,
    required this.gym,
    required this.nutrition,
    required this.weight,
  });
  final PlanGoal plan;
  final GymGoal gym;
  final NutritionGoal nutrition;
  final WeightGoal weight;
}
