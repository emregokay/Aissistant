import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/formatters.dart';
import 'package:planlayici/core/utils/life_area.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/tasks/domain/entities/task.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';
import 'package:planlayici/features/tasks/presentation/models/task_labels.dart';

/// One task row: round complete toggle in the area colour, title,
/// area · due date ("Gecikti" in red), priority and sync markers.
class TaskTile extends StatelessWidget {
  const TaskTile({
    required this.task,
    required this.today,
    required this.onToggle,
    required this.onTap,
    super.key,
  });

  final Task task;
  final DateTime today;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final overdue = task.isOverdue(today);
    final due = task.dueDate;
    final meta = [
      l10n.taskArea(task.area),
      if (due != null) l10n.taskDue(AppFormat.shortDate(due, now: today)),
    ].join(' · ');
    return AppListTile(
      onTap: onTap,
      leading: AppCheckCircle(
        value: task.isDone,
        area: LifeArea.fromTaskArea(task.area.name),
        onTap: onToggle,
        semanticLabel: task.isDone
            ? l10n.taskMarkUndone(task.title)
            : l10n.taskMarkDone(task.title),
      ),
      title: Text(
        task.title,
        style: task.isDone
            ? AppTypography.struck.copyWith(
                color: context.colors.onSurfaceVariant,
              )
            : null,
      ),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: meta),
            if (overdue)
              TextSpan(
                text: ' · ${l10n.taskOverdue}',
                style: TextStyle(
                  color: context.colors.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: context.tokens.space.sm,
        children: [
          SyncBadge(
            status: task.syncStatus,
            pendingLabel: l10n.syncPending,
            failedLabel: l10n.syncFailed,
          ),
          if (!task.isDone && task.priority != TaskPriority.medium)
            AppBadge(
              label: l10n.taskPriority(task.priority),
              tone: task.priority == TaskPriority.high
                  ? AppBadgeTone.danger
                  : AppBadgeTone.neutral,
            ),
        ],
      ),
    );
  }
}
