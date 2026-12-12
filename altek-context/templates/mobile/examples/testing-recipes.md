# Example: Testing recipes

Copy-ready shapes for the test kinds in [development/testing.md](development/testing.md): shared helpers, a repository
unit test (fake local source, mocked remote source), a view-model test pinning the stale-response and closed-after-await
guards, a phase-driven screen test, an alchemist golden and a Patrol smoke flow. `{{RESOURCE_CLASS}}` is the feature under test.

## 1. Shared helpers (`test/helpers/`, `test/fixtures/`, `test/fakes/`)

```dart
// test/helpers/pump_screen.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/l10n/generated/app_localizations.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_theme.dart';
<!-- IF:mobile.state=riverpod -->
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef TestScope = List<Override>;
Widget _scope(TestScope overrides, Widget child) => ProviderScope(overrides: overrides, child: child);
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
import 'package:flutter_bloc/flutter_bloc.dart';

typedef TestScope = List<BlocProvider<dynamic>>;
Widget _scope(TestScope blocs, Widget child) =>
    blocs.isEmpty ? child : MultiBlocProvider(providers: blocs, child: child);
<!-- /IF -->

Widget buildTestApp(Widget child, {required Brightness brightness, double textScale = 1.0, TestScope scope = const []}) =>
    _scope(scope, MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),   // WidgetsApp inherits an ancestor MediaQuery
      child: MaterialApp(
        theme: AppTheme.build(brightness: brightness),
        locale: const Locale('{{PRIMARY_LOCALE}}'),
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
// test/fixtures/{{RESOURCE}}_fixtures.dart — the ONLY place entity literals are written
{{RESOURCE_CLASS}} fake{{RESOURCE_CLASS}}({String id = '{{RESOURCE}}_1', String title = 'First item'}) =>
    {{RESOURCE_CLASS}}(id: {{RESOURCE_CLASS}}Id(id), title: title, status: .active, updatedAt: DateTime.utc(2026));

Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/json/$name').readAsStringSync()) as Map<String, dynamic>;
```

```dart
// test/fakes/fake_{{RESOURCE}}_repository.dart — one fake per interface, shared by every test
final class Fake{{RESOURCE_CLASS}}Repository implements {{RESOURCE_CLASS}}Repository {
  Fake{{RESOURCE_CLASS}}Repository({List<{{RESOURCE_CLASS}}>? items})
      : items = items ?? [fake{{RESOURCE_CLASS}}(), fake{{RESOURCE_CLASS}}(id: '{{RESOURCE}}_2', title: 'Second item')];
  factory Fake{{RESOURCE_CLASS}}Repository.empty() => Fake{{RESOURCE_CLASS}}Repository(items: const []);

  List<{{RESOURCE_CLASS}}> items;
  Failure? failure;
  Map<String, int> latency = const {};          // filter.query → ms; advanced by fakeAsync / tester.pump, never real time
  int fetchPageCalls = 0;

  @override
  Future<Result<PagedResult<{{RESOURCE_CLASS}}>>> fetchPage({String? cursor, {{RESOURCE_CLASS}}Filter? filter}) async {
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
// test/features/{{RESOURCES}}/data/repositories/{{RESOURCE}}_repository_impl_test.dart
class _MockRemote extends Mock implements {{RESOURCE_CLASS}}RemoteSource {}   // source: call shape is asserted → Mock

void main() {
  setUpAll(() => registerFallbackValue(const {{RESOURCE_CLASS}}Filter()));
  late _MockRemote remote;
  late Fake{{RESOURCE_CLASS}}LocalSource local;        // in-memory rows; records `upsertAll` calls in `upserted`
  late {{RESOURCE_CLASS}}RepositoryImpl repo;

  setUp(() {
    remote = _MockRemote();
    local = Fake{{RESOURCE_CLASS}}LocalSource();
    repo = {{RESOURCE_CLASS}}RepositoryImpl(remote: remote, local: local);   // named, as in examples/feature-example.md
  });

  group('{{RESOURCE_CLASS}}RepositoryImpl', () {
    test('maps DTOs to entities and upserts the page into the local source', () async {
      when(() => remote.fetchPage(cursor: any(named: 'cursor'), filter: any(named: 'filter'))).thenAnswer(
          (_) async => Ok(PagedResult(items: [{{RESOURCE_CLASS}}Dto.fromJson(fixture('{{RESOURCE}}.json'))], nextCursor: null)));

      final result = await repo.fetchPage();

      expect(result, isA<Ok<PagedResult<{{RESOURCE_CLASS}}>>>().having((r) => r.value.items.single.id, 'id', {{RESOURCE_CLASS}}Id('{{RESOURCE}}_1')));
      expect(local.upserted.single.id, '{{RESOURCE}}_1');
      verify(() => remote.fetchPage(cursor: null, filter: any(named: 'filter'))).called(1);
    });

    test('passes the remote Err(NetworkFailure) through and leaves the local source untouched', () async {
      when(() => remote.fetchPage(cursor: any(named: 'cursor'), filter: any(named: 'filter')))
          .thenAnswer((_) async => const Err(NetworkFailure()));    // remote sources return Result; only local sources throw

      final result = await repo.fetchPage();

      expect(result, isA<Err<PagedResult<{{RESOURCE_CLASS}}>>>().having((e) => e.failure, 'failure', isA<NetworkFailure>()));
    });

    for (final (name, json) in const [('missing status', 'missing_status.json'), ('numeric id', 'numeric_id.json')]) {
      test('fromJson tolerates $name', () => expect(() => {{RESOURCE_CLASS}}Dto.fromJson(fixture(json)), returnsNormally));
    }
  });
}
```

