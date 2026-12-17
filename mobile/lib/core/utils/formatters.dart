import 'package:intl/intl.dart';

/// The one formatter set; locale `tr_TR` (date symbols are loaded in
/// `bootstrap()` and in tests).
abstract final class AppFormat {
  static const locale = 'tr_TR';

  /// `12 Ara` (this year) or `12 Ara 2027`.
  static String shortDate(DateTime d, {required DateTime now}) =>
      d.year == now.year
      ? DateFormat('d MMM', locale).format(d)
      : DateFormat('d MMM y', locale).format(d);

  /// `12 Ara 14:05`.
  static String dateTime(DateTime d) =>
      DateFormat('d MMM HH:mm', locale).format(d.toLocal());

  /// `Salı, 16 Aralık`.
  static String longDay(DateTime d) =>
      DateFormat('EEEE, d MMMM', locale).format(d);

  /// `62,5` · `60` · `1.180` (no trailing zero decimals).
  static String number(num n) => NumberFormat('#,##0.#', locale).format(n);

  /// `+1,2` · `−0,4` · `0` (a true minus sign).
  static String signed(num n) => n > 0
      ? '+${number(n)}'
      : n < 0
      ? '\u2212${number(-n)}'
      : number(0);

  /// `Pzt`.
  static String weekdayShort(DateTime d) => DateFormat('E', locale).format(d);

  /// `P` (one letter; pair with [weekdayShort] for VoiceOver).
  static String weekdayNarrow(DateTime d) =>
      DateFormat('EEEEE', locale).format(d);

  /// `Pazartesi`.
  static String weekday(DateTime d) => DateFormat('EEEE', locale).format(d);

  /// `14–20 Ara` · `29 Ara – 4 Oca`.
  static String dayRange(DateTime a, DateTime b) => a.month == b.month
      ? '${a.day}\u2013${DateFormat('d MMM', locale).format(b)}'
      : '${DateFormat('d MMM', locale).format(a)} \u2013 '
            '${DateFormat('d MMM', locale).format(b)}';
}
