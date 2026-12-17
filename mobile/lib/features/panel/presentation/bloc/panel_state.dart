import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';

/// Bugün's one immutable state. [board] null while the first read loads.
final class PanelState {
  const PanelState({required this.now, this.board, this.failure});
  final DateTime now;
  final TodayBoard? board;

  /// The last failed quick action; shown once, never drops the board.
  final Failure? failure;

  /// `HH:MM` of [now], comparable with block times.
  String get hhmm =>
      '${now.hour.toString().padLeft(2, '0')}:'
      '${now.minute.toString().padLeft(2, '0')}';

  PanelState withBoard(TodayBoard b, DateTime now) =>
      PanelState(now: now, board: b);

  PanelState withNow(DateTime now) => PanelState(now: now, board: board);

  PanelState withFailure(Failure f) =>
      PanelState(now: now, board: board, failure: f);
}
