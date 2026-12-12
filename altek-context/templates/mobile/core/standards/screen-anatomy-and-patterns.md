# Screen Anatomy and Patterns

Every routed screen (`<Name>Screen` in `features/<feature>/presentation/screens/`) is exactly one of seven
screen types with a fixed anatomy, roots in `AppScaffold`, and scrolls as ONE sliver tree. This doc owns the
types, the scaffold slots, the scroll/refresh/pagination contracts and the overlay decision; what each state
looks like is [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md).

## Screen types

| Type | Is | Anatomy, top → bottom | Opens from |
|---|---|---|---|
| **TabShell** | the app frame: `StatefulShellRoute.indexedStack`, one `Navigator` per branch | `NavigationBar` (< 600 dp) or `NavigationRail` (≥ 600 dp) + the current branch root | `/` ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)) |
| **List** | one collection to scan, filter and open | `SliverAppBar` (title, ≤ 2 actions) → search/filter sliver → `SliverList` → pagination footer → `SliverFillRemaining` for empty/error; FAB = the collection's create action | a tab root, a Detail section |
| **Detail** | one record: facts, related items, next step | `SliverAppBar.medium` (title collapses from a `Hero` cover) → key facts `AppCard` → related rows (≤ 5 + "View all") → actions; primary action in `bottomBar` | a List row, a deep link |
| **Form** | create or edit one record (≤ 12 fields) | app bar with Close/Back → scrollable `AppTextField`s → sticky `bottomBar` with ONE primary `AppButton` ([standards/forms-and-validation.md](standards/forms-and-validation.md)) | a List FAB, a Detail "Edit" |
| **Settings** | configuration, no collection | grouped `AppListTile` sections with headers → "About" → account actions last; destructive (sign out, delete account) at the very bottom in `destructive` tone | the profile tab or app bar menu |
| **Onboarding** | first-run value and permissions | `PageView` (≤ 3 pages) → page indicator → primary CTA + "Skip" on every page | router guard before the shell |
| **ModalFlow** | a multi-step task that leaves and returns (checkout, wizard) | full-screen route (`fullscreenDialog: true`), Close (X) left, "Step 2 of 4" title, Next in `bottomBar`; `PopScope` confirms discard when dirty | a primary action on List/Detail |

- Overlays (`AppSheet`, `AppDialog`) are not screens: they carry no type and belong to the screen under them.
  The error route (`/not-found`) is a Detail-shaped screen with `AppErrorView` and one action home.
- The class name ends with the type when the noun is ambiguous: `OrdersListScreen`, `OrderDetailScreen`,
  `OrderFormScreen`, `SettingsScreen`, `OnboardingScreen`, `CheckoutFlowScreen`.
<!-- IF:mobile.profile=consumer -->
- Onboarding content (value-first, delayed sign-in, permission priming): [standards/onboarding-and-first-run.md](standards/onboarding-and-first-run.md).
<!-- /IF -->
<!-- IF:mobile.profile=enterprise -->
- Two-pane List + Detail at ≥ 840 dp and dense rows: [standards/enterprise-ux-conventions.md](standards/enterprise-ux-conventions.md).
<!-- /IF -->

HARD RULE: a screen that fits no row is split until each part fits one — no eighth type, no hybrid. A List
with an embedded editable form is a List plus a Form route; a Detail that paginates a collection is a List.

## AppScaffold slots

```dart
// lib/core/widgets/app_scaffold.dart — the ONLY root of a routed screen
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.body,            // a CustomScrollView (slivers) or a non-scrolling fixed layout
    this.appBar,                   // PreferredSizeWidget for fixed bars; sliver app bars live inside body
    this.bottomBar,                // sticky actions / NavigationBar; padded by paddingOf.bottom + viewInsets
    this.fab,                      // ≤ 1; unique heroTag per branch
    this.banner,                   // state strip above body (offline, read-only, maintenance)
    this.detail,                   // second pane at ≥ 840 dp (List + Detail); null = single pane
    this.safeTop = true,           // false only when a sliver app bar handles the top inset (SliverSafeArea)
    this.resizeForKeyboard = true, // false on List screens, true on Form/ModalFlow
    this.quiet = false,            // true = quietStylePack for the subtree (forms ≥ 6 fields, lists/tables, settings, bulk)
  });
}
```
Slot contract (incl. `quiet`, `detail`): [standards/component-system.md](standards/component-system.md).

