# Example: Testing recipes

Copy-ready shapes for the test kinds in [../development/testing.md](../development/testing.md): shared helpers, a repository
unit test (fake local source, mocked remote source), a view-model test pinning the stale-response and closed-after-await
guards, a phase-driven screen test, an alchemist golden and a Patrol smoke flow. `Task` is the feature under test.

## 1. Shared helpers (`test/helpers/`, `test/fixtures/`, `test/fakes/`)

```dart
// test/helpers/pump_screen.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/generated/app_localizations.dart';
import 'package:planlayici/core/theme/app_theme.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

typedef TestScope = List<BlocProvider<dynamic>>;
Widget _scope(TestScope blocs, Widget child) =>
    blocs.isEmpty ? child : MultiBlocProvider(providers: blocs, child: child);

Widget buildTestApp(Widget child, {required Brightness brightness, double textScale = 1.0, TestScope scope = const []}) =>
    _scope(scope, MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),   // WidgetsApp inherits an ancestor MediaQuery
      child: MaterialApp(
        theme: AppTheme.build(brightness: brightness),
        locale: const Locale('tr-TR'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ));

/// Pumps [screen] once per brightness and runs [body] each time, so a contrast or theme bug fails in one test.
Future<void> pumpScreen(WidgetTester tester, Widget screen,
    {TestScope scope = const [], double textScale = 1.0, Future<void> Function(WidgetTester)? body}) async {
  for (final brightness in Brightness.values) {
    await tester.pumpWidget(buildTestApp(screen, brightness: brightness, textScale: textScale, scope: scope));
    await tester.pump();                                  // starts tickers; never pumpAndSettle here
    if (body != null) await body(tester);
    expect(tester.takeException(), isNull, reason: '$brightness threw during build/layout');
  }
}
```

```dart
// test/fixtures/task_fixtures.dart — the ONLY place entity literals are written
Task fakeTask({String id = 'task_1', String title = 'First item'}) =>
    Task(id: TaskId(id), title: title, status: .active, updatedAt: DateTime.utc(2026));

Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/json/$name').readAsStringSync()) as Map<String, dynamic>;
```

```dart
// test/fakes/fake_task_repository.dart — one fake per interface, shared by every test
final class FakeTaskRepository implements TaskRepository {
  FakeTaskRepository({List<Task>? items})
      : items = items ?? [fakeTask(), fakeTask(id: 'task_2', title: 'Second item')];
  factory FakeTaskRepository.empty() => FakeTaskRepository(items: const []);

  List<Task> items;
  Failure? failure;
  Map<String, int> latency = const {};          // filter.query → ms; advanced by fakeAsync / tester.pump, never real time
  int fetchPageCalls = 0;

  @override
  Future<Result<PagedResult<Task>>> fetchPage({String? cursor, TaskFilter? filter}) async {
    fetchPageCalls++;
    final q = filter?.query ?? '';
    if (latency[q] case final ms? when ms > 0) await Future<void>.delayed(Duration(milliseconds: ms));
    if (failure case final f?) return Err(f);
    return Ok(PagedResult(items: items.where((i) => i.title.contains(q)).toList(growable: false), nextCursor: null));
  }
  // fetchById / watchAll / updateNote: same shape over `items`; `Err(NotFoundFailure())` for a missing id.
}
```

## 2. Unit — repository with a fake local source and a mocked remote source

