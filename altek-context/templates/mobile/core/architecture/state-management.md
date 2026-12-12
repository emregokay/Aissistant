# State Management

How a view model holds, mutates and exposes screen state so that no screen ever shows a stale
response, a hanging spinner or an optimistic lie. §1–§6 apply to every view model; §7 maps them onto
the chosen library ({{STATE_MGMT}}).

## 1. One immutable state per view model

| Rule | Value |
|---|---|
| Shape | ONE `freezed` state class per view model: `status` + data + `Failure?` + in-flight flags in one object |
| Mutation | `copyWith` only; the UI never reads a view model's private fields |
| Derived values | getters on the state (`bool get canSubmit`), never stored copies that must be kept in sync |
| Error | keep the last data: an error transition carries the previous `items`/`detail`; only `failure` changes |
| Purity | a view model imports no `material_ui`, no `BuildContext`, no `GoRouter`; it talks to repositories/use cases |
| Loading | every `loading` transition has a terminal transition in a `finally`/`guard` — the UI contract is owned by [standards/error-handling.md](standards/error-handling.md) |

HARD RULE: a view model exposes exactly one immutable state object; screens never hold server data in `setState` fields.
HARD RULE: an error transition never drops the previously loaded data (`items`, `detail`, `page`) from the state.

## 2. Scope table

| Scope | Holds | Lifetime | Example |
|---|---|---|---|
| App | session, connectivity, feature flags, theme/locale | process | `SessionManager`, `ConnectivityService`, the theme-mode view model (persists `StorageKeys.themeMode`) |
| Route | state of one routed screen and its sub-widgets | until the route pops | `OrderDetail(id)` |
| Screen | tab-shell branch state that must survive tab switches | shell lifetime | `OrderList` inside `StatefulShellRoute` |
| Widget | ephemeral UI state (expanded, text being typed, hover) | widget lifetime | `StatefulWidget` + `setState` |

Promote a view model to App scope only when ≥ 2 unrelated screens read it. Two injected view models of the same type on one widget path shadow each other: one owner per type per path.

## 3. Concurrency: request-id guard vs busy-return

| Trigger | Guard | Reason |
|---|---|---|
| User-driven reload: search text, filter, sort, tab, pull-to-refresh with new params | request-id — the newest request wins | busy-return would drop the user's latest intent and land the old response under new chips |
| Idempotent reload of the same params (retry button, resume) | busy-return (`if (state.isBusy) return;`) | a second identical request adds nothing |
| Pagination `loadMore` | busy-return on `isPaginating` + request-id on the base list | a page append must match the list it extends |
| Submit (create/update/delete) | one in-flight per target: `droppable` semantics | double taps must not double-write |

```dart
int _requestId = 0;

Future<void> load(OrderFilter filter) async {
  final id = ++_requestId;
  state = state.copyWith(status: .loading, filter: filter);
  final result = await _repository.list(filter);
  if (id != _requestId) return; // stale response: a newer load owns the state
  // ... apply result
}
```

HARD RULE: a response is applied only when its request id equals the current one; stale successes AND stale errors are dropped.

The superseded request's `CancelToken` is cancelled, and every view model cancels its token in its dispose hook ([standards/networking.md](standards/networking.md)); timers and polling inside a view model stop on `AppLifecycleState.paused` ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)).

## 4. After every `await`

