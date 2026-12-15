import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/formatters.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/presentation/bloc/panel_cubit.dart';
import 'package:planlayici/features/panel/presentation/bloc/panel_state.dart';
import 'package:planlayici/features/panel/presentation/widgets/area_stack_view.dart';
import 'package:planlayici/features/panel/presentation/widgets/next_block_card.dart';
import 'package:planlayici/features/panel/presentation/widgets/today_item_row.dart';

/// Bugün: the next block with its one-tap ok, then one stack per life
/// area; tapping a stack lays its cards out one under another.
class PanelScreen extends StatelessWidget {
  const PanelScreen({super.key});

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
          final actions = TodayActions(
            onBlockOk: (b) => _ok(context, b),
            onBlockUndo: (b) => cubit.undoOk(b.id),
            onTaskDone: (t) => _taskDone(context, t),
          );
          return AppRefresh(
            onRefresh: cubit.refresh,
            child: AppSkeleton(
              loading: board == null,
              child: CustomScrollView(
                slivers: [
                  SliverAppBar.large(
                    toolbarHeight: tokens.navBar,
                    expandedHeight:
                        tokens.navBar +
                        MediaQuery.textScalerOf(context)
                            .scale(tokens.largeTitle),
                    title: Text(l10n.tabToday),
                  ),
                  SliverPadding(
                    padding: tokens.pageInsets,
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        AppFormat.longDay(s.now),
                        style: context.text.bodyLarge?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  if (board != null) ...[
                    SliverPadding(
                      padding: tokens.pageInsets.add(
                        EdgeInsets.only(top: tokens.space.lg),
                      ),
                      sliver: SliverToBoxAdapter(
                        child: NextBlockCard(
                          board: board,
                          now: s.hhmm,
                          onOk: (b) => _ok(context, b),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: tokens.pageInsets.add(
                        EdgeInsets.only(
                          top: tokens.space.lg,
                          bottom: tokens.space.xxl,
                        ),
                      ),
                      sliver: SliverList.separated(
                        itemCount: board.stacks.length,
                        separatorBuilder: (_, _) =>
                            SizedBox(height: tokens.space.md),
                        itemBuilder: (context, i) {
                          final st = board.stacks[i];
                          return AreaStackView(
                            key: ValueKey(st.area),
                            stack: st,
                            open: s.openArea == st.area,
                            dimmed: s.openArea != null && s.openArea != st.area,
                            onToggle: () => cubit.toggle(st.area),
                            actions: actions,
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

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