```dart
// test/features/tasks/data/repositories/task_repository_impl_test.dart
class _MockRemote extends Mock implements TaskRemoteSource {}   // source: call shape is asserted → Mock

void main() {
  setUpAll(() => registerFallbackValue(const TaskFilter()));
  late _MockRemote remote;
  late FakeTaskLocalSource local;        // in-memory rows; records `upsertAll` calls in `upserted`
  late TaskRepositoryImpl repo;

  setUp(() {
    remote = _MockRemote();
    local = FakeTaskLocalSource();
    repo = TaskRepositoryImpl(remote: remote, local: local);   // named, as in examples/feature-example.md
  });

  group('TaskRepositoryImpl', () {
    test('maps DTOs to entities and upserts the page into the local source', () async {
      when(() => remote.fetchPage(cursor: any(named: 'cursor'), filter: any(named: 'filter'))).thenAnswer(
          (_) async => Ok(PagedResult(items: [TaskDto.fromJson(fixture('task.json'))], nextCursor: null)));

      final result = await repo.fetchPage();

      expect(result, isA<Ok<PagedResult<Task>>>().having((r) => r.value.items.single.id, 'id', TaskId('task_1')));
      expect(local.upserted.single.id, 'task_1');
      verify(() => remote.fetchPage(cursor: null, filter: any(named: 'filter'))).called(1);
    });

    test('passes the remote Err(NetworkFailure) through and leaves the local source untouched', () async {
      when(() => remote.fetchPage(cursor: any(named: 'cursor'), filter: any(named: 'filter')))
          .thenAnswer((_) async => const Err(NetworkFailure()));    // remote sources return Result; only local sources throw

      final result = await repo.fetchPage();

      expect(result, isA<Err<PagedResult<Task>>>().having((e) => e.failure, 'failure', isA<NetworkFailure>()));
    });

    for (final (name, json) in const [('missing status', 'missing_status.json'), ('numeric id', 'numeric_id.json')]) {
      test('fromJson tolerates $name', () => expect(() => TaskDto.fromJson(fixture(json)), returnsNormally));
    }
  });
}
```

## 3. View-model test — stale race and closed-after-await
```dart
// test/features/tasks/presentation/bloc/task_list_cubit_test.dart
void main() {
  late FakeTaskRepository repo;
  setUp(() => repo = FakeTaskRepository());

  blocTest<TaskListCubit, TaskListState>(
    'keeps the loaded data when a refresh fails',
    build: () => TaskListCubit(repo),
    seed: () => TaskListState(status: .loaded, data: TaskListData(items: repo.items)),
    act: (cubit) { repo.failure = const NetworkFailure(); return cubit.load(const TaskFilter(), keepData: true); },
    expect: () => [
      isA<TaskListState>().having((s) => s.status, 'status', TaskListStatus.refreshing),
      isA<TaskListState>().having((s) => s.status, 'status', TaskListStatus.error).having((s) => s.data.items, 'items', hasLength(2)),
    ],
  );

  test('drops the stale response when a newer load is in flight', () {
    fakeAsync((async) {
      repo.latency = {'a': 50, 'b': 10};                   // 'a' answers after 'b'
      final cubit = TaskListCubit(repo);
      unawaited(cubit.load(const TaskFilter(query: 'a')));
      unawaited(cubit.load(const TaskFilter(query: 'b')));

      async.elapse(const Duration(milliseconds: 60));

      expect(cubit.state.data.filter.query, 'b');
      expect(repo.fetchPageCalls, 2);
      unawaited(cubit.close());
    });
  });

  test('a response arriving after close neither throws nor emits', () {
    fakeAsync((async) {
      repo.latency = {'': 50};
      final cubit = TaskListCubit(repo);
      final emitted = <TaskListStatus>[];
      cubit.stream.listen((s) => emitted.add(s.status));
      unawaited(cubit.load(const TaskFilter()));
      async.elapse(const Duration(milliseconds: 10));
      unawaited(cubit.close());

      async.elapse(const Duration(milliseconds: 60));      // bloc 9 throws on emit-after-close unless guarded

      expect(emitted, [TaskListStatus.loading]);
    });
  });
}
```

## 4. Screen test — phases through overrides

