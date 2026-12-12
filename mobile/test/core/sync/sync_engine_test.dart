import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/outbox_state.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/sync/outbox_queue.dart';
import 'package:planlayici/core/sync/sync_api.dart';
import 'package:planlayici/core/sync/sync_engine.dart';
import 'package:planlayici/core/sync/sync_state.dart';
import 'package:planlayici/features/tasks/data/sources/task_local_source.dart';

import '../../fakes/fake_sync_api.dart';
import '../../fakes/fixed_ids.dart';
import '../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late FakeSyncApi api;
  late SyncEngine engine;
  late TaskLocalSource tasks;
  final now = DateTime.utc(2026, 12, 12, 9);

  TaskRow row(String id, {String title = 'local', int version = 0}) => TaskRow(
    id: id,
    version: version,
    createdAt: now,
    updatedAt: now,
    syncStatus: SyncStatus.pending,
    title: title,
    area: 'work',
    priority: 'medium',
    status: 'todo',
  );

  Future<TaskRow?> find(String id) => tasks.find(id);
  Future<List<OutboxEntry>> outbox() => db.select(db.outboxEntries).get();

  setUp(() {
    db = testDatabase();
    api = FakeSyncApi();
    engine = SyncEngine(db, api, FixedIds())..setEnabled(enabled: true);
    tasks = TaskLocalSource(db, OutboxQueue(db));
  });
  tearDown(() => db.close());

  group('SyncEngine', () {
    test('pushes before it pulls and stores the server copy', () async {
      await tasks.save(after: row('a'));
      await engine.sync();
      expect(api.calls, ['push', 'pull']);
      final sent = api.pushes.single.mutations.single;
      expect(sent['op'], 'upsert');
      expect(sent.containsKey('baseVersion'), isFalse);
      expect((sent['data']! as Map)['title'], 'local');
      expect((sent['data']! as Map).containsKey('syncStatus'), isFalse);
      final stored = await find('a');
      expect(stored!.version, 1);
      expect(stored.syncStatus, SyncStatus.synced);
      expect(await outbox(), isEmpty);
      expect(engine.state.value, isA<SyncIdle>());
    });

    test('pulls with the cursor until hasMore is false', () async {
      api.pages.addAll([
        PullPage(
          changes: [(entity: 'task', record: FakeSyncApi.record('p1'))],
          cursor: '5',
          hasMore: true,
        ),
        PullPage(
          changes: [
            (entity: 'task', record: FakeSyncApi.record('p2')),
            (entity: 'unknown_entity', record: {'id': 'x'}),
          ],
          cursor: '9',
          hasMore: false,
        ),
      ]);
      await engine.sync();
      expect(api.pulls, [null, '5']);
      expect(await find('p1'), isNotNull);
      expect(await find('p2'), isNotNull);

      await engine.sync();
      expect(api.pulls.last, '9', reason: 'the stored cursor is reused');
    });

    test('a pulled tombstone soft-deletes the local row', () async {
      api.pages.add(
        PullPage(
          changes: [
            (
              entity: 'task',
              record: FakeSyncApi.record(
                't',
                version: 3,
                deletedAt: '2026-12-02T10:00:00.000Z',
              ),
            ),
          ],
          cursor: '1',
          hasMore: false,
        ),
      );
      await engine.sync();
      expect((await find('t'))!.deletedAt, isNotNull);
    });

    test('pull never overwrites a row with queued local edits', () async {
      await tasks.save(after: row('a', version: 2, title: 'mine'));
      api
        ..pushAnswers.add(const NetworkFailure())
        ..pages.add(
          PullPage(
            changes: [
              (entity: 'task', record: FakeSyncApi.record('a', version: 3)),
            ],
            cursor: '1',
            hasMore: false,
          ),
        );
      await engine.sync(); // push fails → no pull in this run
      expect(api.calls, ['push']);
      expect((await find('a'))!.title, 'mine');
    });

    test(
      'STALE_VERSION: server copy replaces local, edit kept as note',
      () async {
        final base = row('a', version: 2, title: 'base');
        await db.into(db.tasks).insert(base.copyWith(syncStatus: .synced));
        await tasks.save(
          before: base,
          after: base.copyWith(title: 'mine'),
        );
        api.pushAnswers.add(
          (List<Map<String, Object?>> m) => [
            PushItemResult(
              entity: 'task',
              id: 'a',
              status: 'rejected',
              code: 'STALE_VERSION',
              version: 3,
              record: FakeSyncApi.record(
                'a',
                version: 3,
                data: {'title': 'theirs'},
              ),
            ),
          ],
        );
        await engine.sync();
        expect(api.pushes.single.mutations.single['baseVersion'], 2);
        final stored = await find('a');
        expect(stored!.title, 'theirs');
        expect(stored.version, 3);
        expect(stored.syncStatus, SyncStatus.synced);
        expect(await outbox(), isEmpty);
        final note = await db.select(db.syncConflicts).getSingle();
        expect(note.localJson, contains('mine'));
      },
    );

    test('a retried batch reuses its Idempotency-Key and body', () async {
      await tasks.save(after: row('a'));
      await tasks.save(after: row('b'));
      api.pushAnswers.add(const TimeoutFailure());
      await engine.sync();
      expect(engine.state.value, isA<SyncError>());
      expect((await outbox()).every((o) => o.attempts == 1), isTrue);

      // A new local edit while the batch is unconfirmed stays out of it.
      await tasks.save(after: row('c'));
      await engine.sync(force: true);
      expect(api.pushes, hasLength(3));
      expect(api.pushes[1].key, api.pushes[0].key);
      expect(
        jsonEncode(api.pushes[1].mutations),
        jsonEncode(api.pushes[0].mutations),
      );
      expect(api.pushes[2].key, isNot(api.pushes[0].key));
      expect(api.pushes[2].mutations.single['id'], 'c');
      expect(await outbox(), isEmpty);
    });

    test('backoff skips an unforced retry until it is due', () async {
      await tasks.save(after: row('a'));
      api.pushAnswers.add(const NetworkFailure());
      await engine.sync();
      await engine.sync();
      expect(api.pushes, hasLength(1));
    });

    test(
      'VALIDATION_ERROR stays visible as failed and is not resent',
      () async {
        await tasks.save(after: row('a'));
        api.pushAnswers.add(
          (List<Map<String, Object?>> m) => [
            const PushItemResult(
              entity: 'task',
              id: 'a',
              status: 'rejected',
              code: 'VALIDATION_ERROR',
              errors: {
                'formErrors': <String>[],
                'fieldErrors': {
                  'data.title': ['too short'],
                },
              },
            ),
          ],
        );
        await engine.sync();
        final failed = (await outbox()).single;
        expect(failed.state, OutboxState.failed);
        expect(failed.lastError, contains('data.title'));
        expect((await find('a'))!.syncStatus, SyncStatus.failed);
        expect(engine.state.value, isA<SyncIdle>());
        expect((engine.state.value as SyncIdle).failed, 1);

        await engine.sync(force: true);
        expect(api.pushes, hasLength(1), reason: 'failed rows are not retried');

        // Editing the task re-arms the row.
        final current = (await find('a'))!;
        await tasks.save(
          before: current,
          after: current.copyWith(title: 'ok'),
        );
        expect((await outbox()).single.state, OutboxState.pending);
        await engine.sync();
        expect(api.pushes, hasLength(2));
        expect(await outbox(), isEmpty);
      },
    );

    test('splits the outbox into batches of at most 100', () async {
      for (var i = 0; i < 150; i++) {
        await tasks.save(after: row('t$i'));
      }
      await engine.sync();
      expect(api.pushes.map((p) => p.mutations.length), [100, 50]);
      expect(api.pushes[0].key, isNot(api.pushes[1].key));
    });

    test('NOT_FOUND drops the outbox row', () async {
      await db.into(db.tasks).insert(row('a', version: 1));
      await tasks.delete(row('a', version: 1), now);
      api.pushAnswers.add(
        (List<Map<String, Object?>> m) => [
          const PushItemResult(
            entity: 'task',
            id: 'a',
            status: 'rejected',
            code: 'NOT_FOUND',
          ),
        ],
      );
      await engine.sync();
      expect(api.pushes.single.mutations.single['op'], 'delete');
      expect(await outbox(), isEmpty);
    });

    test('an unauthorized push pauses and keeps the batch', () async {
      await tasks.save(after: row('a'));
      api.pushAnswers.add(const UnauthorizedFailure());
      await engine.sync();
      expect(engine.state.value, isA<SyncPaused>());
      expect((await outbox()).single.batchKey, isNotNull);
    });

    test('is single-flight and paused when disabled', () async {
      final first = engine.sync();
      final second = engine.sync();
      expect(identical(first, second), isTrue);
      await first;

      engine.setEnabled(enabled: false);
      api.calls.clear();
      await engine.sync();
      expect(api.calls, isEmpty);
      expect(engine.state.value, isA<SyncPaused>());
    });
  });
}
