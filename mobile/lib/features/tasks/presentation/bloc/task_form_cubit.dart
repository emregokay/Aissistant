import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/features/tasks/domain/entities/task_draft.dart';
import 'package:planlayici/features/tasks/domain/repositories/task_repository.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_form_state.dart';

/// Create / edit / delete one task. Saving writes locally (instant, offline
/// safe); sync happens behind it.
@injectable
class TaskFormCubit extends Cubit<TaskFormState> {
  TaskFormCubit(this._repository) : super(const TaskFormState());
  final TaskRepository _repository;

  Future<void> load(String? id) async {
    if (id == null) {
      emit(state.copyWith(status: TaskFormStatus.editing));
      return;
    }
    final result = await _repository.find(id);
    if (isClosed) return;
    switch (result) {
      case Ok(value: final task?):
        emit(
          state.copyWith(
            status: TaskFormStatus.editing,
            taskId: task.id,
            draft: TaskDraft(
              title: task.title,
              area: task.area,
              priority: task.priority,
              status: task.status,
              dueDate: task.dueDate,
              note: task.note,
            ),
          ),
        );
      case Ok():
        emit(state.copyWith(status: TaskFormStatus.notFound));
      case Err(:final failure):
        emit(state.copyWith(status: TaskFormStatus.notFound, failure: failure));
    }
  }

  void edit(TaskDraft Function(TaskDraft draft) change) {
    final draft = change(state.draft);
    emit(
      state.copyWith(
        draft: draft,
        fieldErrors: draft.title.trim().isEmpty
            ? state.fieldErrors
            : const <String, String>{},
      ),
    );
  }

  Future<void> submit() async {
    if (state.isBusy) return;
    final title = state.draft.title.trim();
    if (title.isEmpty) {
      emit(state.copyWith(fieldErrors: const {'title': 'required'}));
      return;
    }
    emit(state.copyWith(status: TaskFormStatus.saving, failure: null));
    final id = state.taskId;
    final result = id == null
        ? await _repository.create(state.draft)
        : await _repository.update(id, state.draft);
    if (isClosed) return;
    switch (result) {
      case Ok():
        emit(state.copyWith(status: TaskFormStatus.saved));
      case Err(failure: ValidationFailure(:final fields)):
        emit(
          state.copyWith(
            status: TaskFormStatus.editing,
            fieldErrors: {
              for (final e in fields.entries)
                if (e.value.isNotEmpty) e.key: e.value.first,
            },
          ),
        );
      case Err(:final failure):
        emit(state.copyWith(status: TaskFormStatus.editing, failure: failure));
    }
  }

  Future<void> delete() async {
    final id = state.taskId;
    if (id == null || state.isBusy) return;
    emit(state.copyWith(status: TaskFormStatus.saving));
    final result = await _repository.delete(id);
    if (isClosed) return;
    emit(
      result is Err<void>
          ? state.copyWith(
              status: TaskFormStatus.editing,
              failure: result.failure,
            )
          : state.copyWith(status: TaskFormStatus.deleted),
    );
  }

  void clearFailure() => emit(state.copyWith(failure: null));
}
