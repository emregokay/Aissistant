/// This week at a glance until the weekly plan screen lands.
final class WeekSummary {
  const WeekSummary({
    required this.weekStart,
    required this.blocks,
    required this.blocksSettled,
    required this.goals,
  });
  final DateTime weekStart;
  final int blocks;

  /// Blocks no longer `planned` (done, done other, skipped).
  final int blocksSettled;
  final int goals;
}
