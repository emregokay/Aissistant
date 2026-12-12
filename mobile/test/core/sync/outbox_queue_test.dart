import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/outbox_op.dart';
import 'package:planlayici/core/storage/outbox_state.dart';
import 'package:planlayici/core/sync/outbox_queue.dart';

import '../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late OutboxQueue queue;

  Future<List<OutboxEntry>> rows() => db.select(db.outboxEntries).get();

  setUp(() {
    db = testDatabase();
    queue = OutboxQueue(db);
  });
  tearDown(() => db.close());

  group('OutboxQueue', () {
    test('coalesces upserts of one entity into one row', () async {
      expect(
        await queue.enqueueUpsert('task', 'a', {'title': 'x', 'area': 'work'}),
        EnqueueOutcome.queued,
      );
      expect(
        await queue.enqueueUpsert('task', 'a', {'title': 'y'}),
        EnqueueOutcome.coalesced,
      );
      await queue.enqueueUpsert('task', 'b', {'title': 'z'});
      final all = await rows();
      expect(all, hasLength(2));
      expect(jsonDecode(all.first.payload), {'title': 'y', 'area': 'work'});
    });

    test('create then delete of a never-synced row drops both', () async {
      await queue.enqueueUpsert('task', 'a', {'title': 'x'});
      expect(
        await queue.enqueueDelete('task', 'a', neverSynced: true),
        EnqueueOutcome.droppedLocal,
      );
      expect(await rows(), isEmpty);
    });

    test('delete of a synced row replaces its pending upsert', () async {
      await queue.enqueueUpsert('task', 'a', {'title': 'x'});
      await queue.enqueueDelete('task', 'a', neverSynced: false);
      final only = (await rows()).single;
      expect(only.op, OutboxOp.delete);
      expect(only.payload, '{}');
    });

    test('never merges into a row frozen in a batch', () async {
      await queue.enqueueUpsert('task', 'a', {'title': 'x'});
      await db
          .update(db.outboxEntries)
          .write(const OutboxEntriesCompanion(batchKey: Value('k')));
      await queue.enqueueUpsert('task', 'a', {'title': 'y'});
      expect(await rows(), hasLength(2));
      expect(
        await queue.enqueueDelete('task', 'a', neverSynced: true),
        isNot(EnqueueOutcome.droppedLocal),
        reason: 'the create may already be on the server',
      );
    });

    test('an edit re-arms a failed row', () async {
      await queue.enqueueUpsert('task', 'a', {'title': ''});
      await db
          .update(db.outboxEntries)
          .write(
            const OutboxEntriesCompanion(
              state: Value(OutboxState.failed),
              lastError: Value('x'),
            ),
          );
      await queue.enqueueUpsert('task', 'a', {'title': 'ok'});
      final only = (await rows()).single;
      expect(only.state, OutboxState.pending);
      expect(only.lastError, isNull);
    });

    test('counts rows by state', () async {
      await queue.enqueueUpsert('task', 'a', {'title': 'x'});
      expect(await queue.watchCount().first, 1);
      expect(await queue.watchCount(state: OutboxState.failed).first, 0);
    });
  });
}
