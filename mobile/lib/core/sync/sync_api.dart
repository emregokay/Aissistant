import 'package:planlayici/core/errors/result.dart';

/// One item of a `POST /sync/push` answer (contracts.md §Sync).
final class PushItemResult {
  const PushItemResult({
    required this.entity,
    required this.id,
    required this.status,
    this.code,
    this.version,
    this.record,
    this.errors,
  });

  factory PushItemResult.fromJson(Map<String, Object?> json) => PushItemResult(
    entity: json['entity']! as String,
    id: json['id']! as String,
    status: json['status']! as String,
    code: json['code'] as String?,
    version: (json['version'] as num?)?.toInt(),
    record: json['record'] as Map<String, Object?>?,
    errors: json['errors'] as Map<String, Object?>?,
  );

  final String entity;
  final String id;

  /// `applied` | `rejected`.
  final String status;

  /// `STALE_VERSION` | `VALIDATION_ERROR` | `NOT_FOUND` when rejected.
  final String? code;
  final int? version;
  final Map<String, Object?>? record;
  final Map<String, Object?>? errors;

  bool get applied => status == 'applied';
}

/// One change of a pull page.
typedef SyncChange = ({String entity, Map<String, Object?> record});

/// One `GET /sync/pull` page.
final class PullPage {
  const PullPage({
    required this.changes,
    required this.cursor,
    required this.hasMore,
  });

  factory PullPage.fromJson(Map<String, Object?> json) => PullPage(
    changes: [
      for (final c in json['changes']! as List<Object?>)
        if (c case {
          'entity': final String entity,
          'record': final Map<String, Object?> record,
        })
          (entity: entity, record: record),
    ],
    cursor: json['cursor'] as String?,
    hasMore: json['hasMore'] == true,
  );

  final List<SyncChange> changes;
  final String? cursor;
  final bool hasMore;
}

/// The two sync endpoints. Only `SyncEngine` calls it.
abstract interface class SyncApi {
  Future<Result<List<PushItemResult>>> push(
    List<Map<String, Object?>> mutations, {
    required String idempotencyKey,
  });

  Future<Result<PullPage>> pull({String? cursor, int limit = 200});
}
