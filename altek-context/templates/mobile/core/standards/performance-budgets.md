# Performance Budgets

Budgets are numbers a CI gate or a profile-mode measurement can fail, not aspirations. This doc owns the
budgets table, `build()` discipline, list/paint rules, the isolate rule, app-size rules and the perf gate;
startup ORDER is [architecture/app-startup.md](architecture/app-startup.md), image decoding is
[standards/images-and-assets.md](standards/images-and-assets.md). Impeller (Flutter 3.47.6 (2026-10)) is
the only iOS renderer and the Android default — budgets assume it.

## Budgets

| Metric | Budget | Measured by |
|---|---|---|
| Frame build + raster | ≤ 16 ms @ 60 Hz · ≤ 8 ms @ 120 Hz (target ≤ 8 ms build + ≤ 8 ms raster) | DevTools Performance, profile mode |
| p99 frame build / raster (scroll + transition benchmarks) | ≤ 16 ms (≤ 8 ms on a 120 Hz device) | `TimelineSummary` in CI (§ Perf gate) |
| Missed frames | ≤ 1 % of `frame_count`; worst frame ≤ 100 ms | `TimelineSummary` |
| Cold start → first Flutter frame | ≤ 1.0 s mid-tier Android · ≤ 0.4 s iOS (Apple WWDC19 figure (unverified)) | `flutter run --profile --trace-startup` → `timeToFirstFrameMicros` |
| Time to interactive (first screen with data) | ≤ 2.0 s | stopwatch from `main()` to first `AsyncValue.data`/`status.success` on the landing screen, logged in profile builds |
| Pre-`runApp` awaited work | sum ≤ 200 ms, single `await` ≤ 100 ms (crash reporter init ≤ 100 ms, storage open ≤ 50 ms); splash gate cap 3 s | `Timeline.timeSync` marks in `bootstrap()`; order and gate: [architecture/app-startup.md](architecture/app-startup.md) |
| Production frames (Android vitals) | slow frames (> 16 ms) < 5 %; frozen (> 700 ms) 0; Play ceilings 50 % / 0.1 % are penalties, not targets | Play Console vitals, reviewed per release |
| Android download size (arm64 AAB) | ≤ 30 MB target · 50 MB cap; PR growth ≤ +1 MB unexplained | `flutter build appbundle --analyze-size` diff in CI |
| iOS download size | ≤ 35 MB target; counter-app baseline 5.4 MB download / 13.7 MB installed | App Thinning size report |
| Decoded image memory | `ImageCache` byte budget, entry cap and the 2048 px decode clamp are owned by the images doc; `DeviceClass.low` selects its low budget | [standards/images-and-assets.md](standards/images-and-assets.md) |
| Main-isolate synchronous work | ≤ 4 ms per task (¼ of the 60 Hz budget) | DevTools CPU profiler; `Timeline.timeSync` marks |
| JSON decode on the main isolate | body ≤ 50 KB; larger bodies → `Isolate.run` | `ApiClient` response size check |

HARD RULE: every performance claim in a PR comes from a `--profile` build on a physical low/mid-tier device;
debug-mode, emulator or simulator numbers are not evidence and are rejected in review.

## Measurement

- Reference devices: one Android API 24–28 GLES-fallback device, one API 29+ Vulkan device, one 120 Hz
  device, one iOS 15 device. Benchmark the slowest; gate per refresh rate.
- DevTools Performance: "Track widget builds" finds whole-screen rebuilds; "Render Opacity/Clip layers"
  toggles find `saveLayer`; both add overhead — off while capturing numbers.
- Startup: `--trace-startup` writes `build/start_up_info.json` (`timeToFirstFrameMicros`); Android TTFD
  needs `reportFullyDrawn()` from the host Activity ([operations/platform-config.md](operations/platform-config.md)).
- Impeller precompiles shaders at build time: no SkSL warm-up, no `--bundle-sksl-path`, and the Android
  manifest never sets `io.flutter.embedding.android.EnableImpeller=false` in release.

## build() discipline

