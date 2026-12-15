import 'package:flutter_test/flutter_test.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/utils/life_area.dart';
import 'package:planlayici/features/panel/data/mappers/today_board_mapper.dart';
import 'package:planlayici/features/panel/data/sources/panel_local_source.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';

final _t = DateTime.utc(2026, 12, 15);
final _day = DateTime(2026, 12, 16); // Wednesday

TimeBlockRow _block(
  String id,
  String start,
  String end,
  String cat, {
  String status = 'planned',
}) => TimeBlockRow(
  id: id,
  version: 1,
  createdAt: _t,
  updatedAt: _t,
  syncStatus: SyncStatus.synced,
  date: '2026-12-16',
  start: start,
  end: end,
  category: cat,
  title: id,
  status: status,
);

TaskRow _task(String id, String area, String due) => TaskRow(
  id: id,
  version: 1,
  createdAt: _t,
  updatedAt: _t,
  syncStatus: SyncStatus.synced,
  title: id,
  area: area,
  priority: 'medium',
  dueDate: due,
  status: 'todo',
);

WorkoutSetRow _set(String ex, String date, String day, int reps, double kg) =>
    WorkoutSetRow(
      id: '$ex$date',
      version: 1,
      createdAt: _t,
      updatedAt: _t,
      syncStatus: SyncStatus.synced,
      date: date,
      day: day,
      exerciseId: ex,
      sets: 3,
      reps: reps,
      loadKg: kg,
    );

ProgramItemRow _prog(String ex, String day, int pos, {double? start}) =>
    ProgramItemRow(
      id: 'p$ex',
      version: 1,
      createdAt: _t,
      updatedAt: _t,
      syncStatus: SyncStatus.synced,
      day: day,
      position: pos,
      exerciseId: ex,
      sets: 3,
      repMin: 8,
      repMax: 10,
      startLoadKg: start,
    );

MealRow _meal(String id, double p, int kcal) => MealRow(
  id: id,
  version: 1,
  createdAt: _t,
  updatedAt: _t,
  syncStatus: SyncStatus.synced,
  date: '2026-12-16',
  meal: 'lunch',
  mealText: id,
  proteinG: p,
  kcal: kcal,
);

TodaySnapshot _snap({
  List<TimeBlockRow> blocks = const [],
  List<TaskRow> tasks = const [],
  List<MealRow> meals = const [],
  Set<String> weekDates = const {},
  List<WorkoutSetRow> lastDays = const [],
  List<ProgramItemRow> program = const [],
  Map<String, WorkoutSetRow> lastSets = const {},
}) => TodaySnapshot(
  blocks: blocks,
  projectNames: const {},
  dueTasks: tasks,
  deadlines: const [],
  meals: meals,
  weekSetDates: weekDates,
  lastDays: lastDays,
  program: program,
  exerciseNames: const {'sq': 'Squat', 'rdl': 'RDL', 'row': 'Row'},
  lastSets: lastSets,
);

