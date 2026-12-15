import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/utils/date_only.dart';
import 'package:planlayici/core/utils/life_area.dart';
import 'package:planlayici/features/panel/data/sources/panel_local_source.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';

/// The owner's targets. STAND-IN(DR6): defaults from APP_BRIEF until
/// `UserSettings` is editable from the app.
final class TodayTargets {
  const TodayTargets({
    this.gymDaysPerWeek = 3,
    this.proteinG = 140,
    this.kcal = 2400,
    this.loadStepKg = 2.5,
  });
  final int gymDaysPerWeek;
  final double proteinG;
  final int kcal;
  final double loadStepKg;
}

/// Monday of [day]'s week.
DateTime weekStartOf(DateTime day) =>
    DateOnly.of(day).subtract(Duration(days: day.weekday - 1));

/// Pure: rows → board. Each area is its own stack, never mixed.
TodayBoard buildTodayBoard(
  TodaySnapshot s, {
  required DateTime day,
  TodayTargets targets = const TodayTargets(),
}) {
  final today = DateOnly.of(day);
  final blocks = [for (final r in s.blocks) _block(r, s.projectNames)];
  final tasks = [for (final r in s.dueTasks) _task(r, today)];

  List<TodayItem> actionable(LifeArea a) {
    final overdue = tasks.where((t) => t.area == a && t.isOverdue).toList()
      ..sort((x, y) => y.overdueDays.compareTo(x.overdueDays));
    final open = blocks.where((b) => b.area == a && b.isOpen);
    final dueToday = tasks.where((t) => t.area == a && !t.isOverdue);
    return [...overdue, ...open, ...dueToday];
  }

  List<BlockItem> closed(LifeArea a) =>
      blocks.where((b) => b.area == a && !b.isOpen).toList();

  final todayWire = DateOnly.toWire(today);
  final workout = _workout(s, todayWire, targets);
  final exercises = _exercises(s, workout.day, targets);
  final protein = s.meals.fold<double>(0, (t, m) => t + (m.proteinG ?? 0));
  final kcal = s.meals.fold<int>(0, (t, m) => t + (m.kcal ?? 0));

  final stacks = <AreaStack>[
    AreaStack(
      area: LifeArea.work,
      items: [...actionable(LifeArea.work), ...closed(LifeArea.work)],
    ),
    AreaStack(
      area: LifeArea.course,
      items: [
        ...actionable(LifeArea.course),
        for (final d in s.deadlines)
          DeadlineItem(
            id: d.id,
            kind: d.kind,
            title: d.title,
            daysLeft: DateOnly.fromWire(d.date).difference(today).inDays,
          ),
        ...closed(LifeArea.course),
      ],
    ),
    AreaStack(
      area: LifeArea.gym,
      items: [
        workout,
        ...actionable(LifeArea.gym),
        ...exercises,
        ...closed(LifeArea.gym),
      ],
    ),
    AreaStack(
      area: LifeArea.nutrition,
      items: [
        NutritionItem(
          proteinG: protein,
          proteinTarget: targets.proteinG,
          kcal: kcal,
          kcalTarget: targets.kcal,
          meals: s.meals.length,
        ),
        ...actionable(LifeArea.nutrition),
        for (final m in s.meals.reversed)
          MealItem(
            id: m.id,
            meal: m.meal,
            text: m.mealText,
            proteinG: m.proteinG,
            kcal: m.kcal,
          ),
      ],
    ),
    AreaStack(
      area: LifeArea.personal,
      items: [...actionable(LifeArea.personal), ...closed(LifeArea.personal)],
    ),
  ];

  return TodayBoard(
    day: today,
    blocks: blocks,
    stacks: [
      for (final st in stacks)
        if (st.area != LifeArea.personal || st.items.isNotEmpty) st,
    ],
  );
}

BlockItem _block(TimeBlockRow r, Map<String, String> projects) => BlockItem(
  id: r.id,
  area: LifeArea.fromBlockCategory(r.category),
  start: r.start,
  end: r.end,
  title: r.title,
  doneTitle: r.doneTitle,
  projectName: r.projectId == null ? null : projects[r.projectId],
  status: switch (r.status) {
    'done_as_planned' => BlockStatus.doneAsPlanned,
    'done_other' => BlockStatus.doneOther,
    'skipped' => BlockStatus.skipped,
    _ => BlockStatus.planned,
  },
);

TaskItem _task(TaskRow r, DateTime today) => TaskItem(
  id: r.id,
  area: LifeArea.fromTaskArea(r.area),
  title: r.title,
  overdueDays: today.difference(DateOnly.fromWire(r.dueDate!)).inDays,
);

WorkoutItem _workout(TodaySnapshot s, String today, TodayTargets t) {
  final last = s.lastDays.isEmpty ? null : s.lastDays.first;
  final doneToday = last != null && last.date == today;
  final day = doneToday
      ? last.day
      : switch (last?.day) {
          'a' => 'b',
          'b' => 'c',
          _ => 'a',
        };
  return WorkoutItem(
    day: day,
    weekDays: s.weekSetDates.length,
    weekTarget: t.gymDaysPerWeek,
    doneToday: doneToday,
  );
}

List<ExerciseItem> _exercises(TodaySnapshot s, String day, TodayTargets t) => [
  for (final p in s.program.where((p) => p.day == day))
    _exercise(p, s.lastSets[p.exerciseId], s.exerciseNames, t),
];

ExerciseItem _exercise(
  ProgramItemRow p,
  WorkoutSetRow? last,
  Map<String, String> names,
  TodayTargets t,
) {
  final (advice, kg) = switch (last) {
    null => (LiftAdvice.first, p.startLoadKg),
    WorkoutSetRow(:final reps, :final loadKg) when reps >= p.repMax => (
      LiftAdvice.increase,
      loadKg == null ? null : loadKg + t.loadStepKg,
    ),
    WorkoutSetRow(:final loadKg) => (LiftAdvice.same, loadKg),
  };
  return ExerciseItem(
    name: names[p.exerciseId] ?? '—',
    sets: p.sets,
    repMin: p.repMin,
    repMax: p.repMax,
    advice: advice,
    targetKg: kg,
  );
}