| Rule | Do | Not |
|---|---|---|
| `const` everywhere possible | `const SizedBox(height: 8)`, `const AppEmptyState(...)`; lints `prefer_const_constructors`, `prefer_const_literals_to_create_immutables` on | runtime-built static subtrees |
| Small widgets, not helper methods | `class _OrderHeader extends StatelessWidget` | `Widget _buildHeader(BuildContext c)` for reusable UI |
| Subscribe at the leaf | `select`, `ValueListenableBuilder`, `ListenableBuilder` around the smallest widget | watching the whole view-model state at screen level for one field |
| Animation-independent subtrees in `child` | `AnimatedBuilder(animation:, child: static, builder: (_, c) => Transform(..., child: c))` | building the static tree inside `builder` |
| `RepaintBoundary` on purpose | around a `CustomPaint`, a static region under a running animation | wrapping every list row (ListView already does) |
| `setState` in the smallest leaf | a `StatefulWidget` that owns only the changing part | `setState` on the screen `State` |
| No `operator==` on widgets | — | overriding `==`/`hashCode` on a `Widget` subclass |
| No work in `build()` | formatters, sorts, filters in the view model; `build` reads state | `items.where(...).toList()`, `DateFormat(...)` inside `build` |

<!-- IF:mobile.state=riverpod -->
```dart
// Leaf subscription: only this widget rebuilds when `status` changes.
class _OrderStatusChip extends ConsumerWidget {
  const _OrderStatusChip(this.id);
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(
      orderDetailProvider(id).select((v) => v.valueOrNull?.status),
    );
    return status == null ? const SizedBox.shrink() : AppChip(label: status.label);
  }
}
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
// Leaf subscription: BlocSelector rebuilds only on `status` changes; buildWhen on BlocBuilder is the
// alternative when the whole slice is needed.
class _OrderStatusChip extends StatelessWidget {
  const _OrderStatusChip();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<OrderDetailCubit, OrderDetailState, OrderStatus?>(
      selector: (s) => s.order?.status,
      builder: (_, status) =>
          status == null ? const SizedBox.shrink() : AppChip(label: status.label),
    );
  }
}
```
<!-- /IF -->

## Lists and scrolling

- Any collection that can exceed 20 items is lazy: `SliverList.builder` / `ListView.builder` /
  `GridView.builder`; `Column(children: items.map(...))` and `ListView(children: [...])` are for ≤ 20
  fixed children only. The screen's one sliver tree is [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md).
- Uniform rows declare `itemExtent:` or `prototypeItem:` (mutually exclusive); known-variable rows use
  `itemExtentBuilder`. No `IntrinsicHeight`/`IntrinsicWidth` or auto-sized `Table` inside a row.
- Keep `addRepaintBoundaries: true` (default). Set `addAutomaticKeepAlives: false` only for lists > 500
  stateless rows; `AutomaticKeepAliveClientMixin` is reserved for a `PageView` page holding form state.
- `StatefulShellRoute.indexedStack` keeps every tab branch mounted: a branch starts its load on first
  visibility, never in the `initState` of all branches at launch, and pauses polling/timers while hidden.

HARD RULE: no `shrinkWrap: true` inside a scrollable and no non-lazy list over 20 items; uniform-row lists
declare `itemExtent` or `prototypeItem`.

## Painting

- `saveLayer` triggers are banned in list rows and animations: `Opacity(` (use `FadeTransition`,
  `AnimatedOpacity`, or a translucent color), `Clip.antiAliasWithSaveLayer`, `ShaderMask`, `ColorFilter`
  on a group, `BackdropFilter` outside the glass style packs ([standards/design-language.md](standards/design-language.md)).
- Clipping stays `Clip.none` unless the content overflows; rounded corners come from `borderRadius` on the
  decoration, not from `ClipRRect` around a static card.
- Effects (`ShaderMask`, `ColorFilter`) apply to a leaf widget, never to a parent group.

HARD RULE: no `Opacity(` widget and no `Clip.antiAliasWithSaveLayer` inside a list row or an animation
tick; a `// perf:` comment with a measured frame time is the only exemption.

## Isolates

HARD RULE: synchronous non-UI work expected to exceed 4 ms — JSON bodies > 50 KB, image processing,
crypto, diffing lists > 1 000 items — runs in `Isolate.run()`; the result crosses back once, immutable.

```dart
// lib/core/network/api_envelope.dart — decode threshold lives in ONE place
Future<T> decodeBody<T>(String body, T Function(Object? json) fromJson) {
  if (body.length < 50 * 1024) return Future.value(fromJson(jsonDecode(body)));
  return Isolate.run(() => fromJson(jsonDecode(body))); // Isolate.exit transfers, no copy
}
```

- Long-lived workers use `Isolate.spawn` + ports; plugins inside an isolate need
  `BackgroundIsolateBinaryMessenger.ensureInitialized`; no `rootBundle`, `dart:ui` or widgets there. Drift
  already runs queries on its own isolate ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)).