Edge-to-edge is always on; `AppScaffold` caps content at `tokens.contentMaxWidth` (840 dp) and centers it
on wider windows ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).

## One scroll tree

```dart
AppRefresh(                                   // 1 — outside the skeleton (see below)
  onRefresh: viewModel.refresh,                // the screen's view model
  child: AppSkeleton(                          // 2 — bones over the REAL layout while loading
    enabled: state.isLoading,
    child: CustomScrollView(slivers: [          // 3 — the ONE scroll tree
      const SliverAppBar.medium(title: Text('Orders')),
      switch (state) {
        OrdersLoaded(:final items) when items.isEmpty =>
          const SliverFillRemaining(hasScrollBody: false, child: AppEmptyState(variant: .noResults)),
        OrdersError(:final failure) =>
          SliverFillRemaining(hasScrollBody: false, child: AppErrorView(failure: failure, onRetry: retry)),
        _ => SliverList.builder(itemCount: itemCount, itemBuilder: buildRow),
      },
      const PaginationFooter(),                 // 4 — sliver footer, 4 states (presentation/widgets/pagination_footer.dart)
    ]),
  ),
)
```

HARD RULE: a scrolling screen is ONE `CustomScrollView` (or a `NestedScrollView` whose tab bodies are
`CustomScrollView`s); empty, error and offline states render as `SliverFillRemaining(hasScrollBody: false)`
inside that tree, never as a `Center`/`ListView` swapped in for the whole body. A swapped body kills
pull-to-refresh and app-bar collapse exactly on the states where the user needs them.

HARD RULE: `AppRefresh` wraps `AppSkeleton`, never the reverse. The skeleton paints its subtree as static
bones, so an indicator inside it renders but never animates, and a refresh that re-emits `loading` would
hide the indicator mid-gesture. Order: `AppRefresh > AppSkeleton > CustomScrollView`.

- `AppRefresh` arms only on a user drag (`ScrollStartNotification.dragDetails != null`), never on a ballistic
  or programmatic scroll; inside a `NestedScrollView` it sits above the outer view with
  `notificationPredicate: (n) => n.depth == 2`, and the depth is pinned by a widget test, not guessed.
- Lists > 20 items use `SliverList.builder`/`SliverFixedExtentList` (`itemExtent` for uniform rows); no
  `shrinkWrap: true`, no `ListView` inside a `Column` inside a scroll view
  ([standards/performance-budgets.md](standards/performance-budgets.md)). On ≥ 840 dp windows a collection
  is a `SliverGrid` with `maxCrossAxisExtent` or sits inside the content cap; a full-width list fails review.

## Pagination UI contract

Data contract (`PagedResult<T>`, cursor, page size {{DEFAULT_PAGE_SIZE}}, dedupe):
[standards/repositories-and-caching.md](standards/repositories-and-caching.md). UI contract:

| Piece | Rule |
|---|---|
| Trigger | `itemBuilder` calls `loadMore()` when `index >= items.length - 5 && hasMore && !isLoadingMore`, and after a failed page only once `PagingBackoff.canLoad` ([standards/request-pacing.md](standards/request-pacing.md)); never pixel math in a `ScrollController` listener |
| Guard | the view model ignores a second `loadMore()` in flight and drops a stale response by request id ([architecture/state-management.md](architecture/state-management.md)) |
| Footer: idle | `SliverToBoxAdapter(SizedBox.shrink())` — 0 dp |
| Footer: loading | 56 dp row with `AppProgress.circular(size: 24)` centered |
| Footer: error | 56 dp row: `AppErrorView.compact(failure: pageFailure, onRetry:)` ("Couldn't load more" + text-variant Retry); loaded items stay |
| Footer: end | `labelMedium` caption "You're up to date" only when ≥ 2 pages were loaded; otherwise idle |
| Refresh | resets to page 1 and the cursor; scroll offset is kept, never jumped to top |
| New items (live) | a "New items" pill over the list, tapped to scroll to top; items are never inserted above the viewport silently |

