# Pitfalls — generic Flutter and mobile traps

Framework, platform and contract traps that cost real bugs in Flutter apps, written as symptom → cause → rule.
Each rule is stated in full by its linked owner; this file only helps you recognise the trap. Before "simplifying"
anything named below, read the entry. Add an entry in the same PR as the fix whenever a new trap costs a bug
([development/dev-workflow.md](development/dev-workflow.md) §6).

## Async and state

### 1. `BuildContext` used across an async gap
- Symptom: `Looking up a deactivated widget's ancestor`, a snack bar on a screen that is gone, or nothing happens.
- Cause: `await` then `Navigator.of(context)` / `showAppSnackBar(context, …)` after the route was popped.
- Rule: `if (!context.mounted) return;` after every `await` in a widget; side effects run from the view-model listener, not after the call ([architecture/state-management.md](architecture/state-management.md) §4).

### 2. `setState()` called after `dispose()`
- Symptom: `setState() called after dispose()` assertion in debug; silent stale writes in release.
- Cause: a stream subscription, timer or future completes after the `State` was disposed.
- Rule: server data never lives in `setState`; subscriptions and timers are fields cancelled in `dispose()`; a local `setState` after `await` checks `mounted` ([standards/coding-style.md](standards/coding-style.md) §3).

### 3. State write after the view model is disposed
<!-- IF:mobile.state=bloc -->
- Symptom: `StateError: Cannot emit new states after calling close` (flutter_bloc 9.1.1, 2025-05).
<!-- /IF -->
<!-- IF:mobile.state=riverpod -->
- Symptom: a Riverpod 3 (3.4.3, 2026-09) `ref` call throwing after the provider was disposed.
<!-- /IF -->
- Cause: a screen-scoped view model closed while its request was in flight (swipe back right after tapping).
- Rule: the state library's liveness check precedes every state write that follows an `await`; the view-model test covers the closed-after-`await` case ([architecture/state-management.md](architecture/state-management.md) §4, [development/testing.md](development/testing.md)).

### 4. Stale response overwrites newer state
- Symptom: the user changes the filter twice; the list shows results for the first filter.
- Cause: two requests race; the slower (older) response is applied last.
- Rule: request-id guard — a response is applied only when its id equals the current one; stale successes AND stale errors are dropped ([architecture/state-management.md](architecture/state-management.md) §3).

### 5. Busy-return drops a changed request
- Symptom: tapping "Apply" with a new value while a load is in flight does nothing; the UI never reflects the new input.
- Cause: `if (state.isLoading) return;` used where the newest input must win.
- Rule: busy-return (`droppable`) only for submit-type actions; reads that depend on input use the request-id guard (`restartable`) ([architecture/state-management.md](architecture/state-management.md) §3).

### 6. `FutureBuilder` recreating its future
- Symptom: a request fires on every rebuild; a flicker to the loading state on each keyboard or scroll event.
- Cause: `FutureBuilder(future: repo.load())` evaluates the expression inside `build()`.
- Rule: `build()` never creates a `Future`, `Stream`, controller or `Timer`; async work starts in the view model ([standards/coding-style.md](standards/coding-style.md) §3).

### 7. Timers and streams never disposed
- Symptom: requests keep firing on a hidden tab or after logout; memory grows per visit.
- Cause: `Timer.periodic` or `stream.listen` in `initState` with no `cancel()`; polling that ignores `Paused`.
- Rule: polling lives in the view model, starts on first visibility, cancels in `dispose`/`close` and on `Paused` ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md), [standards/coding-style.md](standards/coding-style.md) §3).

### 8. `BuildContext` lookups in `initState`
- Symptom: `dependOnInheritedWidgetOfExactType() … called before initState() completed` or a theme/locale read once and never updated.
- Cause: `Theme.of`, `MediaQuery.*Of`, `context.l10n` or a view-model read inside `initState`.
- Rule: inherited lookups happen in `build()` or `didChangeDependencies()`; `initState` creates controllers only and starts work through the view model ([standards/coding-style.md](standards/coding-style.md) §3).

## Navigation and deep links

### 9. Built-in deep linking and `app_links` both active
- Symptom: a tapped link opens the target twice, or the detail screen appears then is replaced by the login screen.
- Cause: Flutter's built-in deep linking (default since 3.27, date unverified) and app_links 7.2.2 (2026-10) both deliver the same URI.
- Rule: one transport per app; when `app_links` is chosen, `FlutterDeepLinkingEnabled` / `flutter_deeplinking_enabled` are `false` ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) §Deep links).

