import 'package:injectable/injectable.dart';
import 'package:planlayici/features/workouts/data/sources/workout_local_source.dart';
import 'package:planlayici/features/workouts/domain/entities/program_line.dart';
import 'package:planlayici/features/workouts/domain/repositories/workout_repository.dart';

/// DTO == entity: the local source already returns [ProgramLine].
@LazySingleton(as: WorkoutRepository)
class WorkoutRepositoryImpl implements WorkoutRepository {
  WorkoutRepositoryImpl(this._local);
  final WorkoutLocalSource _local;

  @override
  Stream<List<ProgramLine>> watchProgram() => _local.watchProgram();
}
