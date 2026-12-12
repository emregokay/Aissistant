import 'dart:convert';

import 'package:drift/drift.dart';

/// Instants are stored as UTC epoch milliseconds and travel as ISO 8601.
class InstantConverter extends TypeConverter<DateTime, int> {
  const InstantConverter();

  @override
  DateTime fromSql(int fromDb) =>
      DateTime.fromMillisecondsSinceEpoch(fromDb, isUtc: true);

  @override
  int toSql(DateTime value) => value.toUtc().millisecondsSinceEpoch;
}

/// `note.tags`: a JSON array of strings in one TEXT column.
class StringListConverter extends TypeConverter<List<String>, String> {
  const StringListConverter();

  @override
  List<String> fromSql(String fromDb) => switch (jsonDecode(fromDb)) {
    final List<Object?> list => [for (final v in list) '$v'],
    _ => const <String>[],
  };

  @override
  String toSql(List<String> value) => jsonEncode(value);
}
