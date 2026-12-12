import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/panel/domain/entities/panel_summary.dart';
import 'package:planlayici/features/panel/presentation/bloc/panel_cubit.dart';

/// Bugün (Panel) — placeholder: live counts from the local store.
class PanelScreen extends StatelessWidget {
  const PanelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppScaffold(
      title: l10n.tabToday,
      body: BlocBuilder<PanelCubit, PanelSummary?>(
        builder: (context, s) => AppSkeleton(
          loading: s == null,
          child: CustomScrollView(
            slivers: [
              if (s != null)
                SliverToBoxAdapter(
                  child: AppSection(
                    children: [
                      _row(context, l10n.panelOverdue, s.overdue),
                      _row(context, l10n.panelDueToday, s.dueToday),
                      _row(context, l10n.panelOpen, s.open),
                      _row(context, l10n.panelBlocksToday, s.blocksToday),
                    ],
                  ),
                ),
              SliverPadding(
                padding: context.tokens.blockInsets,
                sliver: SliverToBoxAdapter(
                  child: Text(
                    l10n.panelComingSoon,
                    style: context.text.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _row(BuildContext context, String label, int value) =>
      AppListTile(
        title: Text(label),
        trailing: Text('$value', style: AppTypography.tabular),
      );
}
