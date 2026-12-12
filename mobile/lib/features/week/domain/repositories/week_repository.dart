import 'package:planlayici/features/week/domain/entities/week_summary.dart';

abstract interface class WeekRepository {
  Stream<WeekSummary> watchWeekOf(DateTime day);
}
