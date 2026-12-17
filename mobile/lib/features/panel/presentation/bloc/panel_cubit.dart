import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/utils/date_only.dart';
import 'package:planlayici/core/utils/life_area.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/domain/repositories/panel_repository.dart';
import 'package:planlayici/features/panel/presentation/bloc/panel_state.dart';

/// Bugün: streams today's board, ticks the clock for "25 dk sonra", rolls
/// over at midnight, and runs the two quick actions.
@injectable
class PanelCubit extends Cubit<PanelState> {
  PanelCubit(this._repository) : super(PanelState(now: clock.now()));
  final PanelRepository _repository;
  StreamSubscription<TodayBoard>? _sub;
  Timer? _ticker;
  DateTime? _day;

  static const tick = Duration(seconds: 30);

  void start() {
    _subscribe();
    _ticker?.cancel();
    _ticker = Timer.periodic(tick, (_) => _onTick());
  }

  void _subscribe() {
    final now = clock.now();
    _day = DateOnly.of(now);
    unawaited(_sub?.cancel());
    _sub = _repository.watchBoard(now).listen((b) {
      if (!isClosed) emit(state.withBoard(b, clock.now()));
    });
  }

  void _onTick() {
    if (isClosed) return;
    final now = clock.now();
    if (DateOnly.of(now) != _day) {
      emit(state.withOpen(null));
      _subscribe();
    } else {
      emit(state.withNow(now));
    }
  }

  /// Opens [area]'s stack (closing any other) or closes it when open.
  void toggle(LifeArea area) =>
      emit(state.withOpen(state.openArea == area ? null : area));

  /// One-tap "ok". True when written.
  Future<bool> markOk(String blockId) =>
      _run(_repository.setBlockStatus(blockId, BlockStatus.doneAsPlanned));

  Future<bool> undoOk(String blockId) =>
      _run(_repository.setBlockStatus(blockId, BlockStatus.planned));

  Future<bool> setTaskDone(String taskId, {required bool done}) =>
      _run(_repository.setTaskDone(taskId, done: done));

  /// Today's body weight. True when written.
  Future<bool> logWeight(double kg) => _run(_repository.logWeight(kg));

  Future<void> refresh() async {
    final r = await _repository.refresh();
    if (r case Err(:final failure) when !isClosed) {
      emit(state.withFailure(failure));
    }
  }

  Future<bool> _run(Future<Result<void>> action) async {
    final r = await action;
    if (isClosed) return false;
    switch (r) {
      case Ok():
        return true;
      case Err(:final failure):
        emit(state.withFailure(failure));
        return false;
    }
  }

  @override
  Future<void> close() async {
    _ticker?.cancel();
    await _sub?.cancel();
    return await super.close();
  }
}
