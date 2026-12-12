import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/outbox_op.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/sync/outbox_queue.dart';
import 'package:planlayici/core/sync/sync_engine.dart';
import 'package:planlayici/features/tasks/data/repositories/task_repository_impl.dart';
import 'package:planlayici/features/tasks/data/sources/task_local_source.dart';
import 'package:planlayici/features/tasks/domain/entities/task.dart';
import 'package:planlayici/features/tasks/domain/entities/task_area.dart';
import 'package:planlayici/features/tasks/domain/entities/task_draft.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';

import '../../../../fakes/fake_sync_api.dart';
import '../../../../fakes/fixed_ids.dart';
import '../../../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late TaskRepositoryImpl repo;
  final now = DateTime.utc(2026, 12, 12, 9, 30);

  Future<List<OutboxEntry>> outbox() => db.select(db.outboxEntries).get();

  setUp(() {
    db = testDatabase();
    final ids = FixedIds();
    repo = TaskRepositoryImpl(
      TaskLocalSource(db, OutboxQueue(db)),
      SyncEngine(db, FakeSyncApi(), ids),
      ids,
    );
  });
  tearDown(() => db.close());

  group('TaskRepositoryImpl', () {
    test('create writes the row and a full upsert in one go', () async {
      final result = await withClock(
        Clock.fixed(now),
        () => repo.create(
          TaskDraft(
            title: ' Rapor ',
            area: TaskArea.course,
            priority: TaskPriority.high,
            dueDate: DateTime(2026, 12, 20),
          ),
        ),
      );
      final task = (result as Ok<Task>).value;
      expect(task.syncStatus, SyncStatus.pending);
      expect(RegExp('^[0-9a-f-]{14}7').hasMatch(task.id), isTrue);
      final row = (await outbox()).single;
      expect(row.op, OutboxOp.upsert);
      expect(jsonDecode(row.payload), {
        'title': 'Rapor',
        'area': 'course',
        'projectId': null,
        'priority': 'high',
        'dueDate': '2026-12-20',
        'status': 'todo',
        'completedAt': null,
        'note': null,
      });
    });

    test('an empty title is a ValidationFailure, nothing stored', () async {
      final result = await repo.create(const TaskDraft(title: '  '));
      expect((result as Err).failure, isA<ValidationFailure>());
      expect(await outbox(), isEmpty);
    });

    test('completing coalesces into the pending create', () async {
      final task =
          (await repo.create(const TaskDraft(title: 'a')) as Ok<Task>).value;
      await withClock(
        Clock.fixed(now),
        () => repo.setDone(task.id, done: true),
      );
      final payload = jsonDecode((await outbox()).single.payload) as Map;
      expect(payload['status'], 'done');
      expect(payload['completedAt'], '2026-12-12T09:30:00.000Z');
    });

    test('deleting a never-synced task removes it outright', () async {
      final task =
          (await repo.create(const TaskDraft(title: 'a')) as Ok<Task>).value;
      await repo.delete(task.id);
      expect(await outbox(), isEmpty);
      expect(await repo.watchAll().first, isEmpty);
    });
  });
}
