import 'package:injectable/injectable.dart';
import 'package:planlayici/core/utils/date_only.dart';
import 'package:planlayici/features/week/data/sources/week_local_source.dart';
import 'package:planlayici/features/week/domain/entities/week_summary.dart';
import 'package:planlayici/features/week/domain/repositories/week_repository.dart';

@LazySingleton(as: WeekRepository)
class WeekRepositoryImpl implements WeekRepository {
  WeekRepositoryImpl(this._local);
  final WeekLocalSource _local;

  @override
  Stream<WeekSummary> watchWeekOf(DateTime day) {
    final monday = DateOnly.of(day).subtract(Duration(days: day.weekday - 1));
    final sunday = monday.add(const Duration(days: 6));
    return _local
        .watchCounts(DateOnly.toWire(monday), DateOnly.toWire(sunday))
        .map(
          (c) => WeekSummary(
            weekStart: monday,
            blocks: c.blocks,
            blocksSettled: c.settled,
            goals: c.goals,
          ),
        );
  }
}
