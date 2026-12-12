import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:planlayici/features/tasks/domain/entities/task_area.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';
import 'package:planlayici/features/tasks/domain/entities/task_status.dart';

part 'task_draft.freezed.dart';

/// The user-editable fields of a task.
@freezed
abstract class TaskDraft with _$TaskDraft {
  const factory TaskDraft({
    @Default('') String title,
    @Default(TaskArea.work) TaskArea area,
    @Default(TaskPriority.medium) TaskPriority priority,
    @Default(TaskStatus.todo) TaskStatus status,
    DateTime? dueDate,
    String? note,
  }) = _TaskDraft;
}
