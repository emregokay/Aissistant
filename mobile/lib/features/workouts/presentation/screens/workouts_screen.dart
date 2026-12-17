import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/workouts/domain/entities/program_line.dart';
import 'package:planlayici/features/workouts/presentation/bloc/workouts_cubit.dart';

/// Spor — placeholder: the synced A/B/C program, read-only.
class WorkoutsScreen extends StatelessWidget {
  const WorkoutsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppScaffold(
      title: l10n.tabWorkouts,
      body: BlocBuilder<WorkoutsCubit, List<ProgramLine>?>(
        builder: (context, lines) {
          final byDay = <String, List<ProgramLine>>{};
          for (final line in lines ?? const <ProgramLine>[]) {
            (byDay[line.day] ??= []).add(line);
          }
          return AppSkeleton(
            loading: lines == null,
            child: CustomScrollView(
              slivers: [
                if (byDay.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: AppEmptyState(
                      icon: LucideIcons300.dumbbell,
                      title: l10n.workoutsEmptyTitle,
                      body: l10n.workoutsEmptyBody,
                    ),
                  ),
                for (final MapEntry(key: day, value: items) in byDay.entries)
                  SliverToBoxAdapter(
                    child: AppSection(
                      header: l10n.workoutsDay(day.toUpperCase()),
                      children: [
                        for (final i in items)
                          AppListTile(
                            title: Text(i.exercise),
                            subtitle: Text(
                              l10n.workoutsPrescription(
                                i.sets,
                                i.repMin,
                                i.repMax,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                const AppBottomInset(),
              ],
            ),
          );
        },
      ),
    );
  }
}