## Startup and app size

- Before `runApp`: only what the first frame needs; any `Future` > 100 ms runs post-frame. Order and the
  deferred-init table: [architecture/app-startup.md](architecture/app-startup.md).
- `DeviceClass` (`lib/core/platform/device_class.dart`; `DeviceClass.of(context)` / `deviceClassProvider`; values
  `low` · `mid` · `high`) is decided ONCE in `bootstrap()` from device_info_plus 13.3.0 (2026): RAM ≤ 3 GB, or
  ≤ 4 CPU cores, or Android API < 29 → `low`; RAM ≥ 6 GB and ≥ 8 cores → `high`; otherwise `mid`. Consumers read
  the value, never recompute it: glass packs fall back to opaque surfaces ([standards/design-language.md](standards/design-language.md)),
  the image cache takes its low budget, lists halve `cacheExtent`, prefetch of further pages is off on `low`.
- Release builds: `flutter build appbundle --release --obfuscate --split-debug-info=build/symbols/<version>`;
  Play receives an AAB, sideload builds use `--split-per-abi`, never a fat APK. R8 + `shrinkResources`
  stay on; icons are `const IconData` so `--tree-shake-icons` applies.
- CI runs `--analyze-size` on every PR and diffs `*-code-size-analysis_*.json` against `main`; growth
  > 1 MB needs a line in the PR description naming the dependency or asset.
- Deferred components (Android, release/profile only) for a feature > 5 MB used by a minority: every import
  is `deferred as`, every use awaits `loadLibrary()`, one loading unit per component, verified in
  `deferred_components_loading_units.yaml` — debug mode does not defer.

## Perf gate (CI)

HARD RULE: `integration_test/perf/*_perf_test.dart` run in `--profile` on a physical device on every release
branch; the driver fails the job when p99 build or raster > 16 ms (8 ms on a 120 Hz device) or missed
frames > 1 % of `frame_count`. Budgets change only in a PR that touches this doc.

```dart
// test_driver/perf_driver.dart — summarize and gate (flutter_driver + integration_test_driver)
Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    for (final key in ['orders_scroll', 'detail_transition']) {
      final s = TimelineSummary.summarize(Timeline.fromJson(data![key] as Map<String, dynamic>));
      await s.writeTimelineToFile(key, pretty: true, includeSummary: true);
      final build = s.computePercentileFrameBuildTimeMillis(99);
      final raster = s.computePercentileFrameRasterizerTimeMillis(99);
      final missed = s.computeMissedFrameBuildBudgetCount() + s.computeMissedFrameRasterizerBudgetCount();
      if (build > 16 || raster > 16 || missed > s.countFrames() * 0.01) {
        throw StateError('$key over budget: build=$build raster=$raster missed=$missed');
      }
    }
  },
);
```

- Tests wrap the gesture in `binding.traceAction(() async {...}, reportKey: 'orders_scroll')` and cover at
  minimum: landing-list fling (2 000 px both ways), list → detail → back, tab switch. Run with
  `flutter drive --driver=test_driver/perf_driver.dart --target=integration_test/perf/orders_perf_test.dart --profile --no-dds`;
  pipeline placement: [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md).

## Anti-patterns

- `Widget _build...(BuildContext` helper methods for reusable UI; `Column(children: items.map(`.
- Watching the whole `OrderListState` at the screen root to read one field.
- `Opacity(opacity:` in an `itemBuilder` or inside `AnimatedBuilder.builder`; `Clip.antiAliasWithSaveLayer`.
- `ListView(shrinkWrap: true` inside a `SingleChildScrollView`; `IntrinsicHeight(` in a row.
- `jsonDecode(` on a response body with no size check; `compute(` in mobile-only code.
- `await Future.wait([remoteConfig, migrations, sdkInit])` before `runApp`.
- `RepaintBoundary(child: ListTile(` on every row; `operator ==` on a `Widget`.
- `EnableImpeller" android:value="false"`; `--bundle-sksl-path`; debug/emulator frame times in a PR.
- `flutter build apk` (fat) for distribution; `--analyze-size` growth > 1 MB with no explanation.

See also: [architecture/app-startup.md](architecture/app-startup.md) ·
[standards/images-and-assets.md](standards/images-and-assets.md) ·
[standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) ·
[architecture/state-management.md](architecture/state-management.md) ·
[standards/motion-and-haptics.md](standards/motion-and-haptics.md) ·
[operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) ·
[development/testing.md](development/testing.md)
