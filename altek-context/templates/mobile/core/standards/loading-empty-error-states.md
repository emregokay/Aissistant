# Loading, Empty and Error States

How a screen renders each phase of its view model's state: a skeleton over the real layout, four empty-state
variants, one error view with retry, and content that survives refresh and pagination failures. The state
rules behind these phases (keep-last-data, request-id guard, terminal transitions) are owned by
[architecture/state-management.md](architecture/state-management.md) and [standards/error-handling.md](standards/error-handling.md); this doc owns what the user sees.

## 1. Phase → surface

Every async surface resolves to exactly one phase, evaluated in this order: loading → error → empty → content.
Derive the phase in ONE helper beside the screen (`phaseOf(state)`), never with scattered `if`s inside `build()`.

| Phase | Condition | Surface |
|---|---|---|
| `loading` | first load, nothing to show | `AppSkeleton(enabled: true)` over the real layout (§2), visible after the 200 ms guard |
| `refreshing` | reload with data on screen (pull-to-refresh, resume) | content stays; the `AppRefresh` indicator is the only progress; no skeleton |
| `paginating` | next page in flight | content stays; footer row owned by [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) |
| `error` | `Failure`, nothing to show | `AppErrorView(failure:, onRetry:)` (§4); `ForbiddenFailure` → `AppEmptyState(variant: .noPermission)` |
| `errorWithData` | `Failure` while data is on screen | content stays; refresh failure → `showAppSnackBar(variant: .error)`, page failure → footer retry row; never `AppErrorView` |
| `empty` | loaded, zero items | `AppEmptyState(variant:)` (§3) |
| `content` | loaded, ≥ 1 item | the real layout |

<!-- IF:mobile.state=riverpod -->
```dart
enum AsyncPhase { loading, error, empty, content }

AsyncPhase phaseOf<T>(AsyncValue<List<T>> v) => switch (v) {
      AsyncValue(isLoading: true, hasValue: false) => .loading,
      AsyncValue(hasError: true, hasValue: false) => .error,
      AsyncValue(hasValue: true, :final value?) when value.isEmpty => .empty,
      _ => .content, // includes isRefreshing / isReloading and hasError && hasValue
    };
```
`isRefreshing`/`isReloading` and `hasError && hasValue` are `content` with an overlay (indicator or snackbar). The flag semantics are in the `AsyncValue` contract of [architecture/state-management.md](architecture/state-management.md).
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
AsyncPhase phaseOf(OrderListState s) => switch (s.status) {
      .initial || .loading when s.items.isEmpty => .loading,
      .error when s.items.isEmpty => .error,
      .loaded || .paginating || .error when s.items.isEmpty => .empty,
      _ => .content, // loading/paginating/error WITH items keep the content on screen
    };
