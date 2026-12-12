import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_form_cubit.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_form_state.dart';

import '../../../../fakes/fake_task_repository.dart';
import 'task_list_cubit_test.dart' show task;

void main() {
  group('TaskFormCubit', () {
    late FakeTaskRepository repo;
    setUp(() => repo = FakeTaskRepository([task('a')]));

    blocTest<TaskFormCubit, TaskFormState>(
      'an empty title is refused locally',
      build: () => TaskFormCubit(repo),
      act: (c) async {
        await c.load(null);
        await c.submit();
      },
      verify: (c) {
        expect(c.state.fieldErrors, {'title': 'required'});
        expect(repo.created, isEmpty);
      },
    );

    blocTest<TaskFormCubit, TaskFormState>(
      'creates a task',
      build: () => TaskFormCubit(repo),
      act: (c) async {
        await c.load(null);
        c.edit((d) => d.copyWith(title: 'Rapor', priority: TaskPriority.high));
        await c.submit();
      },
      verify: (c) {
        expect(c.state.status, TaskFormStatus.saved);
        expect(repo.created.single.title, 'Rapor');
        expect(repo.created.single.priority, TaskPriority.high);
      },
    );

    blocTest<TaskFormCubit, TaskFormState>(
      'edits an existing task and keeps the form on a write failure',
      build: () => TaskFormCubit(repo..writeFailure = const CacheFailure()),
      act: (c) async {
        await c.load('a');
        c.edit((d) => d.copyWith(title: 'b'));
        await c.submit();
      },
      verify: (c) {
        expect(c.state.taskId, 'a');
        expect(c.state.status, TaskFormStatus.editing);
        expect(c.state.failure, isA<CacheFailure>());
      },
    );

    blocTest<TaskFormCubit, TaskFormState>(
      'deletes',
      build: () => TaskFormCubit(repo),
      act: (c) async {
        await c.load('a');
        await c.delete();
      },
      verify: (c) {
        expect(c.state.status, TaskFormStatus.deleted);
        expect(repo.deleted, ['a']);
      },
    );
  });
}