void main() {
  test('each area is its own stack; rest folds into personal', () {
    final board = buildTodayBoard(
      _snap(
        blocks: [
          _block('w1', '09:00', '10:00', 'work'),
          _block('c1', '11:00', '12:00', 'course'),
          _block('r1', '21:00', '22:00', 'rest'),
        ],
        tasks: [_task('m1', 'meeting', '2026-12-16')],
      ),
      day: _day,
    );
    final byArea = {for (final s in board.stacks) s.area: s};
    expect(byArea.keys, [
      LifeArea.work,
      LifeArea.course,
      LifeArea.gym,
      LifeArea.nutrition,
      LifeArea.personal,
    ]);
    for (final s in board.stacks) {
      expect(s.items.every((i) => i.area == s.area), isTrue);
    }
    expect(byArea[LifeArea.work]!.items, hasLength(2)); // block + meeting
    expect(byArea[LifeArea.personal]!.items.single, isA<BlockItem>());
  });

  test('personal is hidden when it has nothing', () {
    final board = buildTodayBoard(_snap(), day: _day);
    expect(board.stacks.map((s) => s.area), isNot(contains(LifeArea.personal)));
  });

  test('overdue tasks lead their stack, most overdue first', () {
    final board = buildTodayBoard(
      _snap(
        blocks: [_block('b', '09:00', '10:00', 'work')],
        tasks: [
          _task('today', 'work', '2026-12-16'),
          _task('late1', 'work', '2026-12-15'),
          _task('late3', 'work', '2026-12-13'),
        ],
      ),
      day: _day,
    );
    final work = board.stacks.first;
    expect(work.overdue, 2);
    expect(
      work.items.map(
        (i) => switch (i) {
          TaskItem(:final id) => id,
          BlockItem(:final id) => id,
          _ => '?',
        },
      ),
      ['late3', 'late1', 'b', 'today'],
    );
    expect((work.items.first as TaskItem).overdueDays, 3);
  });

  test('nextAt: the running block, else the next planned one', () {
    final board = buildTodayBoard(
      _snap(
        blocks: [
          _block('done', '08:00', '09:00', 'work', status: 'done_as_planned'),
          _block('a', '09:00', '10:30', 'work'),
          _block('b', '14:00', '15:00', 'course'),
        ],
      ),
      day: _day,
    );
    expect(board.nextAt('07:00')?.id, 'a');
    expect(board.nextAt('10:00')?.id, 'a');
    expect(board.nextAt('10:30')?.id, 'b');
    expect(board.nextAt('15:00'), isNull);
    expect(board.blocksDone, 1);
  });

  test('workout: next day follows the last a/b/c; week counts dates', () {
    final board = buildTodayBoard(
      _snap(
        weekDates: {'2026-12-14'},
        lastDays: [_set('sq', '2026-12-14', 'a', 8, 60)],
        program: [_prog('rdl', 'b', 0), _prog('sq', 'a', 0)],
      ),
      day: _day,
    );
    final gym = board.stacks.firstWhere((s) => s.area == LifeArea.gym);
    final w = gym.items.first as WorkoutItem;
    expect((w.day, w.weekDays, w.weekTarget, w.doneToday), ('b', 1, 3, false));
    expect(gym.items.whereType<ExerciseItem>().single.name, 'RDL');
  });

  test('double progression: first, increase at the top of the range, same', () {
    final board = buildTodayBoard(
      _snap(
        program: [
          _prog('sq', 'a', 0, start: 40),
          _prog('rdl', 'a', 1),
          _prog('row', 'a', 2),
        ],
        lastSets: {
          'rdl': _set('rdl', '2026-12-10', 'b', 10, 60),
          'row': _set('row', '2026-12-10', 'b', 9, 50),
        },
      ),
      day: _day,
    );
    final ex = board.stacks
        .firstWhere((s) => s.area == LifeArea.gym)
        .items
        .whereType<ExerciseItem>()
        .toList();
    expect(ex.map((e) => (e.advice, e.targetKg)), [
      (LiftAdvice.first, 40.0),
      (LiftAdvice.increase, 62.5),
      (LiftAdvice.same, 50.0),
    ]);
  });

  test('nutrition sums today against the targets', () {
    final board = buildTodayBoard(
      _snap(meals: [_meal('a', 28, 540), _meal('b', 46.5, 680)]),
      day: _day,
    );
    final n =
        board.stacks.firstWhere((s) => s.area == LifeArea.nutrition).items.first
            as NutritionItem;
    expect((n.proteinG, n.kcal, n.meals), (74.5, 1220, 2));
    expect((n.proteinTarget, n.kcalTarget), (140.0, 2400));
  });

  test('weekStartOf is the Monday', () {
    expect(weekStartOf(_day), DateTime(2026, 12, 14));
    expect(weekStartOf(DateTime(2026, 12, 14)), DateTime(2026, 12, 14));
  });
}
