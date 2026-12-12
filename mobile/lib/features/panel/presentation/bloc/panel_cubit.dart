import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/features/panel/domain/entities/panel_summary.dart';
import 'package:planlayici/features/panel/domain/repositories/panel_repository.dart';

/// Null while the first counts load.
@injectable
class PanelCubit extends Cubit<PanelSummary?> {
  PanelCubit(this._repository) : super(null);
  final PanelRepository _repository;
  StreamSubscription<PanelSummary>? _sub;

  void start() {
    unawaited(_sub?.cancel());
    _sub = _repository.watchToday(clock.now()).listen((s) {
      if (!isClosed) emit(s);
    });
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return await super.close();
  }
}
