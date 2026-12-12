import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/features/week/domain/entities/week_summary.dart';
import 'package:planlayici/features/week/domain/repositories/week_repository.dart';

@injectable
class WeekCubit extends Cubit<WeekSummary?> {
  WeekCubit(this._repository) : super(null);
  final WeekRepository _repository;
  StreamSubscription<WeekSummary>? _sub;

  void start() {
    unawaited(_sub?.cancel());
    _sub = _repository.watchWeekOf(clock.now()).listen((s) {
      if (!isClosed) emit(s);
    });
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return await super.close();
  }
}
