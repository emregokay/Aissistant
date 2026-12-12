import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/features/tasks/domain/entities/task_area.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';
import 'package:planlayici/features/tasks/domain/entities/task_status.dart';

part 'task.freezed.dart';

/// A task as the UI sees it (entity `task`, contracts.md).
@freezed
abstract class Task with _$Task {
  const factory Task({
    required String id,
    required String title,
    required TaskArea area,
    required TaskPriority priority,
    required TaskStatus status,
    required DateTime createdAt,
    required DateTime updatedAt,
    @Default(SyncStatus.synced) SyncStatus syncStatus,
    String? projectId,
    DateTime? dueDate,
    DateTime? completedAt,
    String? note,
  }) = _Task;
  const Task._();

  bool get isDone => status == TaskStatus.done;

  /// Due before [today] and not done.
  bool isOverdue(DateTime today) =>
      !isDone &&
      dueDate != null &&
      dueDate!.isBefore(DateTime(today.year, today.month, today.day));
}
