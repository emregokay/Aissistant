# Testing

The test contract: pyramid and targets, tools, how view models, widgets, goldens and device flows are
tested, fakes versus mocks, time control, coverage gate, naming and fixtures. The a11y gate helper is owned
by [standards/accessibility.md](standards/accessibility.md), the perf gate by
[standards/performance-budgets.md](standards/performance-budgets.md), CI stage order by
[operations/ci-cd-and-release.md](operations/ci-cd-and-release.md). Code: [examples/testing-recipes.md](examples/testing-recipes.md).

## 1. Pyramid and targets

| Layer | Subject | Share | Target |
|---|---|---|---|
| Unit | `core/utils`, mappers, `*_repository_impl.dart` with fake sources, view models, `Failure` mapping | ~70 % | every repository method and every view-model transition; ≥ 80 % lines `data/` + `domain/` + `core/` |
| Widget | every `lib/core/widgets/App*` catalog widget; every `*_screen.dart` in `loading` / `error` / `empty` / `content` | ~20 % | light + dark via `pumpScreen`; `expectMeetsA11y` on each |
| Golden | every catalog widget; key screens (`{{RESOURCE_CLASS}}ListScreen`, detail, form) | with widget | text scale 1.0 and 2.0 × light and dark; CI goldens committed |
| Integration | ≥ 3 smoke journeys per release branch (§5) | ≤ 10 % | both OSes; `integration_test/` |
| Perf | `integration_test/perf/*_perf_test.dart` | pointer | [standards/performance-budgets.md](standards/performance-budgets.md) |

Every bug fix adds a regression test at the lowest layer that reproduces it; the issue id appears in the
test description or a comment on the line above.

## 2. Tools

| Concern | Choice | Forbidden |
|---|---|---|
| Runner / matchers | `flutter_test` (SDK), `flutter test --test-randomize-ordering-seed random --reporter expanded` | order-dependent tests |
| Doubles | hand-written `Fake*` in `test/fakes/`; mocktail 1.0.5 (2026-05) for sources, services, platform seams | mockito, `build_runner` mocks, two mocking libraries |
<!-- IF:mobile.state=riverpod -->
| View model | `ProviderContainer.test(overrides: […])` (flutter_riverpod 3.4.3, 2026-09); `container.read(p.future)`; `container.listen` to record emissions | a shared container; `ProviderContainer()` without `test` |
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
| View model | `blocTest<C, S>` (bloc_test, version unverified) with `build`, `act`, `expect`, `errors`; plain `expectLater(cubit.stream, emitsInOrder)` for races | asserting on `cubit.state` without awaiting the stream |
<!-- /IF -->
| Time | `tester.pump(duration)` in widget tests; `fakeAsync((async) { … async.elapse(…) })` (`fake_async`, SDK-bundled) in unit tests | `Future.delayed`, `sleep`, real `Timer` |
| Goldens | alchemist 0.14.0 (2026-04); `flutter_test_config.dart` sets `AlchemistConfig` | golden_toolkit (discontinued), raw `matchesGoldenFile` on text |
| Device flows | patrol 4.10.0 (2026-09) + patrol_cli 3.2.0 (pairing unverified); `integration_test` (SDK) for pure-Flutter flows | `flutter_driver` |
| Device farm | Firebase Test Lab on release branches (`patrol build` artifacts) | running E2E on every PR |
| Prefs / storage | `SharedPreferencesAsync` with `SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty()`; Drift `NativeDatabase.memory()` | touching the real app sandbox |
| Coverage | `flutter test --coverage` → `lcov --remove` generated globs → gate (§6) | counting generated files |

HARD RULE: repositories and view models are tested against hand-written `Fake*` doubles from `test/fakes/`;
a mocktail `Mock` is used only for sources, services and platform seams whose call shape is asserted;
`mockito` is a forbidden dependency.

## 3. View-model tests

| Case | Assertion |
|---|---|
| Happy path | initial → loading → loaded with the fake's data; exactly one source call (`verify(...).called(1)` when a mock is used) |
| Failure | fake returns `Err(NetworkFailure())` → error transition with the previous data kept ([architecture/state-management.md](architecture/state-management.md)) |
| Stale response race | two overlapping loads, the first answering last: only the newest filter/params land; the stale success AND the stale error are dropped |
| Closed after `await` | dispose the view model while the fake is pending, then complete it: no throw, no write |
| Busy-return paths | `loadMore` while `isPaginating` makes no second source call |
| Mutation | optimistic state → fake fails → rollback to the exact previous state |
| Composition root (`test/app/composition_root_test.dart`) | builds the real DI graph in the `test` environment (the `test` DI setup of the chosen state library) and resolves every app-lifetime object; a missing or circular registration fails here, not on a device ([architecture/dependency-injection.md](architecture/dependency-injection.md)) |

