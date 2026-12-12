import 'dart:async';

import 'package:injectable/injectable.dart';
import 'package:planlayici/core/utils/date_only.dart';
import 'package:planlayici/features/panel/data/sources/panel_local_source.dart';
import 'package:planlayici/features/panel/domain/entities/panel_summary.dart';
import 'package:planlayici/features/panel/domain/repositories/panel_repository.dart';

@LazySingleton(as: PanelRepository)
class PanelRepositoryImpl implements PanelRepository {
  PanelRepositoryImpl(this._local);
  final PanelLocalSource _local;

  @override
  Stream<PanelSummary> watchToday(DateTime today) {
    final day = DateOnly.toWire(today);
    late StreamController<PanelSummary> controller;
    StreamSubscription<List<String?>>? a;
    StreamSubscription<int>? b;
    List<String?>? dues;
    int? blocks;
    void push() {
      final d = dues;
      final n = blocks;
      if (d == null || n == null) return;
      controller.add(
        PanelSummary(
          // `YYYY-MM-DD` strings order like dates.
          overdue: d.where((x) => x != null && x.compareTo(day) < 0).length,
          dueToday: d.where((x) => x == day).length,
          open: d.length,
          blocksToday: n,
        ),
      );
    }

    controller = StreamController<PanelSummary>(
      onListen: () {
        a = _local.watchOpenTaskDueDates().listen((v) {
          dues = v;
          push();
        });
        b = _local.watchBlockCount(day).listen((v) {
          blocks = v;
          push();
        });
      },
      onCancel: () async {
        await a?.cancel();
        await b?.cancel();
      },
    );
    return controller.stream;
  }
}
