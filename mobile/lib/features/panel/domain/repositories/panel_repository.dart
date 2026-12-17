import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';

/// Bugün, local-first: the board streams from the device; the two quick
/// actions write locally and queue for sync.
abstract interface class PanelRepository {
  /// The board for [day]; re-emits on every local or synced change.
  Stream<TodayBoard> watchBoard(DateTime day);

  /// Sets a block's status (`ok` = [BlockStatus.doneAsPlanned]; undo =
  /// [BlockStatus.planned]).
  Future<Result<void>> setBlockStatus(String id, BlockStatus status);

  Future<Result<void>> setTaskDone(String id, {required bool done});

  /// Today's body weight: updates today's reading or adds one.
  Future<Result<void>> logWeight(double kg);

  /// Pull-to-refresh: push then pull now.
  Future<Result<void>> refresh();
}