```dart
test('drops the stale response when a newer load is in flight', () {
  fakeAsync((async) {
    final repo = Fake{{RESOURCE_CLASS}}Repository()..latency = {'a': 50, 'b': 10};             // ms per query
    final vm = build{{RESOURCE_CLASS}}ListViewModel(repo);      // recipe helper wrapping the view model and its DI scope
    vm.setFilter(const {{RESOURCE_CLASS}}Filter(query: 'a'));
    vm.setFilter(const {{RESOURCE_CLASS}}Filter(query: 'b'));
    async.elapse(const Duration(milliseconds: 60));
    expect(vm.currentData.filter.query, 'b');
  });
});
```

HARD RULE: every view-model test file covers the stale-response race and the closed-after-`await` case;
a view model without these two tests does not merge.
HARD RULE: no test waits on the wall clock — `Future.delayed`, `sleep` and real `Timer`s are forbidden;
time advances through `tester.pump(duration)` or `fakeAsync().elapse()`.

## 4. Widget and golden tests

| Rule | Value |
|---|---|
| Entry | `pumpScreen(tester, widget, scope: […])` from `test/helpers/pump_screen.dart`: `MaterialApp` with `AppTheme.build(brightness:)`, `AppLocalizations.localizationsDelegates`, `Locale('{{PRIMARY_LOCALE}}')`, the DI scope (`TestScope`), a `MediaQuery` at the requested text scale; runs the body twice (light, dark) |
| Imports | tests import `package:{{PACKAGE_NAME}}/…` files only; never `main.dart` or `bootstrap.dart` |
| Phases | every `*_screen_test.dart` drives `loading`, `error`, `empty`, `content` through view-model overrides and passes the 200 ms skeleton guard with `pump(const Duration(milliseconds: 250))` ([standards/loading-empty-error-states.md](standards/loading-empty-error-states.md)) |
| Finders | `find.bySemanticsLabel`, `find.text` with the ARB value, `find.byType(App*)`; `Key`s only for list rows (`ValueKey(id)`) |
| Pumping | `pump()` starts tickers; `pump(duration)` advances; `pumpAndSettle()` only when no indeterminate animation (skeleton shimmer, `AppProgress` indeterminate, repeating controller) is on screen |
| Layout | overflow at 2.0× is asserted by the golden, not by `fontSize`; `tester.takeException()` is `null` after every pump |
| A11y | `expectMeetsA11y(tester)` per screen and catalog widget — owner: [standards/accessibility.md](standards/accessibility.md) |
| Goldens | `test/goldens/<area>/<subject>_golden_test.dart`; `goldenTest` + `GoldenTestGroup` with scenarios `light`, `dark`, `light 2.0×`, `dark 2.0×`; `fileName` = snake_case subject |
| Golden storage | `goldens/ci/*.png` (Ahem, OS-independent) committed; `goldens/<platform>/` gitignored; `flutter_test_config.dart` sets `PlatformGoldensConfig(enabled: false)` when `CI` is set |
| Golden update | `flutter test --tags golden --update-goldens` on the Linux CI image only; a golden diff PR shows before/after images in the description |
| Tags | `@Tags(['golden'])` on golden files; `dart_test.yaml` declares `golden` so `flutter test -x golden` runs the fast suite |

HARD RULE: `pumpAndSettle()` is never called while an indeterminate animation is on screen; tests
advance with `pump(duration)`; a single test above 5 s wall time is a defect (the settle timeout is 10 min).
HARD RULE: every `*_screen_test.dart` pumps through `pumpScreen` (light and dark) and asserts all four
phases; no test imports `main.dart` or `bootstrap.dart`.
HARD RULE: CI goldens under `goldens/ci/` are committed and regenerated only by `--update-goldens` on
the Linux CI image; platform goldens are gitignored.

## 5. Integration and device flows

| Flow touches | Tool | Why |
|---|---|---|
| Only Flutter widgets (login form, list → detail, form submit) | `integration_test` (SDK), `flutter test integration_test/` | no native setup |
| Permission dialogs, notifications, home/background, cold deep link, biometrics prompt, system share sheet | patrol (`$.native.*`), `patrol test -t integration_test/<flow>_test.dart` | `integration_test` cannot tap native UI |
| Cold-start deep link | patrol + `adb shell am start -a android.intent.action.VIEW -d <url> {{APP_ID}}` / `xcrun simctl openurl booted <url>` | [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) |

- Smoke pack on release branches, both OSes (one Android API 36 emulator + one iOS 26 simulator; the app is
  uninstalled between runs):

| Journey | Must assert |
|---|---|
<!-- IF:auth.enabled -->
| Auth | sign-in → landing; sign-out → entry screen; a protected route bounces to sign-in |
<!-- /IF -->
| `{{RESOURCE_CLASS}}` round-trip | list → pull-to-refresh → detail → back keeps the scroll offset |
| Offline | `$.native.disableWifi()` shows the offline banner; `enableWifi()` auto-retries and clears it |
<!-- IF:mobile.deep_links -->
| Cold deep link | `/{{RESOURCES}}/:id` opened on a killed app lands on the detail after the auth gate |
<!-- /IF -->

