import 'package:drift/drift.dart';
import 'package:planlayici/core/storage/outbox_op.dart';
import 'package:planlayici/core/storage/outbox_state.dart';

/// The one write queue. FIFO by [seq]; at most one unbatched row per entity
/// (later writes coalesce into it).
@DataClassName('OutboxEntry')
class OutboxEntries extends Table {
  IntColumn get seq => integer().autoIncrement()();

  /// Wire entity name, e.g. `task`.
  TextColumn get entity => text()();
  TextColumn get entityId => text()();
  TextColumn get op => textEnum<OutboxOp>()();

  /// JSON object of the changed fields (full record on create, `{}` on
  /// delete).
  TextColumn get payload => text()();

  /// UTC epoch ms.
  IntColumn get createdAt => integer()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  IntColumn get nextAttemptAt => integer().nullable()();
  TextColumn get lastError => text().nullable()();
  TextColumn get state =>
      textEnum<OutboxState>().withDefault(Constant(OutboxState.pending.name))();

  /// Idempotency-Key of the push batch this row was frozen into; reused on
  /// every retry of that batch.
  TextColumn get batchKey => text().nullable()();

  /// The exact mutation JSON sent with [batchKey], so a retry repeats the
  /// same body.
  TextColumn get sentJson => text().nullable()();
}
