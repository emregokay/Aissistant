import 'package:planlayici/features/workouts/domain/entities/program_line.dart';

abstract interface class WorkoutRepository {
  /// Program lines ordered by day, then position.
  Stream<List<ProgramLine>> watchProgram();
}
