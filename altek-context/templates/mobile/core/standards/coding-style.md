# Coding style (Dart {{DART_VERSION}} / Flutter {{FLUTTER_VERSION}})

Identifier style, type design, async discipline, formatter and lint configuration, suppression and
generated-file policy. File placement, import order and the `part` ban are owned by
[architecture/project-structure.md](architecture/project-structure.md); the liveness check after
`await` by [architecture/state-management.md](architecture/state-management.md);
the logger by [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md).

## 1. Naming

| Element | Form | Example |
|---|---|---|
| Class, enum, typedef, extension, extension type, type parameter | `UpperCamelCase`; `T` + noun for generics | `OrderRepository`, `TItem` |
| Member, local, parameter, named constant, enum value | `lowerCamelCase` — never `SCREAMING_CAPS` | `maxRetries`, `OrderStatus.inProgress` |
| Private member or top-level | `_lowerCamelCase`; no `m_`/`s_` prefixes | `_requestId` |
| Acronym | capitalised as a word | `HttpClient`, `userId`, `apiBaseUrl` |
| Boolean | `is` / `has` / `can` / `should` prefix, positive sense | `isOnline`, `hasMore` — never `isNotReady` |
| Future-returning method | verb, no `Async` suffix (Dart convention) | `fetchPage`, `signOut` |
| Stream getter / method | `watch` prefix or plural noun | `watchAll()`, `connectivityChanges` |
| File | `snake_case.dart`, matches the main public type | `order_repository_impl.dart` |

Class suffixes (`Dto`, `Repository`, `RepositoryImpl`, `RemoteSource`, `Screen`, the view-model suffix) and
folder placement: [architecture/project-structure.md](architecture/project-structure.md). A class never
shares a name with an SDK type (`State`, `Theme`, `Navigator`, `Route`, `Image`).

HARD RULE: every name in code is English ASCII — identifiers, files, folders, route paths, storage
keys, ARB keys, analytics event names; only user-facing copy (ARB values, server content) is localized.

## 2. Types and immutability

| Kind of thing | Declaration | Notes |
|---|---|---|
| DTO, entity, view-model state | `@freezed sealed class X with _$X` + `const factory` | owner: [standards/models-and-serialization.md](standards/models-and-serialization.md) |
| Closed set of variants (`Failure`, `Result`, events, UI status) | `sealed class` root, `final class` leaves | exhaustive `switch`, no `default` |
| Typed id / unit wrapper | `extension type const UserId(String value) {}` | zero-cost; no `String` id crosses a repository boundary |
| Small value type (≤ 3 fields, one file, no JSON) | primary constructor `final class Money(final int minor, final String currency)` (Dart 3.13, 2026-08; exact parameter spelling unverified) | freezed when `copyWith`/JSON is needed |
| Ad-hoc multi-value return inside one file | record `({int count, String? cursor})` | never a public API across layers; a named class above 3 fields |
| Repository / service contract | `abstract interface class` | implemented, never extended |
| Everything else | `final class` by default; `base`/`interface` only with a written reason | `abstract class` only with ≥ 2 subclasses in the repo |

```dart
// dot shorthands (Dart 3.10, 2025-11) where the context type is known; patterns for destructuring
Widget build(BuildContext context) => switch (state) {
  Idle() => const SizedBox.shrink(),
  Loading(:final progress) => AppProgress(value: progress),
  Loaded(:final items) when items.isEmpty => const AppEmptyState(variant: .noData),
  Loaded(:final items) => Column(crossAxisAlignment: .stretch, children: [for (final i in items) ItemRow(i)]),
  Failed(:final failure) => AppErrorView(failure: failure, onRetry: viewModel.retry),
};
```

- Fields are `final`; locals are `final` unless reassigned (`prefer_final_locals`); `var` only for a
  reassigned local whose type is obvious. `late` only for `initState`-assigned controllers; `late` on a
  nullable or as "I will fix it later" is a defect.
- `const` constructors on every class that can have one; `const` widget literals in `build()`
  (`prefer_const_constructors`) — rebuild cost is owned by
  [standards/performance-budgets.md](standards/performance-budgets.md).
