import 'package:planlayici/core/l10n/generated/app_localizations.dart';
import 'package:planlayici/features/tasks/domain/entities/task_area.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';
import 'package:planlayici/features/tasks/domain/entities/task_status.dart';

/// Enum → Turkish label.
extension TaskLabels on AppLocalizations {
  String taskStatus(TaskStatus s) => switch (s) {
    TaskStatus.todo => taskStatusTodo,
    TaskStatus.inProgress => taskStatusInProgress,
    TaskStatus.waiting => taskStatusWaiting,
    TaskStatus.done => taskStatusDone,
  };

  String taskPriority(TaskPriority p) => switch (p) {
    TaskPriority.high => taskPriorityHigh,
    TaskPriority.medium => taskPriorityMedium,
    TaskPriority.low => taskPriorityLow,
  };

  String taskArea(TaskArea a) => switch (a) {
    TaskArea.work => taskAreaWork,
    TaskArea.course => taskAreaCourse,
    TaskArea.gym => taskAreaGym,
    TaskArea.nutrition => taskAreaNutrition,
    TaskArea.personal => taskAreaPersonal,
    TaskArea.meeting => taskAreaMeeting,
    TaskArea.idea => taskAreaIdea,
  };

  /// Field error code → message.
  String fieldError(String code) =>
      code == 'tooLong' ? fieldTooLong : fieldRequired;
}
