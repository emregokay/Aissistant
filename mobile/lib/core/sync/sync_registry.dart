import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/app_database.dart';

typedef RowFromJson = DataClass Function(
  Map<String, dynamic> json, {
  ValueSerializer? serializer,
});

/// Wire entity name → drift data-class decoder. Keys equal
/// `AppDatabase.syncTables`.
const Map<String, RowFromJson> syncDecoders = {
  'week': WeekRow.fromJson,
  'time_block': TimeBlockRow.fromJson,
  'daily_check_in': DailyCheckInRow.fromJson,
  'weekly_goal': WeeklyGoalRow.fromJson,
  'project': ProjectRow.fromJson,
  'task': TaskRow.fromJson,
  'course_deadline': CourseDeadlineRow.fromJson,
  'course_topic': CourseTopicRow.fromJson,
  'exercise': ExerciseRow.fromJson,
  'program_item': ProgramItemRow.fromJson,
  'workout_set': WorkoutSetRow.fromJson,
  'meal': MealRow.fromJson,
  'body_measurement': BodyMeasurementRow.fromJson,
  'note': NoteRow.fromJson,
};
