import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planlayici/core/auth/auth_state.dart';
import 'package:planlayici/core/auth/dev_access.dart';
import 'package:planlayici/core/auth/session_manager_impl.dart';
import 'package:planlayici/core/auth/session_signals.dart';
import 'package:planlayici/core/auth/token_store.dart';
import 'package:planlayici/core/network/api_client.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/secure_store.dart';
import 'package:planlayici/core/storage/storage_wiper.dart';
import 'package:planlayici/core/sync/sync_engine.dart';
import 'package:planlayici/core/sync/sync_state.dart';

import '../../fakes/fake_sync_api.dart';
import '../../fakes/fixed_ids.dart';
import '../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late FakeSyncApi syncApi;
  late SyncEngine engine;
  late SessionManagerImpl session;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    db = testDatabase();
    syncApi = FakeSyncApi();
    engine = SyncEngine(db, syncApi, FixedIds());
    final secure = SecureStore();
    final tokens = TokenStore(secure);
    final signals = SessionSignals();
    session = SessionManagerImpl(
      ApiClient.build(
        baseUrl: 'http://api.test/api/v1',
        tokens: tokens,
        signals: signals,
        ids: FixedIds(),
      ),
      tokens,
      signals,
      StorageWiper(db, secure),
      engine,
      const DevAccess('pdk_test-only-key-0123456789abcdefghijkl'),
    );
  });

  tearDown(() => db.close());

  // Regression: the state used to be published before the engine was enabled,
  // so SyncTriggers' immediate sync() hit a disabled engine and stayed paused.
  test(
    'a listener that syncs on Authenticated finds the engine enabled',
    () async {
      Future<void>? run;
      session.state.addListener(() {
        if (session.state.value is Authenticated) run = engine.sync();
      });

      await session.resolve();
      await run;

      expect(session.state.value, isA<Authenticated>());
      expect(syncApi.pulls, isNotEmpty);
      expect(engine.state.value, isA<SyncIdle>());
    },
  );
}
