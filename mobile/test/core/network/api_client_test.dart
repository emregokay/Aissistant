import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planlayici/core/auth/session_bundle.dart';
import 'package:planlayici/core/auth/session_signals.dart';
import 'package:planlayici/core/auth/token_store.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/network/api_client.dart';
import 'package:planlayici/core/storage/secure_store.dart';

import '../../fakes/fixed_ids.dart';

typedef Handler = ResponseBody Function(RequestOptions o);

/// Scripted transport: records every request.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);
  final Handler handler;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody json(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

Map<String, Object?> bundle(String access) => {
  'user': {'id': 'u1', 'username': 'owner'},
  'tokenDelivery': 'json',
  'accessToken': access,
  'refreshToken': 'r-$access',
  'accessTokenExpiresAt': '2099-01-01T00:00:00.000Z',
};

void main() {
  late TokenStore tokens;
  late SessionSignals signals;
  var rejected = 0;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    tokens = TokenStore(SecureStore());
    signals = SessionSignals();
    rejected = 0;
    signals.rejected.listen((_) => rejected++);
  });

  ApiClient client(FakeAdapter adapter, {String? devKey}) => ApiClient.build(
    baseUrl: 'http://api.test/api/v1',
    tokens: tokens,
    signals: signals,
    ids: FixedIds(),
    devApiKey: devKey,
    adapter: adapter,
  );

  Future<void> signIn(String access) =>
      tokens.save(SessionBundle.fromJson(bundle(access)));

  group('ApiClient', () {
    test('dev key without tokens; never together with a bearer', () async {
      final adapter = FakeAdapter((_) => json(200, {'data': 1}));
      final api = client(adapter, devKey: 'dev-key');
      await api.get('/me', decode: (j) => j);
      expect(adapter.requests.last.headers['X-Api-Key'], 'dev-key');
      expect(adapter.requests.last.headers['Authorization'], isNull);

      await signIn('a1');
      await api.get('/me', decode: (j) => j);
      expect(adapter.requests.last.headers['Authorization'], 'Bearer a1');
      expect(adapter.requests.last.headers['X-Api-Key'], isNull);
    });

    test('writes carry an Idempotency-Key; a given key is kept', () async {
      final adapter = FakeAdapter((_) => json(200, {'data': null}));
      final api = client(adapter);
      await api.post('/x', decode: (j) => j);
      expect(adapter.requests.last.headers['Idempotency-Key'], isNotNull);
      await api.post('/x', idempotencyKey: 'k1', decode: (j) => j);
      expect(adapter.requests.last.headers['Idempotency-Key'], 'k1');
    });

    test('TOKEN_EXPIRED refreshes once and replays the request', () async {
      await signIn('old');
      final adapter = FakeAdapter((o) {
        if (o.path == '/auth/refresh') {
          return json(200, {'data': bundle('new')});
        }
        if (o.headers['Authorization'] == 'Bearer old') {
          return json(401, {
            'error': {'code': 'TOKEN_EXPIRED', 'message': 'x'},
          });
        }
        return json(200, {'data': 'ok'});
      });
      final result = await client(adapter).get('/me', decode: (j) => j);
      expect((result as Ok).value, 'ok');
      expect(adapter.requests.map((r) => r.path), [
        '/me',
        '/auth/refresh',
        '/me',
      ]);
      expect(adapter.requests.last.headers['Authorization'], 'Bearer new');
      expect(await tokens.refreshToken(), 'r-new');
    });

    test('a rejected refresh ends the session', () async {
      await signIn('old');
      final adapter = FakeAdapter((o) {
        if (o.path == '/auth/refresh') {
          return json(401, {
            'error': {'code': 'REFRESH_TOKEN_REUSED', 'message': 'x'},
          });
        }
        return json(401, {
          'error': {'code': 'TOKEN_EXPIRED', 'message': 'x'},
        });
      });
      final result = await client(adapter).get('/me', decode: (j) => j);
      expect((result as Err).failure, isA<UnauthorizedFailure>());
      await Future<void>.delayed(Duration.zero);
      expect(rejected, 1);
      expect(await tokens.refreshToken(), isNull);
    });

    test('maps the error envelope to failures', () async {
      final adapter = FakeAdapter(
        (_) => json(400, {
          'error': {
            'code': 'VALIDATION_ERROR',
            'message': 'x',
            'details': {
              'formErrors': <String>[],
              'fieldErrors': {
                'mutations.0.id': ['Geçersiz UUID'],
              },
            },
          },
        }),
      );
      final result = await client(adapter).post('/sync/push', decode: (j) => j);
      final failure = (result as Err).failure as ValidationFailure;
      expect(failure.fields['mutations.0.id'], ['Geçersiz UUID']);
    });
  });
}
