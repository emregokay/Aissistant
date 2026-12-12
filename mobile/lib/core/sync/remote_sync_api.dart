import 'package:injectable/injectable.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/network/api_client.dart';
import 'package:planlayici/core/sync/sync_api.dart';

/// `POST /sync/push` and `GET /sync/pull` over [ApiClient].
@LazySingleton(as: SyncApi)
class RemoteSyncApi implements SyncApi {
  RemoteSyncApi(this._client);
  final ApiClient _client;

  @override
  Future<Result<List<PushItemResult>>> push(
    List<Map<String, Object?>> mutations, {
    required String idempotencyKey,
  }) => _client.post(
    '/sync/push',
    body: {'mutations': mutations},
    idempotencyKey: idempotencyKey,
    decode: (json) => [
      for (final r in (json! as Map<String, Object?>)['results']! as List)
        PushItemResult.fromJson(r as Map<String, Object?>),
    ],
  );

  @override
  Future<Result<PullPage>> pull({String? cursor, int limit = 200}) =>
      _client.get(
        '/sync/pull',
        query: {'cursor': ?cursor, 'limit': limit},
        decode: (json) => PullPage.fromJson(json! as Map<String, Object?>),
      );
}