- Backend: a fake `ApiClient` adapter (`DioAdapter` stub) or a staging flavor with seeded accounts; never prod.
- Perf runs (`traceAction` + `TimelineSummary`) are separate targets under `integration_test/perf/`
  ([standards/performance-budgets.md](standards/performance-budgets.md)).

## 6. Coverage gate

| Scope | Lines |
|---|---|
| `lib/features/*/data/`, `lib/features/*/domain/`, `lib/core/` | ≥ 80 % |
| Whole `lib/` | ≥ 70 % |

`lcov --remove coverage/lcov.info '**/*.g.dart' '**/*.freezed.dart' '**/*.gr.dart' '**/*.mocks.dart'
'lib/core/l10n/generated/*' -o coverage/lcov.info` runs before the summary; thresholds only increase; a
new feature joins the gate in the PR that creates it.

HARD RULE: coverage below the table fails CI; a PR never lowers a threshold.

## 7. Naming, location, fixtures

| Rule | Value |
|---|---|
| Location | `test/` mirrors `lib/` 1:1: `lib/features/{{RESOURCES}}/data/repositories/x_impl.dart` → `test/features/{{RESOURCES}}/data/repositories/x_impl_test.dart` |
| File | `<subject>_test.dart`; `<subject>_golden_test.dart`; `integration_test/<flow>_test.dart` |
| Shape | `group('<ClassUnderTest>')` → `test('<verb phrase> when <condition>')`; Arrange / Act / Assert separated by one blank line; no `if`/`for`/`try` in a test body — cases are a `for` over a `const` table outside `test()` calling `test()` per row |
| Skips | `skip: 'https://…/issues/123'`; a skip older than 30 days is fixed or deleted |
| Fixtures | `test/fixtures/<entity>_fixtures.dart`: factory functions with overrides (`fake{{RESOURCE_CLASS}}({String id = '{{RESOURCE}}_1'})`); JSON bodies in `test/fixtures/json/<name>.json` loaded by `fixture('<name>.json')` — tests never inline a raw DTO map |
| Fakes | `test/fakes/fake_<x>.dart`: `Fake{{RESOURCE_CLASS}}Repository implements {{RESOURCE_CLASS}}Repository` with programmable `Result`s, `latency`, call counters; `FakeRouter` (`fake_router.dart`) records `go`/`push` locations for guard, `PendingNavigation` and push-tap tests; one fake per interface, shared by every test |
| mocktail | `registerFallbackValue(Fake<Type>())` in `setUpAll` for each custom type passed to `any()`; `verifyNoMoreInteractions` on sources; a stub names EVERY named parameter with `any(named:)` — one left out is recorded at its default value and never matches a call that passes another |
| Time zones | a test that groups, labels or windows by local day also runs under `TZ=Pacific/Kiritimati` and `TZ=America/Los_Angeles` in CI; a day boundary computed in UTC passes locally and fails there |
| Hermetic | no network, Firebase, device or DI-container global state; everything created in `setUp`, disposed in `tearDown`; no timer or subscription survives the test |

HARD RULE: tests never inline a raw DTO `Map` or entity literal with more than 2 fields — factories in
`test/fixtures/` only, so a model change is a one-file fix.

## Anti-patterns

- `await tester.pumpAndSettle();` while `AppSkeleton`, `AppProgress()` or a shimmer is on screen.
- `await Future<void>.delayed(`, `sleep(`, `Timer(` in `test/`; `Future.delayed` as "wait for the fake".
- `class MockOrderRepository extends Mock implements OrderRepository` — repositories get a `Fake*`.
- `import 'package:mockito/`, `@GenerateMocks`, `*.mocks.dart`.
- `tester.pumpWidget(MaterialApp(home: …))` in a screen test — `pumpScreen`.
- `import 'package:{{PACKAGE_NAME}}/main.dart'` in `test/`.
- A `*_screen_test.dart` with only the `content` phase; no `expectMeetsA11y(tester)`.
- `skip: 'flaky'` without an issue URL; `goldens/macos/` committed; `matchesGoldenFile(` on text.
- `final dto = {'id': '1', 'title': 'x', 'status': 'open', …}` inline — `fixture('order.json')`.
- A DI container shared in a top-level `final`; a container not reset or disposed in `tearDown`.

See also: [examples/testing-recipes.md](examples/testing-recipes.md) · [standards/accessibility.md](standards/accessibility.md) · [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) · [architecture/state-management.md](architecture/state-management.md) · [architecture/dependency-injection.md](architecture/dependency-injection.md) · [standards/performance-budgets.md](standards/performance-budgets.md) · [standards/coding-style.md](standards/coding-style.md) · [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) · [development/feature-checklist.md](development/feature-checklist.md)
