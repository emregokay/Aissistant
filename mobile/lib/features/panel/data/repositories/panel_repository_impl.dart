import 'package:clock/clock.dart';
import 'package:injectable/injectable.dart';
import 'package:planlayici/core/errors/error_mapper.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/core/storage/app_database.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/sync/sync_engine.dart';
import 'package:planlayici/core/sync/sync_state.dart';
import 'package:planlayici/core/utils/date_only.dart';
import 'package:planlayici/core/utils/id_generator.dart';
import 'package:planlayici/features/panel/data/mappers/today_board_mapper.dart';
import 'package:planlayici/features/panel/data/sources/panel_local_source.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/domain/repositories/panel_repository.dart';

@LazySingleton(as: PanelRepository)
class PanelRepositoryImpl implements PanelRepository {
  PanelRepositoryImpl(this._local, this._sync, this._ids);
  final PanelLocalSource _local;
  final SyncEngine _sync;
  final IdGenerator _ids;

  @override
  Stream<TodayBoard> watchBoard(DateTime day) {
    final today = DateOnly.of(day);
    final weekStart = weekStartOf(today);
    String wire(DateTime d) => DateOnly.toWire(d);
    return _local
        .watch(
          day: wire(today),
          weekStart: wire(weekStart),
          weekEnd: wire(DateOnly.addDays(weekStart, 6)),
          mealsFrom: wire(DateOnly.addDays(today, -6)),
          weightsFrom: wire(DateOnly.addDays(today, -WeightGoal.windowDays)),
        )
        .map((s) => buildTodayBoard(s, day: day));
  }

  @override
  Future<Result<void>> setBlockStatus(String id, BlockStatus status) =>
      _edit(() async {
        final row = await _local.findBlock(id);
        if (row == null || row.deletedAt != null) return null;
        return await _local.saveBlock(
          row,
          row.copyWith(
            status: switch (status) {
              BlockStatus.planned => 'planned',
              BlockStatus.doneAsPlanned => 'done_as_planned',
              BlockStatus.doneOther => 'done_other',
              BlockStatus.skipped => 'skipped',
            },
            updatedAt: clock.now().toUtc(),
          ),
        );
      });

  @override
  Future<Result<void>> setTaskDone(String id, {required bool done}) =>
      _edit(() async {
        final row = await _local.findTask(id);
        if (row == null || row.deletedAt != null) return null;
        final now = clock.now().toUtc();
        return await _local.saveTask(
          row,
          row.copyWith(
            status: done ? 'done' : 'todo',
            completedAt: .new(done ? now : null),
            updatedAt: now,
          ),
        );
      });

  @override
  Future<Result<void>> logWeight(double kg) => _edit(() async {
    final now = clock.now();
    final utc = now.toUtc();
    final day = DateOnly.toWire(now);
    final row = await _local.findMeasurementOn(day);
    if (row != null) {
      return await _local.saveMeasurement(
        row,
        row.copyWith(weightKg: .new(kg), updatedAt: utc),
      );
    }
    return await _local.saveMeasurement(
      null,
      BodyMeasurementRow(
        id: _ids.v7(),
        version: 0,
        createdAt: utc,
        updatedAt: utc,
        syncStatus: SyncStatus.pending,
        date: day,
        weightKg: kg,
      ),
    );
  });

  @override
  Future<Result<void>> refresh() async {
    await _sync.sync(force: true);
    return switch (_sync.state.value) {
      SyncError(:final failure) => Err(failure),
      _ => const Ok(null),
    };
  }

  /// Runs a local write (null = row not found); schedules a sync when
  /// something changed.
  Future<Result<void>> _edit(Future<bool?> Function() write) async {
    try {
      final changed = await write();
      if (changed == null) return const Err(NotFoundFailure());
      if (changed) _sync.schedule();
      return const Ok(null);
    } on Object catch (e, s) {
      return Err(ErrorMapper.toFailure(e, s));
    }
  }
}
