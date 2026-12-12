import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/tables/sync_columns.dart';

/// Syncable entity `meal` (contracts.md §Syncable entities).
@DataClassName('MealRow')
class Meals extends Table with SyncColumns {
  TextColumn get date => text()();
  TextColumn get meal => text()();
  @JsonKey('text')
  TextColumn get mealText => text().named('text')();
  RealColumn get proteinG => real().nullable()();
  IntColumn get kcal => integer().nullable()();
  TextColumn get note => text().nullable()();
}
