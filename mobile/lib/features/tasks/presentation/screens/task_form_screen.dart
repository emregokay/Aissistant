import 'package:clock/clock.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/formatters.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/tasks/domain/entities/task_area.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';
import 'package:planlayici/features/tasks/domain/entities/task_status.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_form_cubit.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_form_state.dart';
import 'package:planlayici/features/tasks/presentation/models/task_labels.dart';

/// Create or edit a task.
class TaskFormScreen extends StatefulWidget {
  const TaskFormScreen({required this.onDone, super.key});

  /// Closes the screen (saved, deleted, not found).
  final VoidCallback onDone;

  @override
  State<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends State<TaskFormScreen> {
  final _title = TextEditingController();
  final _note = TextEditingController();
  bool _filled = false;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  void _fill(TaskFormState state) {
    if (_filled || state.status == TaskFormStatus.loading) return;
    _filled = true;
    _title.text = state.draft.title;
    _note.text = state.draft.note ?? '';
  }

  Future<void> _pickDate(TaskFormCubit cubit, DateTime? current) async {
    final now = clock.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) cubit.edit((d) => d.copyWith(dueDate: picked));
  }

  Future<void> _confirmDelete(TaskFormCubit cubit) async {
    final l10n = context.l10n;
    final ok = await showAppConfirm(
      context,
      title: l10n.taskDeleteConfirmTitle,
      body: l10n.taskDeleteConfirmBody,
      confirmLabel: l10n.delete,
      cancelLabel: l10n.cancel,
      destructive: true,
    );
    if (ok) await cubit.delete();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocConsumer<TaskFormCubit, TaskFormState>(
      listener: (context, state) {
        _fill(state);
        switch (state.status) {
          case TaskFormStatus.saved ||
              TaskFormStatus.deleted ||
              TaskFormStatus.notFound:
            widget.onDone();
          case _ when state.failure != null:
            showAppSnackBar(context, l10n.failure(state.failure!), error: true);
            context.read<TaskFormCubit>().clearFailure();
          case _:
        }
      },
      builder: (context, state) {
        final cubit = context.read<TaskFormCubit>();
        final draft = state.draft;
        final titleError = state.fieldErrors['title'];
        return AppScaffold(
          title: state.isNew ? l10n.taskFormNew : l10n.taskFormEdit,
          body: AppSkeleton(
            loading: state.status == TaskFormStatus.loading,
            child: CustomScrollView(
              slivers: [
                SliverList.list(
                  children: [
                    AppSection(
                      children: [
                        AppTextField(
                          label: l10n.taskFieldTitle,
                          controller: _title,
                          autofocus: state.isNew,
                          textInputAction: TextInputAction.next,
                          errorText: titleError == null
                              ? null
                              : l10n.fieldError(titleError),
                          onChanged: (v) =>
                              cubit.edit((d) => d.copyWith(title: v)),
                        ),
                        AppTextField(
                          label: l10n.taskFieldNote,
                          controller: _note,
                          maxLines: 4,
                          onChanged: (v) =>
                              cubit.edit((d) => d.copyWith(note: v)),
                        ),
                      ],
                    ),
                    AppSection(
                      header: l10n.taskFieldPriority,
                      children: [
                        Padding(
                          padding: context.tokens.blockInsets,
                          child: AppSegmentedControl<TaskPriority>(
                            segments: {
                              for (final p in TaskPriority.values)
                                p: l10n.taskPriority(p),
                            },
                            selected: draft.priority,
                            onChanged: (p) =>
                                cubit.edit((d) => d.copyWith(priority: p)),
                          ),
                        ),
                      ],
                    ),
                    AppSection(
                      header: l10n.taskFieldStatus,
                      children: [
                        Padding(
                          padding: context.tokens.blockInsets,
                          child: AppChoiceChips<TaskStatus>(
                            options: {
                              for (final s in TaskStatus.values)
                                s: l10n.taskStatus(s),
                            },
                            selected: draft.status,
                            onChanged: (s) =>
                                cubit.edit((d) => d.copyWith(status: s)),
                          ),
                        ),
                      ],
                    ),
                    AppSection(
                      header: l10n.taskFieldArea,
                      children: [
                        Padding(
                          padding: context.tokens.blockInsets,
                          child: AppChoiceChips<TaskArea>(
                            options: {
                              for (final a in TaskArea.values)
                                a: l10n.taskArea(a),
                            },
                            selected: draft.area,
                            onChanged: (a) =>
                                cubit.edit((d) => d.copyWith(area: a)),
                          ),
                        ),
                      ],
                    ),
                    AppSection(
                      header: l10n.taskFieldDue,
                      children: [
                        AppListTile(
                          title: Text(
                            draft.dueDate == null
                                ? l10n.taskNoDue
                                : AppFormat.shortDate(
                                    draft.dueDate!,
                                    now: clock.now(),
                                  ),
                          ),
                          onTap: () => _pickDate(cubit, draft.dueDate),
                          trailing: draft.dueDate == null
                              ? const Icon(LucideIcons500.calendar)
                              : IconButton(
                                  tooltip: l10n.taskClearDue,
                                  icon: const Icon(LucideIcons500.x),
                                  onPressed: () => cubit.edit(
                                    (d) => d.copyWith(dueDate: null),
                                  ),
                                ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: context.tokens.blockInsets.add(
                        context.tokens.sectionGap,
                      ),
                      child: AppButton.primary(
                        label: l10n.save,
                        loading: state.isBusy,
                        onPressed: cubit.submit,
                      ),
                    ),
                    if (!state.isNew)
                      AppButton.destructive(
                        label: l10n.delete,
                        onPressed: () => _confirmDelete(cubit),
                      ),
                    SizedBox(height: context.tokens.space.xxl),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