### 10. Pending navigation flushed in the splash's frame
- Symptom: a cold-start link flashes its screen, then the home tab replaces it.
- Cause: the queued `go` runs in the same frame as the splash gate's own navigation and is wiped by it.
- Rule: `PendingNavigation` flushes inside `addPostFrameCallback` and only while `navigationReady.value` is true ([architecture/app-startup.md](architecture/app-startup.md) §Navigation-ready contract).

### 11. Guard loop hits `redirectLimit`
- Symptom: `GoException: too many redirects` (go_router 18.0.2, 2026-09) on launch or right after login.
- Cause: the guard sends anonymous users to `/login` and `/login` back to `/`; auth routes missing from the public set.
- Rule: the public-route set is allowlisted in `RouteGuard.onEnter`; `redirectLimit` stays 5; the guard test runs every route × every auth state ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) §Guards).

### 12. `IndexedStack` mounts every tab at once
- Symptom: a burst of requests at startup; timers running on tabs the user never opened.
- Cause: `StatefulShellRoute.indexedStack` builds all branches; every branch root loads in `initState`.
- Rule: a branch loads on first visibility, pauses polling while hidden, and FAB `heroTag`s are unique per branch ([standards/performance-budgets.md](standards/performance-budgets.md) §Lists, [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md)).

### 13. Hero tag collisions
- Symptom: `There are multiple heroes that share the same tag within a subtree` at transition time, or no flight at all.
- Cause: every row carries `Hero(tag: 'cover')`, or the two ends sit on different navigators.
- Rule: tag = `'{{RESOURCE}}-${id}'`, one `Hero` per tag per route, both ends on the same navigator with the same decode width ([standards/motion-and-haptics.md](standards/motion-and-haptics.md) §Hero, [standards/images-and-assets.md](standards/images-and-assets.md)).

### 14. A sheet inside the tab shell
- Symptom: the `NavigationBar` stays tappable beside a bottom sheet; closing the sheet pops the screen behind it and leaves the sheet open.
- Cause: `showModalBottomSheet` defaults to the nearest navigator — a branch's inside `StatefulShellRoute`; the screen's `context` resolves that branch navigator.
- Rule: `showAppSheet` opens on the root navigator; a sheet or dialog pops with the context its builder received ([standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) §Sheet vs dialog vs full-screen).

### 15. A screen in a hidden tab keeps polling
- Symptom: a live screen left on another tab's stack, or under a root-navigator sheet, keeps polling and holding its live channel.
- Cause: `ModalRoute.isCurrent` stays true for the top route of a hidden branch and under a sheet on another navigator; nothing was pushed over it.
- Rule: active = every route up to the root on top of its navigator, branch selected, app resumed; the view model's timer runs only while active ([standards/request-pacing.md](standards/request-pacing.md) §3).

## Layout, text and images

### 16. Text-scale overflow
- Symptom: `RenderFlex overflowed` or clipped labels at system text scale 1.5–2.0; "fixed" by clamping to 1.2.
- Cause: fixed-height slots sized for 1.0×; `textScaleFactor` math instead of `TextScaler`.
- Rule: support ≥ 2.0×; wrap or `AutoSizeText` (`minFontSize` 11) in fixed slots; no clamp below 2.0 and none without an audit; goldens at 2.0× ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) §Text scaling).

### 17. `MediaQuery.of` rebuild storms
- Symptom: the whole screen rebuilds while the keyboard animates; jank on every inset change.
- Cause: `MediaQuery.of(context)` in hot `build` paths subscribes to every metric.
- Rule: `sizeOf`, `paddingOf`, `viewInsetsOf`, `textScalerOf`, `disableAnimationsOf` only ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).

### 18. Keyboard covers the field or the action bar
- Symptom: the focused field hides under the keyboard; the submit button is unreachable until the keyboard closes.
- Cause: `resizeToAvoidBottomInset: false`, a non-scrolling body, or a sheet that ignores `viewInsets`.
- Rule: body is a scroll view; sheets pad with `MediaQuery.viewInsetsOf(context).bottom`; bottom bars move via `AnimatedPadding` ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) §Keyboard insets).

### 19. Image-cache churn and fallback eviction
- Symptom: OOM on 2–3 GB Android devices; the placeholder/fallback image flashes for a frame on every card; a Hero shows a placeholder mid-flight.
- Cause: full-size decodes without `cacheWidth`; the rarely used fallback asset evicted from `ImageCache` and re-decoded.
- Rule: `AppImage` with `decodeWidthFor`; `AppImageFallback.keepResident()` in `bootstrap()`; both Hero ends share the decode width ([standards/images-and-assets.md](standards/images-and-assets.md)).

