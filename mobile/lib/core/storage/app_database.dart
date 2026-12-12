import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:planlayici/core/storage/converters.dart';
import 'package:planlayici/core/storage/outbox_op.dart';
import 'package:planlayici/core/storage/outbox_state.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/storage/tables/body_measurements.dart';
import 'package:planlayici/core/storage/tables/course_deadlines.dart';
import 'package:planlayici/core/storage/tables/course_topics.dart';
import 'package:planlayici/core/storage/tables/daily_check_ins.dart';
import 'package:planlayici/core/storage/tables/exercises.dart';
import 'package:planlayici/core/storage/tables/meals.dart';
import 'package:planlayici/core/storage/tables/notes.dart';
import 'package:planlayici/core/storage/tables/outbox_entries.dart';
import 'package:planlayici/core/storage/tables/program_items.dart';
import 'package:planlayici/core/storage/tables/projects.dart';
import 'package:planlayici/core/storage/tables/sync_conflicts.dart';
import 'package:planlayici/core/storage/tables/sync_meta.dart';
import 'package:planlayici/core/storage/tables/tasks.dart';
import 'package:planlayici/core/storage/tables/time_blocks.dart';
import 'package:planlayici/core/storage/tables/weekly_goals.dart';
import 'package:planlayici/core/storage/tables/weeks.dart';
import 'package:planlayici/core/storage/tables/workout_sets.dart';

part 'app_database.g.dart';

/// The one local database: every syncable entity of contracts.md, the outbox
/// and the sync bookkeeping tables.
@DriftDatabase(
  tables: [
    Weeks,
    TimeBlocks,
    DailyCheckIns,
    WeeklyGoals,
    Projects,
    Tasks,
    CourseDeadlines,
    CourseTopics,
    Exercises,
    ProgramItems,
    WorkoutSets,
    Meals,
    BodyMeasurements,
    Notes,
    OutboxEntries,
    SyncMeta,
    SyncConflicts,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Opens `app.sqlite` in the support directory on a background isolate.
  AppDatabase()
    : super(
        driftDatabase(
          name: 'app',
          native: const DriftNativeOptions(
            shareAcrossIsolates: true,
            databaseDirectory: getApplicationSupportDirectory,
          ),
        ),
      );

  /// Tests: `AppDatabase.forTesting(NativeDatabase.memory())`.
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 1;

  /// Wire entity name → table. The sync engine works through this map only.
  Map<String, TableInfo<Table, DataClass>> get syncTables => {
    'week': weeks,
    'time_block': timeBlocks,
    'daily_check_in': dailyCheckIns,
    'weekly_goal': weeklyGoals,
    'project': projects,
    'task': tasks,
    'course_deadline': courseDeadlines,
    'course_topic': courseTopics,
    'exercise': exercises,
    'program_item': programItems,
    'workout_set': workoutSets,
    'meal': meals,
    'body_measurement': bodyMeasurements,
    'note': notes,
  };

  /// Every user-scoped table; `StorageWiper.wipeUserData()` clears them.
  List<TableInfo<Table, Object?>> get userTables => [
    ...syncTables.values,
    outboxEntries,
    syncMeta,
    syncConflicts,
  ];
}