HARD RULE: pagination triggers from the `itemBuilder` index threshold (5 items before the end) and renders
its 4 footer states as slivers; a failed page never clears the list and never shows a full-screen error.

## Sheet vs dialog vs full-screen

| Situation | Surface | Threshold |
|---|---|---|
| Choose one of ≤ 6 options, sort/filter, share, context actions | `AppSheet` (snap 0.5) | fits without scrolling at text scale 2.0 |
| Short form or picker with scrolling content | `AppSheet` (snap 0.9, `scrollable: true`) | ≤ 5 fields, no dependent fields |
| Confirm, inform, one decision | `AppDialog` | title ≤ 1 line, body ≤ 2 sentences, ≤ 2 actions |
| Create/edit > 5 fields, dependent fields, attachments | Form screen | pushed route |
| Multi-step task with its own back stack | ModalFlow | ≥ 2 steps |
| Blocking app state (force update, maintenance, session expired) | full-screen gate in `MaterialApp.builder` ([architecture/app-startup.md](architecture/app-startup.md)) | — |

A sheet or dialog closes with its result (`Navigator.pop(sheetContext, value)`) and the caller awaits it; content
inside a sheet never pushes routes. Sheets honour `MediaQuery.viewInsetsOf` and `useSafeArea: true`.

HARD RULE: `showAppSheet` opens on the root navigator (`useRootNavigator: true`) — `showModalBottomSheet` defaults to
the nearest navigator, a branch's inside the tab shell, which leaves the `NavigationBar` tappable beside the barrier;
and a sheet or dialog pops with the `BuildContext` its builder received — the screen's context resolves the branch
navigator and pops the screen, leaving the sheet open.

## App bar, FAB and bottom navigation

- App bar: title ≤ 1 line (ellipsis), ≤ 2 icon actions + one overflow menu; List and Detail use
  `SliverAppBar.medium`/`.large`; Form and ModalFlow use a fixed `AppBar`. Back/close icons come from
  `Icons.adaptive`; the leading slot is never customised.
- FAB: ≤ 1 per screen, only on List roots for the collection's create action; never on Form, Settings or
  Detail. `heroTag` is unique per branch because `indexedStack` keeps every tab mounted. The FAB hides on
  scroll-down and returns on scroll-up.
- Bottom navigation: ≤ 5 destinations, labels always visible (`labelBehavior: alwaysShow`), one typed route
  per branch, re-tapping the current tab pops its branch to root
  ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)).
- Keyboard: Form/ModalFlow set `resizeForKeyboard: true` and scroll the focused field into view; List
  screens set `false` so the footer and FAB do not jump.

HARD RULE: the `NavigationBar` has at most 5 destinations and every destination shows its label; a sixth
destination moves under a "More" Settings-type screen.

## Anti-patterns

- `Scaffold(` or `CupertinoPageScaffold(` as a screen root in `lib/features/`.
- `isLoading ? Center(child: CircularProgressIndicator()) : ListView(` — a swapped body instead of slivers.
- `AppSkeleton(child: AppRefresh(` — inverted order; `SliverFillRemaining(child:` without `hasScrollBody: false`.
- `position.pixels >= maxScrollExtent - 200` as the pagination trigger; `shrinkWrap: true` in a sliver tree.
- `FloatingActionButton(` without `heroTag:`; two FABs on one screen; a FAB on a Form screen.
- `NavigationBar(destinations: [` with 6+ entries or `labelBehavior: onlyShowSelected`.
- A sheet that pushes a route; a dialog with 3 buttons; a form with > 5 fields in a half sheet.
- `showModalBottomSheet(` outside `app_sheet.dart`; `Navigator.of(context).pop()` with the screen's context inside a sheet builder.
- `SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp])` to "fix" a layout.

See also: [standards/component-system.md](standards/component-system.md) ·
[standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) ·
[standards/repositories-and-caching.md](standards/repositories-and-caching.md) ·
[architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) ·
[examples/list-screen-with-pagination.md](examples/list-screen-with-pagination.md)
