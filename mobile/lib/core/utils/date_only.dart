/// Business dates (`YYYY-MM-DD`, contracts.md §Syncable entities) as local
/// midnight `DateTime`s.
abstract final class DateOnly {
  static String toWire(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime fromWire(String s) {
    final parts = s.split('-').map(int.parse).toList();
    return DateTime(parts[0], parts[1], parts[2]);
  }

  static DateTime of(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Local midnight [days] after [d] (negative = before); calendar days,
  /// safe across DST changes.
  static DateTime addDays(DateTime d, int days) =>
      DateTime(d.year, d.month, d.day + days);
}
