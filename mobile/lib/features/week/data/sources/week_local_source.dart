import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/storage/app_database.dart';

typedef WeekCounts = ({int blocks, int settled, int goals});

@lazySingleton
class WeekLocalSource {
  WeekLocalSource(this._db);
  final AppDatabase _db;

  /// [from]/[to] are `YYYY-MM-DD`; [from] is the week's Monday.
  Stream<WeekCounts> watchCounts(String from, String to) => _db
      .customSelect(
        'SELECT '
        '(SELECT COUNT(*) FROM time_blocks WHERE deleted_at IS NULL '
        'AND date BETWEEN ?1 AND ?2) AS blocks, '
        '(SELECT COUNT(*) FROM time_blocks WHERE deleted_at IS NULL '
        "AND date BETWEEN ?1 AND ?2 AND status <> 'planned') AS settled, "
        '(SELECT COUNT(*) FROM weekly_goals g JOIN weeks w ON w.id = g.week_id '
        'WHERE g.deleted_at IS NULL AND w.deleted_at IS NULL '
        'AND w.start_date = ?1) AS goals',
        variables: [Variable.withString(from), Variable.withString(to)],
        readsFrom: {_db.timeBlocks, _db.weeklyGoals, _db.weeks},
      )
      .watchSingle()
      .map(
        (r) => (
          blocks: r.read<int>('blocks'),
          settled: r.read<int>('settled'),
          goals: r.read<int>('goals'),
        ),
      );
}
