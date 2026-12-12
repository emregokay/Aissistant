import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/features/tasks/domain/entities/task_draft.dart';

part 'task_form_state.freezed.dart';

enum TaskFormStatus { loading, editing, saving, saved, deleted, notFound }

@freezed
abstract class TaskFormState with _$TaskFormState {
  const factory TaskFormState({
    @Default(TaskFormStatus.loading) TaskFormStatus status,
    @Default(TaskDraft()) TaskDraft draft,
    String? taskId,

    /// Field → error code (`required`, `tooLong`).
    @Default(<String, String>{}) Map<String, String> fieldErrors,
    Failure? failure,
  }) = _TaskFormState;
  const TaskFormState._();

  bool get isNew => taskId == null;
  bool get isBusy => status == TaskFormStatus.saving;
}
