import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/features/tasks/domain/entities/task.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';
import 'package:planlayici/features/tasks/domain/entities/task_status.dart';

part 'task_list_state.freezed.dart';

enum TaskListStatus { loading, loaded, error }

@freezed
abstract class TaskListState with _$TaskListState {
  const factory TaskListState({
    required DateTime today,
    @Default(TaskListStatus.loading) TaskListStatus status,
    @Default(<Task>[]) List<Task> tasks,
    @Default(false) bool refreshing,

    /// One-shot effect; the screen's listener clears it.
    Failure? failure,
  }) = _TaskListState;
  const TaskListState._();

  /// Non-empty groups in status order; inside a group overdue first, then
  /// priority, due date, newest.
  List<(TaskStatus, List<Task>)> get groups => [
    for (final status in TaskStatus.values)
      if (_sorted(status) case final list when list.isNotEmpty) (status, list),
  ];

  List<Task> _sorted(TaskStatus status) {
    int rank(TaskPriority p) => p.index;
    return tasks.where((t) => t.status == status).toList()..sort((a, b) {
      final overdue =
          (b.isOverdue(today) ? 1 : 0) - (a.isOverdue(today) ? 1 : 0);
      if (overdue != 0) return overdue;
      final priority = rank(a.priority) - rank(b.priority);
      if (priority != 0) return priority;
      final ad = a.dueDate;
      final bd = b.dueDate;
      if (ad != null && bd != null && ad != bd) return ad.compareTo(bd);
      if ((ad == null) != (bd == null)) return ad == null ? 1 : -1;
      return b.createdAt.compareTo(a.createdAt);
    });
  }
}
