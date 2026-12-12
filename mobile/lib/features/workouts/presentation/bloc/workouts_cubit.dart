import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/features/workouts/domain/entities/program_line.dart';
import 'package:planlayici/features/workouts/domain/repositories/workout_repository.dart';

@injectable
class WorkoutsCubit extends Cubit<List<ProgramLine>?> {
  WorkoutsCubit(this._repository) : super(null);
  final WorkoutRepository _repository;
  StreamSubscription<List<ProgramLine>>? _sub;

  void start() {
    unawaited(_sub?.cancel());
    _sub = _repository.watchProgram().listen((s) {
      if (!isClosed) emit(s);
    });
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return await super.close();
  }
}
