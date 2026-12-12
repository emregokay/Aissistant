import 'package:injectable/injectable.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/features/workouts/domain/entities/program_line.dart';

@lazySingleton
class WorkoutLocalSource {
  WorkoutLocalSource(this._db);
  final AppDatabase _db;

  Stream<List<ProgramLine>> watchProgram() => _db
      .customSelect(
        'SELECT p.day, p.sets, p.rep_min, p.rep_max, e.name '
        'FROM program_items p LEFT JOIN exercises e ON e.id = p.exercise_id '
        'WHERE p.deleted_at IS NULL ORDER BY p.day, p.position',
        readsFrom: {_db.programItems, _db.exercises},
      )
      .watch()
      .map(
        (rows) => [
          for (final r in rows)
            ProgramLine(
              day: r.read<String>('day'),
              exercise: r.readNullable<String>('name') ?? '?',
              sets: r.read<int>('sets'),
              repMin: r.read<int>('rep_min'),
              repMax: r.read<int>('rep_max'),
            ),
        ],
      );
}
