import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:planlayici/core/storage/app_database.dart';

/// In-memory database; one per test.
AppDatabase testDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase.forTesting(NativeDatabase.memory());
}