HARD RULE: after an `await` a view model checks it is still alive (the library's liveness check, §7) before writing state, and a widget checks `context.mounted` before using `context`. A screen closed mid-request (swipe back right after tapping like) must not throw or write into a dead object.

## 5. Optimistic update + rollback

| Step | Action |
|---|---|
| 1 Snapshot | `final previous = state;` |
| 2 Patch | `state = state.copyWith(items: patched)` — UI flips immediately, no spinner |
| 3 Commit | `await _repository.toggle(id)`; idempotent replies ("already done": 409 on like, 404 on unlike) count as success |
| 4 Settle | `Err` → `state = previous.copyWith(failure: f)` + feedback via [standards/notification-and-feedback.md](standards/notification-and-feedback.md); `Ok` → silent reconcile from the server record |

Optimistic only for predictable, fast actions (toggle, star, reorder, delete). Create/import/report flows show pending UI. Optimistic without rollback is forbidden. A toggle the user can tap repeatedly commits through `ToggleSync` — one request for the settled value ([standards/request-pacing.md](standards/request-pacing.md)).

## 6. Side effects

One-shot effects (snackbar, navigation, dialog) are consumed by a listener, never produced in `build()`. The listener clears the effect (`failure: null`, `effect: null`) after consuming it so a rebuild never replays it.

<!-- IF:mobile.state=riverpod -->
## 7. Riverpod

flutter_riverpod 3.4.3 (2026-09) + riverpod_annotation 4.0.7 + riverpod_generator 4.0.9 (2026-09); `riverpod_lint` via custom_lint 0.8.x (unverified). Codegen only; `package:flutter_riverpod/legacy.dart` (`StateProvider`, `StateNotifierProvider`, `ChangeNotifierProvider`) is forbidden.

| Need | Shape | Provider name |
|---|---|---|
| Async screen data + mutations | `@riverpod class OrderList extends _$OrderList` → `AsyncNotifier` | `orderListProvider` |
| Sync UI state (filters, form draft) | `@riverpod class OrderFilterState extends _$OrderFilterState` → `Notifier` | `orderFilterStateProvider` |
| Read-only derived/async value | `@riverpod Future<Order> order(Ref ref, {required String id})` | `orderProvider(id: id)` |

```dart
@riverpod
class OrderList extends _$OrderList {
  @override
  Future<List<Order>> build() async => switch (await ref.watch(orderRepositoryProvider).list()) {
        Ok(:final value) => value,
        Err(:final failure) => throw failure, // a thrown Failure becomes AsyncError(failure)
      };

  Future<void> archive(String id) async {
    state = const AsyncLoading<List<Order>>().copyWithPrevious(state); // keeps data → isRefreshing
    final next = await AsyncValue.guard(() async {
      final repo = ref.read(orderRepositoryProvider);
      if (await repo.archive(id) case Err(:final failure)) throw failure;
      return switch (await repo.list()) { Ok(:final value) => value, Err(:final failure) => throw failure };
    });
    if (!ref.mounted) return;
    state = next;
  }
}
```

### `AsyncValue` contract

| State | Flags | Meaning |
|---|---|---|
| `AsyncLoading`, `hasValue == false` | `isLoading` | first load → skeleton |
| `AsyncLoading`, `hasValue == true` | `isRefreshing` (after `ref.invalidate`/`refresh`) or `isReloading` (a watched dependency changed) | keep content, show progress |
| `AsyncError`, `hasValue == true` | `hasError && hasValue` | keep content, show banner (§1 keep-last-data) |
| `AsyncError`, `hasValue == false` | `hasError` | error view + retry |
| `AsyncData` | `hasValue` | content |

`value` returns `null` on error in Riverpod 3; `requireValue` is for tests only. UI mapping: [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md).

### Widget access

| Call | Where | Purpose |
|---|---|---|
| `ref.watch(p)` / `ref.watch(p.select((s) => s.field))` | `build()` only | rebuild on change; `select` whenever one field of a large state is needed |
| `ref.read(p.notifier)` | callbacks, `onPressed`, `initState` | call a method once |
| `ref.listen(p, (prev, next) {...})` | `build()` | one-shot effects (§6); never `ref.read` in `build()` |

- Liveness after `await` (§4): `if (!ref.mounted) return;` before every `state =` that follows an `await`.
- Default is `autoDispose` (codegen): a provider dies when its last listener leaves. `@Riverpod(keepAlive: true)` only for app-scope state (session, connectivity, repositories); `ref.onDispose` cancels tokens and subscriptions.
- Family parameters are value types with `==` (`String`, records, `freezed`); never a whole entity or a `BuildContext`.
- Riverpod 3 pauses providers of invisible widgets; a stream that must run in the background needs `keepAlive: true` and an explicit `ref.listen` from an app-scope owner.
- Riverpod 3 retries failed providers with exponential backoff (200 ms → 6.4 s). `ProviderScope(retry: appRetryPolicy)` (`lib/app/retry_policy.dart`, code in [examples/app-bootstrap-and-router.md](examples/app-bootstrap-and-router.md)) returns `null` for `UnauthorizedFailure`, `ForbiddenFailure`, `NotFoundFailure`, `ValidationFailure` and after 3 attempts; it retries only `NetworkFailure`/`TimeoutFailure`.
- Mutations (`package:riverpod/experimental/mutation.dart`, idle/pending/success/error for a submit button) and offline persistence are experimental: pin the exact version and import them from ≤ 1 helper file; caching stays in repositories ([standards/repositories-and-caching.md](standards/repositories-and-caching.md)).
<!-- /IF -->

<!-- IF:mobile.state=bloc -->
## 7. Bloc

flutter_bloc 9.1.1 (2025-05) + bloc_concurrency 0.3.0 (date unverified); hydrated_bloc 11.0.0 (2026-04) optional for UI preferences only (never tokens or PII — [standards/security-and-privacy.md](standards/security-and-privacy.md)).

`Cubit<XxxState>` by default; `Bloc<XxxEvent, XxxState>` with a sealed `XxxEvent` (`final class` leaves) only when events overlap (search, typeahead, queued writes).

```dart
enum OrderListStatus { initial, loading, paginating, loaded, error }

@freezed
sealed class OrderListState with _$OrderListState {
  const OrderListState._();
  const factory OrderListState({
    @Default(OrderListStatus.initial) OrderListStatus status,
    @Default(<Order>[]) List<Order> items,
    Failure? failure,
  }) = _OrderListState;
  bool get isBusy => status == .loading || status == .paginating;
}
```

| Event kind | `transformer:` | Example |
|---|---|---|
| Search / filter / typeahead | `restartable()` | cancel the in-flight query when a new one arrives |
| Submit button | `droppable()` | ignore taps while one is in flight |
| Ordered writes (reorder, outbox) | `sequential()` | preserve order |
| Independent reads proven safe | `concurrent()` | parallel detail prefetch |

HARD RULE: every `on<Event>` passes an explicit `transformer:`; the implicit `concurrent()` default is forbidden. A `Cubit` has no transformer and uses the §3 request-id guard.
HARD RULE: `if (isClosed) return;` precedes every `emit` that follows an `await` — bloc 9 throws `StateError` on emit after close.

- `BlocBuilder` renders; `BlocListener` consumes one-shot effects; `BlocSelector`/`buildWhen` narrow rebuilds to the fields a widget reads; `listenWhen` fires once per transition (`prev.failure == null && next.failure != null`).
- flutter_bloc 9 invokes listeners only while the widget is mounted: an effect expected after a pop belongs to the caller's listener, not the popped screen's.
- Every transition that leaves `error` sets `failure: null` explicitly.
<!-- /IF -->

## Anti-patterns

- `setState(` holding `items`/`detail` fetched from a repository — view-model state.
- `if (state.isBusy) return;` inside a filter/search setter — request-id guard.
- `await` followed by a state write without the §4 liveness check.
- `BuildContext`, `GoRouter` or `ScaffoldMessenger` referenced inside a view model.
- Optimistic patch with no `previous` snapshot and rollback.
<!-- IF:mobile.state=riverpod -->
- `import 'package:flutter_riverpod/legacy.dart'`, `StateProvider(`, `StateNotifierProvider(`.
- `ref.read(` inside `build()`; `ref.watch(` inside `onPressed`.
- `state.value!` or `requireValue` in a widget — pattern-match the `AsyncValue`.
- `@Riverpod(keepAlive: true)` on a screen notifier.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
- `on<` without `transformer:`.
- `emit(` after `await` without `if (isClosed) return;`.
- `abstract class XxxState extends Equatable` hierarchies with `is` checks — single state + `status` enum.
- `getIt<XxxCubit>()..load()` throwaway instance that is never closed.
- `context.read<XxxCubit>().state` inside `build()` for rendering — `BlocBuilder`/`BlocSelector`.
<!-- /IF -->

See also: [architecture/dependency-injection.md](architecture/dependency-injection.md) · [standards/request-pacing.md](standards/request-pacing.md) · [standards/error-handling.md](standards/error-handling.md) · [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) · [standards/repositories-and-caching.md](standards/repositories-and-caching.md) · [standards/forms-and-validation.md](standards/forms-and-validation.md) · [development/testing.md](development/testing.md) · [examples/feature-example.md](examples/feature-example.md)
