@Tags(['integration'])
library;

import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planlayici/core/auth/session_signals.dart';
import 'package:planlayici/core/auth/token_store.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/network/api_client.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/secure_store.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/sync/outbox_queue.dart';
import 'package:planlayici/core/sync/remote_sync_api.dart';
import 'package:planlayici/core/sync/sync_engine.dart';
import 'package:planlayici/core/sync/sync_state.dart';
import 'package:planlayici/core/utils/id_generator.dart';
import 'package:planlayici/features/tasks/data/repositories/task_repository_impl.dart';
import 'package:planlayici/features/tasks/data/sources/task_local_source.dart';
import 'package:planlayici/features/tasks/domain/entities/task.dart';
import 'package:planlayici/features/tasks/domain/entities/task_draft.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';

import '../helpers/test_db.dart';

/// Round trip against a running backend with the dev key:
/// device A creates a task → push; device B (empty store) pulls it back.
///
///   DEV_API_KEY=… [API_BASE_URL=http://127.0.0.1:3000] \
///     flutter test --tags integration
void main() {
  final key = Platform.environment['DEV_API_KEY'];
  final base =
      Platform.environment['API_BASE_URL'] ?? 'http://127.0.0.1:3000';

  ({AppDatabase db, SyncEngine engine, TaskRepositoryImpl repo}) device() {
    final db = testDatabase();
    final ids = IdGenerator();
    final api = ApiClient.build(
      baseUrl: '$base/api/v1',
      tokens: TokenStore(SecureStore()),
      signals: SessionSignals(),
      ids: ids,
      devApiKey: key,
    );
    final engine = SyncEngine(db, RemoteSyncApi(api), ids)
      ..setEnabled(enabled: true);
    final repo = TaskRepositoryImpl(
      TaskLocalSource(db, OutboxQueue(db)),
      engine,
      ids,
    );
    return (db: db, engine: engine, repo: repo);
  }

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'push a task with X-Api-Key, pull it back on a fresh device',
    () async {
      final a = device();
      final title = 'round-trip ${clock.now().toIso8601String()}';
      final created = await a.repo.create(
        TaskDraft(
          title: title,
          priority: TaskPriority.high,
          dueDate: DateTime(2026, 12, 31),
        ),
      );
      final id = (created as Ok<Task>).value.id;

      await a.engine.sync();
      expect(a.engine.state.value, isA<SyncIdle>());
      final pushed = (await a.repo.find(id) as Ok<Task?>).value!;
      expect(pushed.syncStatus, SyncStatus.synced);

      final b = device();
      await b.engine.sync();
      expect(b.engine.state.value, isA<SyncIdle>());
      final pulled = (await b.repo.find(id) as Ok<Task?>).value;
      expect(pulled, isNotNull);
      expect(pulled!.title, title);
      expect(pulled.priority, TaskPriority.high);
      expect(pulled.dueDate, DateTime(2026, 12, 31));

      // Clean up on the server through the same path: delete → push.
      await b.repo.delete(id);
      await b.engine.sync();
      expect(b.engine.state.value, isA<SyncIdle>());
      await a.db.close();
      await b.db.close();
    },
    skip: key == null ? 'DEV_API_KEY not set (needs a running backend)' : null,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
