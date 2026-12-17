import 'package:clock/clock.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/storage/sync_status.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/tasks/domain/entities/task_priority.dart';
import 'package:planlayici/features/tasks/domain/entities/task_status.dart';
import 'package:planlayici/features/tasks/presentation/bloc/task_list_cubit.dart';
import 'package:planlayici/features/tasks/presentation/screens/task_list_screen.dart';

import '../../../../fakes/fake_task_repository.dart';
import '../../../../helpers/a11y.dart';
import '../../../../helpers/pump_screen.dart';
import '../bloc/task_list_cubit_test.dart' show task;

void main() {
  final today = DateTime(2026, 12, 12, 9);

  Future<List<String?>> pump(
    WidgetTester tester,
    FakeTaskRepository repo, {
    Brightness brightness = Brightness.light,
  }) async {
    final opened = <String?>[];
    await withClock(Clock.fixed(today), () async {
      await pumpScreen(
        tester,
        BlocProvider(
          create: (_) => TaskListCubit(repo)..start(),
          child: TaskListScreen(onOpen: opened.add),
        ),
        brightness: brightness,
      );
      await tester.pump(const Duration(milliseconds: 300));
    });
    return opened;
  }

  group('TaskListScreen', () {
    testWidgets('empty store shows the empty state with an add action', (
      tester,
    ) async {
      final opened = await pump(tester, FakeTaskRepository());
      expect(find.text('Henüz görev yok'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Görev ekle'));
      expect(opened, [null]);
    });

    testWidgets('groups by status, highlights overdue, shows priority', (
      tester,
    ) async {
      final repo = FakeTaskRepository([
        task('Rapor', priority: TaskPriority.high),
        task('Ödev', due: DateTime(2026, 12, 10)),
        task(
          'Bekleyen',
          status: TaskStatus.waiting,
        ).copyWith(syncStatus: SyncStatus.pending),
        task('Biten', status: TaskStatus.done),
      ]);
      final opened = await pump(tester, repo);
      expect(find.text('Yapılacak (2)'), findsOneWidget);
      expect(find.text('Bekliyor (1)'), findsOneWidget);
      expect(find.text('Tamamlandı (1)'), findsOneWidget);
      expect(find.textContaining('Gecikti'), findsOneWidget);
      expect(find.text('Yüksek'), findsOneWidget);
      expect(find.byTooltip('Gönderilmeyi bekliyor'), findsOneWidget);

      await tester.tap(find.text('Rapor'));
      expect(opened.single, 'Rapor');
    });

    testWidgets('the checkbox completes a task', (tester) async {
      final repo = FakeTaskRepository([task('Rapor')]);
      await pump(tester, repo);
      await tester.tap(find.byType(AppCheckCircle));
      await tester.pump();
      expect(find.text('Tamamlandı (1)'), findsOneWidget);
    });

    testWidgets('meets a11y guidelines in light and dark', (tester) async {
      final repo = FakeTaskRepository([
        task('Rapor', priority: TaskPriority.high),
        task('Ödev', due: DateTime(2026, 12, 10)),
      ]);
      await pump(tester, repo);
      await expectMeetsA11y(tester);
      await pump(tester, repo, brightness: Brightness.dark);
      await expectMeetsA11y(tester);
    });
  });
}
