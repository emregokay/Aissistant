import 'package:drift/drift.dart';

/// Converts drift data classes to and from contracts.md record JSON:
/// instants as ISO 8601 strings, measures as JSON numbers, `tags` as a list.
class WireSerializer extends ValueSerializer {
  const WireSerializer();

  static Type _t<T>() => T;

  @override
  T fromJson<T>(dynamic json) {
    if (json == null) return null as T;
    if (T == DateTime || T == _t<DateTime?>()) {
      final parsed = json is int
          ? DateTime.fromMillisecondsSinceEpoch(json, isUtc: true)
          : DateTime.parse(json as String).toUtc();
      return parsed as T;
    }
    if (T == double || T == _t<double?>()) return (json as num).toDouble() as T;
    if (T == int || T == _t<int?>()) return (json as num).toInt() as T;
    if (T == _t<List<String>>() || T == _t<List<String>?>()) {
      return [for (final v in json as List<Object?>) '$v'] as T;
    }
    return json as T;
  }

  @override
  dynamic toJson<T>(T value) => switch (value) {
    final DateTime d => d.toUtc().toIso8601String(),
    _ => value,
  };
}

/// System fields the client never sends in `data`.
const systemFields = {
  'id',
  'version',
  'createdAt',
  'updatedAt',
  'deletedAt',
  'syncStatus',
};

/// The client-writable fields of [row] in wire shape.
Map<String, Object?> wireData(DataClass row) {
  final json = row.toJson(serializer: const WireSerializer())
    ..removeWhere((key, _) => systemFields.contains(key));
  return json.cast<String, Object?>();
}