- `dynamic` appears only as `Map<String, dynamic>` in `fromJson`; elsewhere `Object?` plus a pattern
  match. No `as` cast on server data (owner: models-and-serialization).
- Collections: literals `[]`, `{}`, spreads and `if`/`for` elements; `List.from`, `..add` chains and
  `toList()` on an already-materialised list are defects. Public collection returns are
  `List<T>`/`Map<K, V>` built once, treated as immutable (`UnmodifiableListView` when exposed from a cache).

HARD RULE: a `switch` over a `sealed` type or an `enum` has no `default` and no wildcard `_` arm;
adding a leaf must fail compilation at every unhandled site.

## 3. Async rules

| Rule | Value |
|---|---|
| Fire-and-forget | `unawaited(future)` from `dart:async` with a comment why; `unawaited_futures` + `discarded_futures` lints are errors |
| `build()` | synchronous; never creates a `Future`, `Stream`, controller or `Timer`; async work starts in the view model or `initState` |
| `FutureBuilder` / `StreamBuilder` | only with a `Future`/`Stream` stored in a field or the view model; a `future:` expression evaluated in `build` recreates the request every rebuild |
| After `await` | liveness check per [architecture/state-management.md](architecture/state-management.md); `BuildContext` is used only after `context.mounted` |
| Subscriptions, timers, controllers | field + `cancel()`/`dispose()` when the owning widget or view model is disposed; a `Timer.periodic` without a disposer is a leak |
| Chaining | `await` in sequence; `.then(` only to adapt a callback API; no `async` closure passed where a sync one is expected (`setState(() async`) |
| Errors | `try`/`catch` only in `data/` (sources, mappers) and infrastructure; owner: [standards/error-handling.md](standards/error-handling.md) |
| Heavy work (> 4 ms, JSON > 50 KB) | `Isolate.run`/`compute`; owner: [standards/performance-budgets.md](standards/performance-budgets.md) |

HARD RULE: `build()` is never `async` and never evaluates a `Future`- or `Stream`-producing expression
(`FutureBuilder(future: repo.load())`, `StreamBuilder(stream: source.watch())`).

## 4. Formatting

| Rule | Value |
|---|---|
| Formatter | `dart format` tall style (Dart ≥ 3.7); `formatter: page_width: 80`, `trailing_commas: automate` in `analysis_options.yaml` |
| CI | `dart format --set-exit-if-changed .` (generated files carry their own `// dart format width=80` header) |
| Overrides | `// dart format off` and `// dart format width=` appear only in generated files |
| Line / file size | a `build()` above 80 lines or a file above 400 lines is split (extract widget or class, never a `part`) |
| Import order | `directives_ordering`; groups owned by [architecture/project-structure.md](architecture/project-structure.md) |

HARD RULE: `dart format --set-exit-if-changed` passes in CI at `page_width: 80`; a hand-written file
never carries a `// dart format` directive.

## 5. Lints and analyzer

```yaml
# analysis_options.yaml — very_good_analysis 11.0.0 (2026-09) + strict analyzer; one include only
include: package:very_good_analysis/analysis_options.yaml
analyzer:
  language: { strict-casts: true, strict-inference: true, strict-raw-types: true }
  errors:
    invalid_annotation_target: ignore      # freezed + json_serializable on factories
    deprecated_member_use: error           # forces migration at each quarterly SDK upgrade
    unawaited_futures: error
    discarded_futures: error
    avoid_print: error
  exclude: ['**/*.g.dart', '**/*.freezed.dart', '**/*.gr.dart', '**/*.mocks.dart', 'lib/core/l10n/generated/**']
formatter: { page_width: 80, trailing_commas: automate }
linter:
  rules: { public_member_api_docs: false, prefer_final_locals: true, avoid_dynamic_calls: true }
```

- Alternative, only when the team declines the strict set: `include: package:flutter_lints/flutter.yaml`
  (flutter_lints 6.0.0, 2025-06; official, minimal, const lints removed) plus the same `analyzer:` block
  and re-enabled `prefer_const_constructors`, `prefer_const_literals_to_create_immutables`.
