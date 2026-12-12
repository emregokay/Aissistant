/// Counts shown on Bugün until the full panel lands.
final class PanelSummary {
  const PanelSummary({
    required this.overdue,
    required this.dueToday,
    required this.open,
    required this.blocksToday,
  });
  final int overdue;
  final int dueToday;
  final int open;
  final int blocksToday;
}
