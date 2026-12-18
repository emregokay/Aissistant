import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/formatters.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/presentation/bloc/panel_cubit.dart';
import 'package:planlayici/features/panel/presentation/bloc/panel_state.dart';
import 'package:planlayici/features/panel/presentation/widgets/area_tiles.dart';
import 'package:planlayici/features/panel/presentation/widgets/goals_section.dart';
import 'package:planlayici/features/panel/presentation/widgets/next_block_card.dart';
import 'package:planlayici/features/panel/presentation/widgets/today_item_row.dart';

/// Bugün: greeting and date, the dark Sıradaki card with its one-tap ok,
/// Hedefler (this week's plan, gym, weight and nutrition charts), then
/// Alanlar: a tile per life area that opens its items in a sheet.
class PanelScreen extends StatelessWidget {
  const PanelScreen({required this.onAddTask, super.key});

  /// Opens the new-task form; wired to typed routes by the router.
  final VoidCallback onAddTask;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<PanelCubit>();
    final tokens = context.tokens;
    return AppScaffold(
      body: BlocConsumer<PanelCubit, PanelState>(
        listenWhen: (a, b) => b.failure != null && a.failure != b.failure,
        listener: (context, s) =>
            showAppSnackBar(context, l10n.failure(s.failure!), error: true),
        builder: (context, s) {
          final board = s.board;
          return AppRefresh(
            onRefresh: cubit.refresh,
            child: AppSkeleton(
              loading: board == null,
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: tokens.pageInsets.add(
                      EdgeInsets.only(
                        top:
                            MediaQuery.paddingOf(context).top + tokens.space.lg,
                      ),
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _Header(now: s.now, onAdd: onAddTask),
                    ),
                  ),
                  if (board != null) ...[
                    SliverPadding(
                      padding: tokens.pageInsets.add(
                        EdgeInsets.only(top: tokens.space.xl),
                      ),
                      sliver: SliverToBoxAdapter(
                        child: NextBlockCard(
                          board: board,
                          now: s.hhmm,
                          onOk: (b) => _ok(context, b),
                        ),
                      ),
                    ),
                    _SectionTitle(l10n.goalsTitle),
                    SliverPadding(
                      padding: tokens.pageInsets,
                      sliver: SliverToBoxAdapter(
                        child: GoalsSection(
                          goals: board.goals,
                          today: board.day,
                          onLogWeight: () => _logWeight(context, board.goals),
                        ),
                      ),
                    ),
                    _SectionTitle(l10n.panelAreas),
                    SliverPadding(
                      padding: tokens.pageInsets,
                      sliver: SliverToBoxAdapter(
                        child: AreaTiles(
                          stacks: board.stacks,
                          actionsFor: _actions,
                        ),
                      ),
                    ),
                  ],
                  const AppBottomInset(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Quick actions whose snack bars show in [context]'s messenger.
  static TodayActions _actions(BuildContext context) => TodayActions(
    onBlockOk: (b) => _ok(context, b),
    onBlockUndo: (b) => context.read<PanelCubit>().undoOk(b.id),
    onTaskDone: (t) => _taskDone(context, t),
  );

  static Future<void> _ok(BuildContext context, BlockItem b) async {
    final cubit = context.read<PanelCubit>();
    final l10n = context.l10n;
    await HapticFeedback.lightImpact();
    if (await cubit.markOk(b.id) && context.mounted) {
      showAppSnackBar(
        context,
        l10n.panelOkDone,
        actionLabel: l10n.panelUndo,
        onAction: () => cubit.undoOk(b.id),
      );
    }
  }

  static Future<void> _logWeight(BuildContext context, TodayGoals g) async {
    final cubit = context.read<PanelCubit>();
    final l10n = context.l10n;
    final latest = g.weight.latest;
    final kg = await showAppNumberPrompt(
      context,
      title: l10n.goalsWeightToday,
      label: l10n.goalsWeight,
      unit: 'kg',
      confirmLabel: l10n.save,
      cancelLabel: l10n.cancel,
      invalidText: l10n.goalsWeightInvalid,
      min: 30,
      max: 300,
      initial: latest == null ? null : AppFormat.number(latest.kg),
    );
    if (kg == null || !context.mounted) return;
    await HapticFeedback.lightImpact();
    if (await cubit.logWeight(kg) && context.mounted) {
      showAppSnackBar(context, l10n.goalsWeightSaved);
    }
  }

  static Future<void> _taskDone(BuildContext context, TaskItem t) async {
    final cubit = context.read<PanelCubit>();
    final l10n = context.l10n;
    await HapticFeedback.lightImpact();
    if (await cubit.setTaskDone(t.id, done: true) && context.mounted) {
      showAppSnackBar(
        context,
        l10n.panelTaskDone,
        actionLabel: l10n.panelUndo,
        onAction: () => cubit.setTaskDone(t.id, done: false),
      );
    }
  }
}

/// A section's title over its cards (Hedefler, Alanlar).
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SliverPadding(
      padding: tokens.pageInsets.add(
        EdgeInsets.fromLTRB(
          tokens.space.xs,
          tokens.space.xl,
          tokens.space.xs,
          tokens.space.md,
        ),
      ),
      sliver: SliverToBoxAdapter(
        child: Semantics(
          header: true,
          child: Text(title, style: context.text.titleMedium),
        ),
      ),
    );
  }
}

/// The brand mark, then the greeting by the hour and the date as the
/// screen's title; a round "+" for a new task on the right.
class _Header extends StatelessWidget {
  const _Header({required this.now, required this.onAdd});
  final DateTime now;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final greet = now.hour < 12
        ? l10n.panelGreetMorning
        : now.hour < 18
        ? l10n.panelGreetDay
        : l10n.panelGreetEvening;
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          greet,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        SizedBox(height: context.tokens.space.xs),
        Semantics(
          header: true,
          child: Text(
            AppFormat.longDay(now),
            style: context.text.headlineMedium,
          ),
        ),
      ],
    );
    return Row(
      children: [
        const AppLogo(),
        SizedBox(width: context.tokens.space.md),
        Expanded(child: title),
        SizedBox(width: context.tokens.space.md),
        AppCircleButton(
          icon: LucideIcons500.plus,
          label: l10n.tasksAdd,
          onPressed: onAdd,
        ),
      ],
    );
  }
}
