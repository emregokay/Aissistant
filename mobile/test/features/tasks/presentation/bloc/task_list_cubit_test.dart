import 'package:bloc_test/bloc_test.dart';
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/features/tasks/domain/entities/task.dart';
import 'package:planlayici/features/tasks/domain/entities/task_area.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';
import 'package:planlayici/features/tasks/domain/entities/task_status.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_list_cubit.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_list_state.dart';

import '../../../../fakes/fake_task_repository.dart';

Task task(
  String id, {
  TaskStatus status = TaskStatus.todo,
  TaskPriority priority = TaskPriority.medium,
  DateTime? due,
}) => Task(
  id: id,
  title: id,
  area: TaskArea.work,
  priority: priority,
  status: status,
  createdAt: DateTime.utc(2026, 12),
  updatedAt: DateTime.utc(2026, 12),
  dueDate: due,
);

void main() {
  final today = DateTime(2026, 12, 12, 10);

  group('TaskListCubit', () {
    blocTest<TaskListCubit, TaskListState>(
      'loads the live list',
      build: () => withClock(
        Clock.fixed(today),
        () => TaskListCubit(FakeTaskRepository([task('a')])),
      ),
      act: (c) => c.start(),
      expect: () => [
        isA<TaskListState>()
            .having((s) => s.status, 'status', TaskListStatus.loaded)
            .having((s) => s.tasks.length, 'tasks', 1),
      ],
    );

    test('groups by status; overdue and high priority first', () {
      final state = TaskListState(
        today: DateTime(2026, 12, 12),
        tasks: [
          task('low', priority: TaskPriority.low),
          task('high', priority: TaskPriority.high),
          task('late', due: DateTime(2026, 12, 10)),
          task('done', status: TaskStatus.done, due: DateTime(2026, 12, 2)),
          task('wait', status: TaskStatus.waiting),
        ],
      );
      final groups = state.groups;
      expect(groups.map((g) => g.$1), [
        TaskStatus.todo,
        TaskStatus.waiting,
        TaskStatus.done,
      ]);
      expect(groups.first.$2.map((t) => t.id), ['late', 'high', 'low']);
      expect(groups.last.$2.single.isOverdue(state.today), isFalse);
    });

    blocTest<TaskListCubit, TaskListState>(
      'refresh failure keeps the tasks and raises a one-shot failure',
      build: () => TaskListCubit(
        FakeTaskRepository([task('a')])
          ..refreshFailure = const NetworkFailure(),
      ),
      act: (c) async {
        c.start();
        await Future<void>.delayed(Duration.zero);
        await c.refresh();
      },
      skip: 1,
      expect: () => [
        isA<TaskListState>().having((s) => s.refreshing, 'refreshing', true),
        isA<TaskListState>()
            .having((s) => s.refreshing, 'refreshing', false)
            .having((s) => s.failure, 'failure', isA<NetworkFailure>())
            .having((s) => s.tasks.length, 'tasks kept', 1),
      ],
    );

    blocTest<TaskListCubit, TaskListState>(
      'toggleDone completes the task through the repository',
      build: () => TaskListCubit(FakeTaskRepository([task('a')])),
      act: (c) async {
        c.start();
        await Future<void>.delayed(Duration.zero);
        await c.toggleDone(c.state.tasks.single);
      },
      verify: (c) => expect(c.state.tasks.single.isDone, isTrue),
    );
  });
}