## 3. View-model test — stale race and closed-after-await
<!-- IF:mobile.state=riverpod -->
```dart
// test/features/{{RESOURCES}}/presentation/providers/{{RESOURCE}}_list_provider_test.dart
void main() {
  late Fake{{RESOURCE_CLASS}}Repository repo;
  setUp(() => repo = Fake{{RESOURCE_CLASS}}Repository());

  ProviderContainer scope() =>
      ProviderContainer.test(overrides: [{{RESOURCE}}RepositoryProvider.overrideWithValue(repo)]); // auto-disposed

  test('drops the stale response when a newer filter is in flight', () {
    fakeAsync((async) {
      repo.latency = {'a': 50, 'b': 10};                   // 'a' answers after 'b'
      final container = scope();
      final notifier = container.read({{RESOURCE}}ListProvider.notifier);
      async.flushMicrotasks();
      unawaited(notifier.setFilter(const {{RESOURCE_CLASS}}Filter(query: 'a')));
      unawaited(notifier.setFilter(const {{RESOURCE_CLASS}}Filter(query: 'b')));

      async.elapse(const Duration(milliseconds: 60));

      expect(container.read({{RESOURCE}}ListProvider).requireValue.filter.query, 'b');
      expect(repo.fetchPageCalls, 3);                      // build + a + b fired; only b landed
    });
  });

  test('a response arriving after dispose neither throws nor writes', () {
    fakeAsync((async) {
      repo.latency = {'': 50};
      final container = scope();
      container.listen({{RESOURCE}}ListProvider, (_, __) {}); // keeps the autoDispose provider alive
      async.flushMicrotasks();

      container.dispose();
      async.elapse(const Duration(milliseconds: 60));      // the fake completes into a dead notifier

      expect(async.pendingTimers, isEmpty);                // nothing leaked; an uncaught error would fail the zone
    });
  });
}
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
// test/features/{{RESOURCES}}/presentation/bloc/{{RESOURCE}}_list_cubit_test.dart
void main() {
  late Fake{{RESOURCE_CLASS}}Repository repo;
  setUp(() => repo = Fake{{RESOURCE_CLASS}}Repository());

  blocTest<{{RESOURCE_CLASS}}ListCubit, {{RESOURCE_CLASS}}ListState>(
    'keeps the loaded data when a refresh fails',
    build: () => {{RESOURCE_CLASS}}ListCubit(repo),
    seed: () => {{RESOURCE_CLASS}}ListState(status: .loaded, data: {{RESOURCE_CLASS}}ListData(items: repo.items)),
    act: (cubit) { repo.failure = const NetworkFailure(); return cubit.load(const {{RESOURCE_CLASS}}Filter(), keepData: true); },
    expect: () => [
      isA<{{RESOURCE_CLASS}}ListState>().having((s) => s.status, 'status', {{RESOURCE_CLASS}}ListStatus.refreshing),
      isA<{{RESOURCE_CLASS}}ListState>().having((s) => s.status, 'status', {{RESOURCE_CLASS}}ListStatus.error).having((s) => s.data.items, 'items', hasLength(2)),
    ],
  );

  test('drops the stale response when a newer load is in flight', () {
    fakeAsync((async) {
      repo.latency = {'a': 50, 'b': 10};                   // 'a' answers after 'b'
      final cubit = {{RESOURCE_CLASS}}ListCubit(repo);
      unawaited(cubit.load(const {{RESOURCE_CLASS}}Filter(query: 'a')));
      unawaited(cubit.load(const {{RESOURCE_CLASS}}Filter(query: 'b')));

      async.elapse(const Duration(milliseconds: 60));

      expect(cubit.state.data.filter.query, 'b');
      expect(repo.fetchPageCalls, 2);
      unawaited(cubit.close());
    });
  });

  test('a response arriving after close neither throws nor emits', () {
    fakeAsync((async) {
      repo.latency = {'': 50};
      final cubit = {{RESOURCE_CLASS}}ListCubit(repo);
      final emitted = <{{RESOURCE_CLASS}}ListStatus>[];
      cubit.stream.listen((s) => emitted.add(s.status));
      unawaited(cubit.load(const {{RESOURCE_CLASS}}Filter()));
      async.elapse(const Duration(milliseconds: 10));
      unawaited(cubit.close());

      async.elapse(const Duration(milliseconds: 60));      // bloc 9 throws on emit-after-close unless guarded

      expect(emitted, [{{RESOURCE_CLASS}}ListStatus.loading]);
    });
  });
}
```
<!-- /IF -->

