import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/sync/outbox_queue.dart';
import 'package:planlayici/core/sync/sync_engine.dart';
import 'package:planlayici/features/panel/data/repositories/panel_repository_impl.dart';
import 'package:planlayici/features/panel/data/sources/panel_local_source.dart';

import '../../../fakes/fake_sync_api.dart';
import '../../../fakes/fixed_ids.dart';
import '../../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late PanelRepositoryImpl repo;
  final morning = DateTime(2026, 12, 17, 8);

  setUp(() {
    db = testDatabase();
    final ids = FixedIds();
    repo = PanelRepositoryImpl(
      PanelLocalSource(db, OutboxQueue(db)),
      SyncEngine(db, FakeSyncApi(), ids),
      ids,
    );
  });
  tearDown(() => db.close());

  test("logWeight adds today's reading, then updates the same one", () async {
    final first = await withClock(
      Clock.fixed(morning),
      () => repo.logWeight(78.4),
    );
    expect(first, isA<Ok<void>>());
    final row = (await db.select(db.bodyMeasurements).get()).single;
    expect((row.date, row.weightKg), ('2026-12-17', 78.4));
    expect(row.syncStatus, SyncStatus.pending);
    final queued = (await db.select(db.outboxEntries).get()).last;
    expect(queued.entity, 'body_measurement');
    expect(jsonDecode(queued.payload), containsPair('date', '2026-12-17'));

    await withClock(
      Clock.fixed(morning.add(const Duration(hours: 2))),
      () => repo.logWeight(78.1),
    );
    final rows = await db.select(db.bodyMeasurements).get();
    expect(rows.single.id, row.id);
    expect(rows.single.weightKg, 78.1);
    final last = (await db.select(db.outboxEntries).get()).last;
    expect(jsonDecode(last.payload), containsPair('weightKg', 78.1));
  });
}
