import 'package:planlayici/features/panel/domain/entities/panel_summary.dart';

abstract interface class PanelRepository {
  Stream<PanelSummary> watchToday(DateTime today);
}