```dart
// test/features/tasks/presentation/screens/task_list_screen_test.dart
void main() {
  TestScope scopeWith(FakeTaskRepository repo) =>
      [BlocProvider<TaskListCubit>(create: (_) => TaskListCubit(repo)..load(const TaskFilter()))];

  testWidgets('loading: skeleton after the 200 ms guard, then content', (tester) async {
    final repo = FakeTaskRepository()..latency = {'': 400};
    await pumpScreen(tester, const TaskListScreen(), scope: scopeWith(repo), body: (t) async {
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byType(AppSkeleton), findsNothing);       // inside the guard window nothing flashes
      await t.pump(const Duration(milliseconds: 150));
      expect(find.byType(AppSkeleton), findsOneWidget);     // shimmer runs: pump(duration), never pumpAndSettle
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('First item'), findsOneWidget);
      await expectMeetsA11y(t);
    });
  });

  testWidgets('empty: noData variant', (tester) async {
    await pumpScreen(tester, const TaskListScreen(), scope: scopeWith(FakeTaskRepository.empty()),
        body: (t) async {
      await t.pump(const Duration(milliseconds: 250));
      expect(t.widget<AppEmptyState>(find.byType(AppEmptyState)).variant, AppEmptyVariant.noData);
    });
  });

  testWidgets('error: AppErrorView with a labelled retry', (tester) async {
    final repo = FakeTaskRepository()..failure = const NetworkFailure();
    await pumpScreen(tester, const TaskListScreen(), scope: scopeWith(repo), body: (t) async {
      await t.pump(const Duration(milliseconds: 250));
      expect(find.byType(AppErrorView), findsOneWidget);
      expect(find.bySemanticsLabel('Retry'), findsOneWidget);   // ARB value of `actionRetry`; tap → reload is in the recipe above
    });
  });
}
```

## 5. Golden — alchemist, CI goldens

```dart
// test/goldens/widgets/app_button_golden_test.dart — run `flutter test --tags golden`; update with --update-goldens on Linux CI.
// test/flutter_test_config.dart wraps testMain in AlchemistConfig.runWithConfig(platformGoldensConfig: enabled: !CI).
@Tags(['golden'])
library;

void main() {
  goldenTest(
    'AppButton renders every variant in both schemes and at 2.0×',
    fileName: 'app_button',
    builder: () => GoldenTestGroup(columns: 2, children: [
      for (final b in Brightness.values) ...[
        GoldenTestScenario(name: '${b.name} filled', child: _themed(b, AppButton(label: 'Save', onPressed: () {}))),
        GoldenTestScenario.withTextScaleFactor(name: '${b.name} 2.0x', textScaleFactor: 2,
            child: _themed(b, AppButton(variant: .tonal, label: 'Save', onPressed: () {}))),
      ],
    ]),
  );
}

Widget _themed(Brightness b, Widget child) => Theme(data: AppTheme.build(brightness: b), child: child);
```

## 6. Patrol smoke flow

```dart
// integration_test/task_round_trip_test.dart — run: patrol test -t integration_test/task_round_trip_test.dart
void main() {
  patrolTest('list → detail → back; offline banner round-trip', ($) async {
    await $.pumpWidgetAndSettle(await bootstrap(flavor: Flavor.staging));   // real app, staging backend, seeded account

    await $(#tasksTab).tap();
    await $(AppListTile).waitUntilVisible();
    await $(AppListTile).at(1).tap();
    await $(TaskDetailScreen).waitUntilVisible();
    await $(BackButton).tap();                            // `$.native.pressBack()` is Android-only

    await $.native.disableWifi();
    await $(#offlineBanner).waitUntilVisible();
    await $.native.enableWifi();
    await $(#offlineBanner).waitUntilGone();              // auto-retry cleared it
  });
}
```

See also: [../development/testing.md](../development/testing.md) · [../standards/accessibility.md](../standards/accessibility.md) · [../standards/loading-empty-error-states.md](../standards/loading-empty-error-states.md) · [../architecture/state-management.md](../architecture/state-management.md) · [../architecture/dependency-injection.md](../architecture/dependency-injection.md) · [list-screen-with-pagination.md](list-screen-with-pagination.md) · [feature-example.md](feature-example.md)