### 20. Refresh indicator inside the skeleton
- Symptom: the pull-to-refresh spinner appears but never rotates; a refresh that emits `loading` hides the indicator mid-gesture.
- Cause: `AppSkeleton` paints its subtree as static bones, including the indicator.
- Rule: `AppRefresh > AppSkeleton > CustomScrollView` — never the reverse ([standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) §One scroll tree).

### 21. Snack bar with an action never dismisses
- Symptom: an undo snack bar stays until tapped; an undo "commit" timer tied to dismissal never fires.
- Cause: since Flutter 3.38 (2025-11) a `SnackBar` with an `action` no longer auto-dismisses by default.
- Rule: `showAppSnackBar` always passes `duration` and `showUndoSnackBar` drives the commit with its own 5 s timer ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)).

## Tests

### 22. `pumpAndSettle()` with an infinite animation
- Symptom: a test "hangs" for the 10-minute settle timeout; CI looks slow, not red.
- Cause: a shimmer, indeterminate progress or repeating controller never settles.
- Rule: `pump(duration)` advances time; `pumpAndSettle` is never called while an indeterminate animation is on screen; a single test above 5 s is a defect ([development/testing.md](development/testing.md) §4).

## Platform, network and locale

### 23. Non-latin1 header values
- Symptom: every request throws for users whose device name or city contains `İ`, `Ş` or an emoji.
- Cause: `HttpClient` encodes header values as latin1; one non-latin1 character fails the request.
- Rule: every header built from device, locale or user data passes `headerSafe()` (transliterate, ASCII 0x20–0x7E, ≤ 128 chars) ([standards/networking.md](standards/networking.md) §Identity headers).

### 24. Locale-insensitive casing
- Symptom: `'istanbul'.toUpperCase()` → `ISTANBUL` (dotless I wrong for Turkish); e-mail comparison fails for `I`/`ı`.
- Cause: Dart's `toUpperCase()` / `toLowerCase()` use default Unicode mappings, not the locale.
- Rule: `StringCasingX.upper(locale)` / `lower(locale)` / `sentenceCase(locale)`; identifiers compared with ASCII rules; ARB text already in final case ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md) §Casing).

### 25. Cancelled custom-scheme launch on iOS
- Symptom: the user taps Cancel on "Open in <app>?" and the fallback opens the target anyway (or the browser).
- Cause: on iOS a cancelled custom-scheme launch is indistinguishable from a failed one, so the fallback chain continues.
- Rule: open third-party apps through their https universal link via `ExternalLinks.open`; custom schemes only on Android and only from the allowlist ([standards/platform-integration.md](standards/platform-integration.md) §Utilities).

### 26. A repeated tap becomes a request storm
- Symptom: six taps on a like send six requests; a failed next page is requested again on every frame while the user scrolls; the server answers 429.
- Cause: one request per tap; the pagination trigger fires again as soon as `isLoadingMore` is false.
- Rule: `ToggleSync`, `RefreshThrottle` and `PagingBackoff`, which honours `retryAfter` ([standards/request-pacing.md](standards/request-pacing.md)).

### 27. A resent upload fails after a token refresh
- Symptom: an upload that met an expired token fails right after a successful refresh: "The FormData has already been finalized".
- Cause: the 401 retry resends the same `FormData` object, which dio sends only once.
- Rule: `upload` takes `FormData Function() buildForm` and every resend builds a fresh form ([standards/networking.md](standards/networking.md) §Retry policy).
<!-- IF:auth.enabled -->

### 28. One sign-in tap spends two lockout attempts
- Symptom: a mistyped password locks the account after half the allowed attempts.
- Cause: the sign-in POST ran as optional-auth, so its 401 was resent without `Authorization`.
- Rule: credential submissions are `skipAuth`, never `authOptional`, and never resent; an optional-auth retry needs a request that carried `Authorization` ([standards/session-and-auth.md](standards/session-and-auth.md) §401 decision table).
<!-- /IF -->

## Anti-patterns

- Fixing a trap at the call site (`Future.delayed` before `context` use, `redirectLimit: 20`, `textScaleFactor: 1.0`, `pumpAndSettle(const Duration(seconds: 30))`) instead of applying the owner's rule.
- Removing a guard named here because "it never triggers locally" — these traps appear on slow networks, large text, foldables and release builds.
- Adding a project-specific incident here without generalising it to symptom → cause → rule and linking the owner.

See also: [development/ai-rules.md](development/ai-rules.md) · [development/feature-checklist.md](development/feature-checklist.md) · [architecture/state-management.md](architecture/state-management.md) · [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) · [development/testing.md](development/testing.md)
