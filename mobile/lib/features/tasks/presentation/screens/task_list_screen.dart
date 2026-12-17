import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_list_cubit.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_list_state.dart';
import 'package:planlayici/features/tasks/presentation/models/task_labels.dart';
import 'package:planlayici/features/tasks/presentation/widgets/task_tile.dart';

/// Görevler: tasks grouped by status, newest local state, pull to sync.
class TaskListScreen extends StatelessWidget {
  const TaskListScreen({required this.onOpen, super.key});

  /// Opens the form: null = new task. Wired to typed routes by the router.
  final void Function(String? taskId) onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppScaffold(
      title: l10n.tabTasks,
      actions: [
        AppCircleButton(
          icon: LucideIcons500.plus,
          label: l10n.tasksAdd,
          onPressed: () => onOpen(null),
        ),
      ],
      body: BlocConsumer<TaskListCubit, TaskListState>(
        listenWhen: (a, b) => a.failure == null && b.failure != null,
        listener: (context, state) {
          showAppSnackBar(context, l10n.failure(state.failure!), error: true);
          context.read<TaskListCubit>().clearFailure();
        },
        builder: (context, state) {
          final cubit = context.read<TaskListCubit>();
          if (state.status == TaskListStatus.error && state.tasks.isEmpty) {
            return Center(
              child: AppErrorView(
                message: l10n.errorStorage,
                retryLabel: l10n.retry,
                onRetry: cubit.start,
              ),
            );
          }
          return AppRefresh(
            onRefresh: cubit.refresh,
            child: AppSkeleton(
              loading: state.status == TaskListStatus.loading,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (state.groups.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: AppEmptyState(
                        icon: LucideIcons300.listChecks,
                        title: l10n.tasksEmptyTitle,
                        body: l10n.tasksEmptyBody,
                        action: AppButton.primary(
                          label: l10n.tasksAdd,
                          onPressed: () => onOpen(null),
                        ),
                      ),
                    ),
                  for (final (status, tasks) in state.groups)
                    SliverToBoxAdapter(
                      child: AppSection(
                        header: '${l10n.taskStatus(status)} (${tasks.length})',
                        children: [
                          for (final task in tasks)
                            TaskTile(
                              key: ValueKey(task.id),
                              task: task,
                              today: state.today,
                              onToggle: () => cubit.toggleDone(task),
                              onTap: () => onOpen(task.id),
                            ),
                        ],
                      ),
                    ),
                  SliverPadding(padding: context.tokens.sectionGap),
                  const AppBottomInset(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