<!-- IF:mobile.state=riverpod -->
- `custom_lint` (0.8.x, unverified) with `riverpod_lint` is the only analyzer plugin; CI runs
  `dart run custom_lint` after `flutter analyze`.
<!-- /IF -->
- After every SDK upgrade `dart fix --dry-run` returns no fixes before the PR merges; `WillPopScope`,
  `MaterialState*`, `textScaleFactor`, `describeEnum`, `DropdownButtonFormField(value:)` and
  `package:flutter/material.dart` in new code are zero-occurrence greps.

HARD RULE: `analysis_options.yaml` includes `package:very_good_analysis/analysis_options.yaml` (or the
documented flutter_lints alternative) with `strict-casts`, `strict-inference` and `strict-raw-types` all
`true`; `flutter analyze --fatal-infos --fatal-warnings` reports 0 diagnostics in CI.

## 6. Suppressions, generated files, output

| Rule | Value |
|---|---|
| Inline suppression | `// ignore: <rule> — why: <reason>` on the offending line; the reason names the constraint, not "lint is wrong" |
| File suppression | `// ignore_for_file:` only in generated files (they ship `type=lint`) |
| Project-wide | `analyzer.errors: <rule>: ignore` only for `invalid_annotation_target`; any other row needs an ADR link in a comment |
| Generated files | `*.g.dart`, `*.freezed.dart`, `*.gr.dart`, `*.mocks.dart`, `lib/core/l10n/generated/**` ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)) are excluded from analysis, format and coverage; commit and regeneration policy: [standards/models-and-serialization.md](standards/models-and-serialization.md) |
| Console output | `print(`, `debugPrint(`, `dart:developer` `log(`, `stdout.write(` are forbidden in `lib/`; `AppLogger` only |
| `part` files | generated companions only; owner: [architecture/project-structure.md](architecture/project-structure.md) |
| Doc comments | `///` on every public declaration in `core/` and on repository interfaces; the comment states why or the invariant, never restates the signature |
| Work markers | `// TODO(#123): …` carries an issue id; `// FIXME`, `// HACK`, `// TEMP` are forbidden — open the issue |
| Language | identifiers, comments and commit messages in English; user-facing text is an ARB key ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)) |

HARD RULE: every `// ignore:` sits on the offending line with a `why:` reason; `// ignore_for_file:`
appears only in generated files.
HARD RULE: no `print(`, `debugPrint(` or `dart:developer` `log(` in `lib/`; every diagnostic goes
through `AppLogger`.

## Anti-patterns

- `switch (failure) { … default: }`, `case _:` on a sealed type or enum.
- `FutureBuilder(future: repository.load())`, `Future<void> build(` in a widget, `setState(() async`.
- `repo.save(x);` without `await` or `unawaited(`; `Timer.periodic(` without a `cancel()` in `dispose`.
- `const MAX_RETRIES`, `kMaxRetries` as a class member, `_mCount`, `isNotEmpty` as a field name.
- `late String? name;`, `var items = <Order>[]` as a field, `List<dynamic>`, `json['x'] as String`.
- `include: package:flutter_lints/flutter.yaml` and `include: package:very_good_analysis/…` in one file.
- `// ignore_for_file: avoid_dynamic_calls` in a hand-written file; `// HACK`, `// FIXME` without an issue id.
- `print(response)`, `debugPrint('here')`, `log('…')` in `lib/`.
- `// dart format width=120`, `// dart format off` outside `*.g.dart`.
- `part 'order_screen_body.dart';` — a hand-written `part`.

See also: [architecture/project-structure.md](architecture/project-structure.md) · [architecture/state-management.md](architecture/state-management.md) · [standards/models-and-serialization.md](standards/models-and-serialization.md) · [standards/error-handling.md](standards/error-handling.md) · [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md) · [standards/performance-budgets.md](standards/performance-budgets.md) · [development/testing.md](development/testing.md) · [development/dev-workflow.md](development/dev-workflow.md)
