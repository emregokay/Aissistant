import 'package:clock/clock.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/formatters.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/week/domain/entities/week_summary.dart';
import 'package:planlayici/features/week/presentation/bloc/week_cubit.dart';

/// Hafta — placeholder: this week's counts from the local store.
class WeekScreen extends StatelessWidget {
  const WeekScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppScaffold(
      title: l10n.tabWeek,
      body: BlocBuilder<WeekCubit, WeekSummary?>(
        builder: (context, s) => AppSkeleton(
          loading: s == null,
          child: CustomScrollView(
            slivers: [
              if (s != null)
                SliverToBoxAdapter(
                  child: AppSection(
                    header: AppFormat.shortDate(s.weekStart, now: clock.now()),
                    children: [
                      AppListTile(
                        title: Text(l10n.weekBlocks),
                        trailing: Text(
                          '${s.blocksSettled}/${s.blocks}',
                          style: AppTypography.tabular,
                        ),
                      ),
                      AppListTile(
                        title: Text(l10n.weekGoals),
                        trailing: Text(
                          '${s.goals}',
                          style: AppTypography.tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              SliverPadding(
                padding: context.tokens.blockInsets,
                sliver: SliverToBoxAdapter(
                  child: Text(
                    l10n.weekComingSoon,
                    style: context.text.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              const AppBottomInset(),
            ],
          ),
        ),
      ),
    );
  }
}
