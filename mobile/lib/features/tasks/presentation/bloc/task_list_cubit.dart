import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/errors/error_mapper.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/utils/date_only.dart';
import 'package:planlayici/features/tasks/domain/entities/task.dart';
import 'package:planlayici/features/tasks/domain/repositories/task_repository.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_list_state.dart';

/// Görevler list: a live view of the local store plus sync and quick
/// actions.
@injectable
class TaskListCubit extends Cubit<TaskListState> {
  TaskListCubit(this._repository)
    : super(TaskListState(today: DateOnly.of(clock.now())));

  final TaskRepository _repository;
  StreamSubscription<List<Task>>? _subscription;

  void start() {
    unawaited(_subscription?.cancel());
    _subscription = _repository.watchAll().listen(
      (tasks) {
        if (isClosed) return;
        emit(
          state.copyWith(
            status: TaskListStatus.loaded,
            tasks: tasks,
            today: DateOnly.of(clock.now()),
          ),
        );
      },
      onError: (Object e, StackTrace s) {
        if (isClosed) return;
        emit(
          state.copyWith(
            status: TaskListStatus.error,
            failure: ErrorMapper.toFailure(e, s),
          ),
        );
      },
    );
  }

  /// Pull-to-refresh: push then pull. Local data stays on failure.
  Future<void> refresh() async {
    emit(state.copyWith(refreshing: true));
    final result = await _repository.refresh();
    if (isClosed) return;
    emit(
      state.copyWith(
        refreshing: false,
        failure: result is Err<void> ? result.failure : null,
      ),
    );
  }

  Future<void> toggleDone(Task task) async {
    final result = await _repository.setDone(task.id, done: !task.isDone);
    if (isClosed) return;
    if (result case Err(:final failure)) emit(state.copyWith(failure: failure));
  }

  void clearFailure() => emit(state.copyWith(failure: null));

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return await super.close();
  }
}