```
<!-- /IF -->

Inside a scrolling screen the `loading`, `error` and `empty` surfaces are slivers of the same scroll tree
(`SliverFillRemaining(hasScrollBody: false, child: …)`), never a second `ListView`/`Center` swapped in — otherwise
pull-to-refresh and collapsing headers stop working on exactly the states where the user wants to retry.

## 2. Skeleton

skeletonizer 3.0.0 (date unverified) wraps the REAL layout fed with placeholder entities, so the skeleton can never drift
from the content that replaces it and there is no layout shift on handoff.

HARD RULE: a screen's loading state is `AppSkeleton` (`lib/core/widgets/app_skeleton.dart`, the only file that
imports `package:skeletonizer`) wrapping the screen's real list/card layout fed with placeholder entities; a
hand-built bone layout, a centered `CircularProgressIndicator` as a screen's loading state, or `Skeletonizer(`
outside that file is a defect.
HARD RULE: the skeleton becomes visible only after the 200 ms delay guard inside `AppSkeleton`; during the guard
window the surface keeps its previous content or stays blank (`Visibility(maintainSize: true)`) — a skeleton
that flashes on a 120 ms response is a defect.

| Rule | Value |
|---|---|
| Placeholder rows | 6 for lists, 1 per real slot for detail/forms; placeholder entities come from a `const` list in `presentation/models/<name>_placeholders.dart`, never from the repository |
| Shimmer | `ShimmerEffect(duration: Durations.extralong4)` — the one `Durations.` literal allowed in `lib/core/widgets/` ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)); a solid effect (no animation) when `MediaQuery.disableAnimationsOf(context)` is true |
| Handoff | opacity-only crossfade over `AppMotion.exit(context)` (150 ms); the skeleton never moves or scales out ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)) |
| Images | `AppImage` renders its placeholder box inside the skeleton; no network request starts while `enabled` is true |
| Refresh | `AppRefresh` sits OUTSIDE `AppSkeleton`: a skeletonized indicator paints as a static bone and never spins ([standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md)) |
| Spinner | `CircularProgressIndicator.adaptive` only inside a control for an action expected < 1 s (button, chip, footer row) |
| Semantics | `AppSkeleton` wraps the bones in `ExcludeSemantics` and exposes one `Semantics(label: l10n.loading, liveRegion: true)` |

```dart
// lib/core/widgets/app_skeleton.dart — contract (full implementation in examples/)
class AppSkeleton extends StatefulWidget {
  const AppSkeleton({super.key, required this.enabled, required this.child, this.delay = const Duration(milliseconds: 200)});
  final bool enabled; final Widget child; final Duration delay;
  @override State<AppSkeleton> createState() => _AppSkeletonState();
}
// _AppSkeletonState: a Timer(delay) armed when `enabled` flips to true sets `_show`; `enabled == false`
// cancels it. build(): Visibility(visible: !enabled || _show, maintainSize: true, maintainState: true,
//   child: Skeletonizer(enabled: enabled && _show, effect: reduceMotion ? solid : shimmer, child: child)).
```

## 3. Empty states

An empty surface is guidance, not an error. Every empty state renders through `AppEmptyState`; the variant picks
default icon, title and body (ARB keys, [standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)), overridable per surface.

| Variant | When | Content | Action |
|---|---|---|---|
| `noData` | loaded, zero records, no filter/search active | "No {{RESOURCES}} yet" + one line of value | create CTA when the user may create — never a dead end |
| `noResults` | zero records with a filter, search or tab scope active | "No results for …" | "Clear filters" that really resets the view model's filter |
| `offline` | zero records AND `NetworkFailure`/`TimeoutFailure` AND `ConnectivityService.isOnline == false` | "You're offline" | Retry (auto-retried on reconnect, §4) |
| `noPermission` | `ForbiddenFailure`, or the role may not see the surface | names the missing permission and who grants it | "Request access" or back |

HARD RULE: `AppEmptyState` requires `variant`; a filterable list branches `hasActiveFilters ? .noResults : .noData`;
`ForbiddenFailure` renders `.noPermission`; an empty surface never renders while the phase is `loading`.

- `dense: true` inside cards, sheets and sections ≤ 200 dp tall: icon + one line, no illustration.
- Illustrations: one stroke family, colors from `colorScheme`/`AppTokens` only; the style pack tunes `AppEmptyState` only through `AppStyle` slots and never by style name ([standards/component-system.md](standards/component-system.md)).
- Copy rules (title ≤ 40 chars, body ≤ 2 lines, CTA ends in a verb): [standards/design-craft.md](standards/design-craft.md).
<!-- IF:mobile.profile=enterprise -->
- Role-driven `noPermission` surfaces and the hide / read-only decision: [standards/role-based-ui.md](standards/role-based-ui.md).
<!-- /IF -->

## 4. Error view and retry

`AppErrorView(failure:, onRetry:)` is the only full-surface error. It resolves copy through
`failure.message(context.l10n)` (owner: [standards/error-handling.md](standards/error-handling.md)) and picks its icon by `Failure` type.

HARD RULE: a `Failure` with nothing on screen renders `AppErrorView`; an error is never rendered as an empty state
(the user reads "my data was deleted") and an empty result is never rendered as an error.
HARD RULE: when data is already on screen a failure keeps the content visible — `showAppSnackBar(variant: .error)` for a refresh,
the footer retry row for a page — and never replaces the list with `AppErrorView` or a skeleton.

| Rule | Value |
|---|---|
| Retry | `onRetry` calls the view model's reload; the state enters `loading`, so the skeleton replaces the error view (§1 order); the view model guards it busy-return |
| Auto-retry | `AppErrorView` subscribes to `ConnectivityService.onlineRestored` ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) and calls `onRetry` exactly once per restore event when `failure` is `NetworkFailure` or `TimeoutFailure`; never for other failures |
| `compact: true` | sections, cards, bottom sheets: icon + one line + text-button retry, ≤ 120 dp |
| Not found | `NotFoundFailure` → title + "Go back" (`context.pop()`), no retry button |
| Session | `UnauthorizedFailure` never reaches `AppErrorView`; the session flow owns it |
| Detail | the error view shows no `code`, `requestId` or `cause` text; copy-to-clipboard of a request id is a debug-build affordance only |

## 5. Mutation and optimistic feedback

| Action | Feedback |
|---|---|
| Toggle / star / reorder | optimistic flip, no spinner; `AppHaptics.toggle()`; on `Err` rollback + `showAppSnackBar(variant: .error)` |
| Delete | optimistic removal + undo snackbar (5 s) — pattern in [standards/notification-and-feedback.md](standards/notification-and-feedback.md) |
| Submit / create | `AppButton(loading: true)`, fixed label — contract in [standards/forms-and-validation.md](standards/forms-and-validation.md) |
| Task > 1 s in place (upload, export) | `AppProgress` determinate when progress is known, indeterminate otherwise, inside the surface |
| Non-interruptible task (payment confirm, wipe) | the only allowed blocking progress: `showAppDialog(barrierDismissible: false)` with `AppProgress`, bounded by the request timeout |

Rollback and snapshot rules: [architecture/state-management.md](architecture/state-management.md).

## 6. Tests

Every screen widget test covers the four phases (`loading`, `error`, `empty`, `content`) with view-model overrides,
pumps `const Duration(milliseconds: 250)` to pass the guard, asserts the `AppEmptyState` variant branch, and runs the
a11y guidelines ([standards/accessibility.md](standards/accessibility.md)). `pumpAndSettle` never meets a shimmer
([development/testing.md](development/testing.md)).

## Anti-patterns

- `Center(child: CircularProgressIndicator())` as a screen or tab body.
- `Skeletonizer(` or `import 'package:skeletonizer` outside `lib/core/widgets/app_skeleton.dart`.
- `AppSkeleton` without the guard (`delay: Duration.zero`) on a network-backed surface.
- `if (items.isEmpty) return AppEmptyState(` evaluated before `isLoading` is false.
- `AppEmptyState(` without `variant:`; `noData` while a filter chip is selected.
- `AppErrorView(` rendered while `state.items.isNotEmpty`.
- `Text(failure.toString())`, `Text('Something went wrong')` as an error surface.
- `ListView(children: [AppErrorView(...)])` swapped in for the sliver tree.
- `AppRefresh(child: ...)` placed inside `AppSkeleton`.
- A shimmer that keeps animating when `MediaQuery.disableAnimationsOf(context)` is true.

See also: [architecture/state-management.md](architecture/state-management.md) · [standards/error-handling.md](standards/error-handling.md) · [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) · [standards/component-system.md](standards/component-system.md) · [standards/notification-and-feedback.md](standards/notification-and-feedback.md) · [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) · [examples/list-screen-with-pagination.md](examples/list-screen-with-pagination.md)