## 4. Screen test — phases through overrides

```dart
// test/features/{{RESOURCES}}/presentation/screens/{{RESOURCE}}_list_screen_test.dart
void main() {
<!-- IF:mobile.state=riverpod -->
  TestScope scopeWith(Fake{{RESOURCE_CLASS}}Repository repo) => [{{RESOURCE}}RepositoryProvider.overrideWithValue(repo)];
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
  TestScope scopeWith(Fake{{RESOURCE_CLASS}}Repository repo) =>
      [BlocProvider<{{RESOURCE_CLASS}}ListCubit>(create: (_) => {{RESOURCE_CLASS}}ListCubit(repo)..load(const {{RESOURCE_CLASS}}Filter()))];
<!-- /IF -->

  testWidgets('loading: skeleton after the 200 ms guard, then content', (tester) async {
    final repo = Fake{{RESOURCE_CLASS}}Repository()..latency = {'': 400};
    await pumpScreen(tester, const {{RESOURCE_CLASS}}ListScreen(), scope: scopeWith(repo), body: (t) async {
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
    await pumpScreen(tester, const {{RESOURCE_CLASS}}ListScreen(), scope: scopeWith(Fake{{RESOURCE_CLASS}}Repository.empty()),
        body: (t) async {
      await t.pump(const Duration(milliseconds: 250));
      expect(t.widget<AppEmptyState>(find.byType(AppEmptyState)).variant, AppEmptyVariant.noData);
    });
  });

  testWidgets('error: AppErrorView with a labelled retry', (tester) async {
    final repo = Fake{{RESOURCE_CLASS}}Repository()..failure = const NetworkFailure();
    await pumpScreen(tester, const {{RESOURCE_CLASS}}ListScreen(), scope: scopeWith(repo), body: (t) async {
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
// integration_test/{{RESOURCE}}_round_trip_test.dart — run: patrol test -t integration_test/{{RESOURCE}}_round_trip_test.dart
void main() {
  patrolTest('list → detail → back; offline banner round-trip', ($) async {
    await $.pumpWidgetAndSettle(await bootstrap(flavor: Flavor.staging));   // real app, staging backend, seeded account

    await $(#{{RESOURCES}}Tab).tap();
    await $(AppListTile).waitUntilVisible();
    await $(AppListTile).at(1).tap();
    await $({{RESOURCE_CLASS}}DetailScreen).waitUntilVisible();
    await $(BackButton).tap();                            // `$.native.pressBack()` is Android-only

    await $.native.disableWifi();
    await $(#offlineBanner).waitUntilVisible();
    await $.native.enableWifi();
    await $(#offlineBanner).waitUntilGone();              // auto-retry cleared it
  });
}
```

See also: [development/testing.md](development/testing.md) · [standards/accessibility.md](standards/accessibility.md) · [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) · [architecture/state-management.md](architecture/state-management.md) · [architecture/dependency-injection.md](architecture/dependency-injection.md) · [examples/list-screen-with-pagination.md](examples/list-screen-with-pagination.md) · [examples/feature-example.md](examples/feature-example.md)
