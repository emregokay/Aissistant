import 'dart:async';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/utils/life_area.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/domain/repositories/panel_repository.dart';
import 'package:planlayici/features/panel/presentation/bloc/panel_cubit.dart';

class _FakeRepo implements PanelRepository {
  final boards = StreamController<TodayBoard>.broadcast();
  final watched = <DateTime>[];
  final statuses = <(String, BlockStatus)>[];
  Result<void> next = const Ok(null);

  @override
  Stream<TodayBoard> watchBoard(DateTime day) {
    watched.add(day);
    return boards.stream;
  }

  @override
  Future<Result<void>> setBlockStatus(String id, BlockStatus status) async {
    statuses.add((id, status));
    return next;
  }

  @override
  Future<Result<void>> setTaskDone(String id, {required bool done}) async =>
      next;

  final weights = <double>[];

  @override
  Future<Result<void>> logWeight(double kg) async {
    weights.add(kg);
    return next;
  }

  @override
  Future<Result<void>> refresh() async => next;
}

TodayBoard _board(DateTime day) => TodayBoard(
  day: day,
  blocks: const [],
  stacks: const [AreaStack(area: LifeArea.work, items: [])],
  goals: TodayGoals(
    plan: const PlanGoal(days: [], okByArea: []),
    gym: const GymGoal(week: [], target: 3, next: 'a', doneToday: false),
    nutrition: NutritionGoal(
      days: [NutritionDay(date: day, proteinG: 0, kcal: 0)],
      proteinTarget: 140,
      kcalTarget: 2400,
    ),
    weight: const WeightGoal(points: []),
  ),
);

void main() {
  late _FakeRepo repo;
  setUp(() => repo = _FakeRepo());

  test('streams the board and toggles one stack at a time', () async {
    final cubit = PanelCubit(repo)..start();
    repo.boards.add(_board(DateTime(2026, 12, 16)));
    await pumpEventQueue();
    expect(cubit.state.board, isNotNull);

    cubit.toggle(LifeArea.work);
    expect(cubit.state.openArea, LifeArea.work);
    cubit.toggle(LifeArea.gym);
    expect(cubit.state.openArea, LifeArea.gym);
    cubit.toggle(LifeArea.gym);
    expect(cubit.state.openArea, isNull);
    await cubit.close();
  });

  test('ok and undo write the block status', () async {
    final cubit = PanelCubit(repo);
    expect(await cubit.markOk('b1'), isTrue);
    expect(await cubit.undoOk('b1'), isTrue);
    expect(repo.statuses, [
      ('b1', BlockStatus.doneAsPlanned),
      ('b1', BlockStatus.planned),
    ]);
    await cubit.close();
  });

  test('logWeight writes through the repository', () async {
    final cubit = PanelCubit(repo);
    expect(await cubit.logWeight(78.4), isTrue);
    expect(repo.weights, [78.4]);
    await cubit.close();
  });

  test('a failed write keeps the board and surfaces the failure', () async {
    final cubit = PanelCubit(repo)..start();
    repo.boards.add(_board(DateTime(2026, 12, 16)));
    await pumpEventQueue();
    repo.next = const Err(NotFoundFailure());

    expect(await cubit.markOk('gone'), isFalse);
    expect(cubit.state.failure, isA<NotFoundFailure>());
    expect(cubit.state.board, isNotNull);
    await cubit.close();
  });

  test('the ticker re-subscribes when the day rolls over', () {
    fakeAsync((async) {
      final start = DateTime(2026, 12, 16, 23, 59, 50);
      final c = Clock(() => start.add(async.elapsed));
      withClock(c, () {
        final cubit = PanelCubit(repo)
          ..start()
          ..toggle(LifeArea.work);
        async.elapse(PanelCubit.tick);
        expect(repo.watched, hasLength(2));
        expect(repo.watched.last.day, 17);
        expect(cubit.state.openArea, isNull);
        unawaited(cubit.close());
      });
      async.flushMicrotasks();
    });
  });
}
