import 'dart:async';

import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/features/tasks/domain/entities/task.dart';
import 'package:planlayici/features/tasks/domain/entities/task_draft.dart';
import 'package:planlayici/features/tasks/domain/entities/task_status.dart';
import 'package:planlayici/features/tasks/domain/repositories/task_repository.dart';

/// In-memory [TaskRepository].
class FakeTaskRepository implements TaskRepository {
  FakeTaskRepository([List<Task> seed = const []]) : _tasks = [...seed];

  final List<Task> _tasks;
  final _controller = StreamController<List<Task>>.broadcast();
  Failure? refreshFailure;
  Failure? writeFailure;
  final created = <TaskDraft>[];
  final updated = <String, TaskDraft>{};
  final deleted = <String>[];
  int refreshes = 0;

  void _emit() => _controller.add(List.unmodifiable(_tasks));

  @override
  Stream<List<Task>> watchAll() async* {
    yield List.unmodifiable(_tasks);
    yield* _controller.stream;
  }

  @override
  Future<Result<Task?>> find(String id) async {
    for (final t in _tasks) {
      if (t.id == id) return Ok(t);
    }
    return const Ok(null);
  }

  @override
  Future<Result<Task>> create(TaskDraft draft) async {
    if (writeFailure != null) return Err(writeFailure!);
    created.add(draft);
    final now = DateTime.utc(2026, 12, 12);
    final task = Task(
      id: 'new-${created.length}',
      title: draft.title,
      area: draft.area,
      priority: draft.priority,
      status: draft.status,
      createdAt: now,
      updatedAt: now,
      dueDate: draft.dueDate,
    );
    _tasks.add(task);
    _emit();
    return Ok(task);
  }

  @override
  Future<Result<void>> update(String id, TaskDraft draft) async {
    if (writeFailure != null) return Err(writeFailure!);
    updated[id] = draft;
    return const Ok(null);
  }

  @override
  Future<Result<void>> setDone(String id, {required bool done}) async {
    if (writeFailure != null) return Err(writeFailure!);
    final i = _tasks.indexWhere((t) => t.id == id);
    _tasks[i] = _tasks[i].copyWith(
      status: done ? TaskStatus.done : TaskStatus.todo,
    );
    _emit();
    return const Ok(null);
  }

  @override
  Future<Result<void>> delete(String id) async {
    deleted.add(id);
    _tasks.removeWhere((t) => t.id == id);
    _emit();
    return const Ok(null);
  }

  @override
  Future<Result<void>> refresh() async {
    refreshes++;
    return refreshFailure == null ? const Ok(null) : Err(refreshFailure!);
  }
}
