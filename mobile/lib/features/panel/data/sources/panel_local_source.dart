import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/sync/outbox_queue.dart';
import 'package:planlayici/core/sync/wire_serializer.dart';

/// The raw rows Bugün is built from (one read, one consistent moment).
final class TodaySnapshot {
  const TodaySnapshot({
    required this.blocks,
    required this.projectNames,
    required this.dueTasks,
    required this.deadlines,
    required this.meals,
    required this.weekSetDates,
    required this.lastDays,
    required this.program,
    required this.exerciseNames,
    required this.lastSets,
  });
  final List<TimeBlockRow> blocks;
  final Map<String, String> projectNames;
  final List<TaskRow> dueTasks;
  final List<CourseDeadlineRow> deadlines;
  final List<MealRow> meals;

  /// Distinct dates with a workout set this week (Monday-based).
  final Set<String> weekSetDates;

  /// Most recent workout sets of days a/b/c, newest first (date, day).
  final List<WorkoutSetRow> lastDays;
  final List<ProgramItemRow> program;
  final Map<String, String> exerciseNames;

  /// Newest set per exercise id.
  final Map<String, WorkoutSetRow> lastSets;
}

/// Drift access for Bugün. Reads are one snapshot re-read on any change to
/// the tables it touches; writes and their outbox rows share ONE
/// transaction.
@lazySingleton
class PanelLocalSource {
  PanelLocalSource(this._db, this._outbox);
  final AppDatabase _db;
  final OutboxQueue _outbox;

  /// [day], [weekStart] are `YYYY-MM-DD`.
  Stream<TodaySnapshot> watch({
    required String day,
    required String weekStart,
  }) async* {
    yield await _read(day, weekStart);
    final changes = _db.tableUpdates(
      TableUpdateQuery.onAllTables([
        _db.timeBlocks,
        _db.tasks,
        _db.projects,
        _db.courseDeadlines,
        _db.meals,
        _db.workoutSets,
        _db.programItems,
        _db.exercises,
      ]),
    );
    await for (final _ in changes) {
      yield await _read(day, weekStart);
    }
  }

  Future<TodaySnapshot> _read(String day, String weekStart) =>
      _db.transaction(() async {
        final blocks =
            await (_db.select(_db.timeBlocks)
                  ..where((t) => t.deletedAt.isNull() & t.date.equals(day))
                  ..orderBy([(t) => OrderingTerm.asc(t.start)]))
                .get();
        final projects = await (_db.select(
          _db.projects,
        )..where((t) => t.deletedAt.isNull())).get();
        final tasks =
            await (_db.select(_db.tasks)..where(
                  (t) =>
                      t.deletedAt.isNull() &
                      t.status.equals('done').not() &
                      t.dueDate.isNotNull() &
                      t.dueDate.isSmallerOrEqualValue(day),
                ))
                .get();
        final deadlines =
            await (_db.select(_db.courseDeadlines)
                  ..where(
                    (t) =>
                        t.deletedAt.isNull() &
                        t.status.equals('completed').not() &
                        t.date.isBiggerOrEqualValue(day),
                  )
                  ..orderBy([(t) => OrderingTerm.asc(t.date)])
                  ..limit(2))
                .get();
        final meals =
            await (_db.select(_db.meals)
                  ..where((t) => t.deletedAt.isNull() & t.date.equals(day))
                  ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
                .get();
        final weekSets =
            await (_db.selectOnly(_db.workoutSets, distinct: true)
                  ..addColumns([_db.workoutSets.date])
                  ..where(
                    _db.workoutSets.deletedAt.isNull() &
                        _db.workoutSets.date.isBiggerOrEqualValue(weekStart) &
                        _db.workoutSets.date.isSmallerOrEqualValue(day),
                  ))
                .map((r) => r.read(_db.workoutSets.date)!)
                .get();
        final lastDays =
            await (_db.select(_db.workoutSets)
                  ..where(
                    (t) => t.deletedAt.isNull() & t.day.isIn(['a', 'b', 'c']),
                  )
                  ..orderBy([
                    (t) => OrderingTerm.desc(t.date),
                    (t) => OrderingTerm.desc(t.createdAt),
                  ])
                  ..limit(1))
                .get();
        final program =
            await (_db.select(_db.programItems)
                  ..where((t) => t.deletedAt.isNull())
                  ..orderBy([(t) => OrderingTerm.asc(t.position)]))
                .get();
        final exercises = await (_db.select(
          _db.exercises,
        )..where((t) => t.deletedAt.isNull())).get();
        final sets =
            await (_db.select(_db.workoutSets)
                  ..where((t) => t.deletedAt.isNull())
                  ..orderBy([
                    (t) => OrderingTerm.desc(t.date),
                    (t) => OrderingTerm.desc(t.createdAt),
                  ]))
                .get();
        final lastSets = <String, WorkoutSetRow>{};
        for (final s in sets) {
          lastSets.putIfAbsent(s.exerciseId, () => s);
        }
        return TodaySnapshot(
          blocks: blocks,
          projectNames: {for (final p in projects) p.id: p.name},
          dueTasks: tasks,
          deadlines: deadlines,
          meals: meals,
          weekSetDates: weekSets.toSet(),
          lastDays: lastDays,
          program: program,
          exerciseNames: {for (final e in exercises) e.id: e.name},
          lastSets: lastSets,
        );
      });

  Future<TimeBlockRow?> findBlock(String id) => (_db.select(
    _db.timeBlocks,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<TaskRow?> findTask(String id) =>
      (_db.select(_db.tasks)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Writes [after] and queues the changed fields. False when unchanged.
  Future<bool> saveBlock(TimeBlockRow before, TimeBlockRow after) =>
      _save('time_block', after.id, wireData(before), wireData(after), () {
        return _db
            .into(_db.timeBlocks)
            .insertOnConflictUpdate(
              after.copyWith(syncStatus: SyncStatus.pending),
            );
      });

  Future<bool> saveTask(TaskRow before, TaskRow after) =>
      _save('task', after.id, wireData(before), wireData(after), () {
        return _db
            .into(_db.tasks)
            .insertOnConflictUpdate(
              after.copyWith(syncStatus: SyncStatus.pending),
            );
      });

  Future<bool> _save(
    String entity,
    String id,
    Map<String, Object?> before,
    Map<String, Object?> after,
    Future<void> Function() write,
  ) => _db.transaction(() async {
    final patch = {
      for (final e in after.entries)
        if (before[e.key] != e.value) e.key: e.value,
    };
    if (patch.isEmpty) return false;
    await write();
    await _outbox.enqueueUpsert(entity, id, patch);
    return true;
  });
}
