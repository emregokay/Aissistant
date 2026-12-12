import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/sync/sync_api.dart';

/// One recorded push call.
typedef PushCall = ({String key, List<Map<String, Object?>> mutations});

/// Hand-written fake of the two sync endpoints.
class FakeSyncApi implements SyncApi {
  final pushes = <PushCall>[];
  final pulls = <String?>[];
  final calls = <String>[];

  /// Per push call: a failure, or a function building per-item results.
  final pushAnswers = <Object>[];

  /// Pull pages served in order; an empty list answers "no changes".
  final pages = <Object>[];

  /// Server versions by id, for the default "applied" answer.
  final versions = <String, int>{};

  @override
  Future<Result<List<PushItemResult>>> push(
    List<Map<String, Object?>> mutations, {
    required String idempotencyKey,
  }) async {
    calls.add('push');
    pushes.add((key: idempotencyKey, mutations: mutations));
    final answer = pushAnswers.isEmpty ? null : pushAnswers.removeAt(0);
    if (answer is Failure) return Err(answer);
    if (answer is List<PushItemResult> Function(List<Map<String, Object?>>)) {
      return Ok(answer(mutations));
    }
    return Ok([for (final m in mutations) applied(m)]);
  }

  /// The default answer: applied with the next version and an echo record.
  PushItemResult applied(Map<String, Object?> m) {
    final id = m['id']! as String;
    final version = (versions[id] ?? 0) + 1;
    versions[id] = version;
    return PushItemResult(
      entity: m['entity']! as String,
      id: id,
      status: 'applied',
      version: version,
      record: m['op'] == 'delete'
          ? null
          : record(
              id,
              version: version,
              data: m['data']! as Map<String, Object?>,
            ),
    );
  }

  @override
  Future<Result<PullPage>> pull({String? cursor, int limit = 200}) async {
    calls.add('pull');
    pulls.add(cursor);
    final page = pages.isEmpty ? null : pages.removeAt(0);
    if (page is Failure) return Err(page);
    if (page is PullPage) return Ok(page);
    return Ok(PullPage(changes: const [], cursor: cursor, hasMore: false));
  }

  /// A server task record.
  static Map<String, Object?> record(
    String id, {
    int version = 1,
    Map<String, Object?> data = const {},
    String? deletedAt,
  }) => {
    'id': id,
    'version': version,
    'createdAt': '2026-12-01T10:00:00.000Z',
    'updatedAt': '2026-12-01T10:00:00.000Z',
    'deletedAt': deletedAt,
    'title': 'server',
    'area': 'work',
    'projectId': null,
    'priority': 'medium',
    'dueDate': null,
    'status': 'todo',
    'completedAt': null,
    'note': null,
    ...data,
  };
}
