# Motion and Haptics

Motion answers a question (where did this come from, what changed, what can I do next); haptics confirm
an action the user just took. Both are tokens, not decoration: every duration is an M3 `Durations.*`
value read through `AppMotion`, every curve is an `Easing.*` constant, every haptic goes through `AppHaptics`.

## Duration and easing tokens

`Durations.*` (50–1000 ms) and `Easing.*` ship with `material_ui` 1.5.0 (2026-09). The semantic names below are
the ONLY ones features use; raw `Durations.*` and `Duration(milliseconds:)` outside `lib/core/theme/` are off-token
([standards/design-tokens.md](standards/design-tokens.md)).

| `AppMotion.*` | M3 token | ms | Curve | Use |
|---|---|---|---|---|
| `micro` | `Durations.short2` | 100 | `Easing.standard` | checkbox, switch knob, ripple, tooltip, focus highlight |
| `exit` | `Durations.short3` | 150 | `Easing.emphasizedAccelerate` | anything leaving: dismiss, collapse, fade-out |
| `state` | `Durations.short4` | 200 | `Easing.standard` | color / size / selection change in place (`AnimatedContainer`) |
| `enter` | `Durations.medium2` | 300 | `Easing.emphasizedDecelerate` | anything arriving: expand, fade-in, snack bar, chip add |
| `surface` | `Durations.medium4` | 400 | `Easing.emphasizedDecelerate` | sheet / dialog / drawer open (close uses `exit`) |
| `transform` | `Durations.long2` | 500 | `Easing.emphasized*` pair | container transform, Hero flight, list → detail |

```dart
// lib/core/theme/app_motion.dart — the only reader of Durations.* and style.motionMultiplier
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/theme_context.dart';

abstract final class AppMotion {
  static Duration of(BuildContext context, Duration token) =>
      MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : token * context.style.motionMultiplier;

  static Duration micro(BuildContext c) => of(c, Durations.short2);
  static Duration exit(BuildContext c) => of(c, Durations.short3);
  static Duration state(BuildContext c) => of(c, Durations.short4);
  static Duration enter(BuildContext c) => of(c, Durations.medium2);
  static Duration surface(BuildContext c) => of(c, Durations.medium4);
  static Duration transform(BuildContext c) => of(c, Durations.long2);

  /// For APIs that take an AnimationStyle (sheets, snack bars, menus).
  static AnimationStyle style(BuildContext c, Duration token, {Curve curve = Easing.standard}) =>
      MediaQuery.disableAnimationsOf(c)
          ? AnimationStyle.noAnimation
          : AnimationStyle(duration: of(c, token), curve: curve);
}
// AnimatedContainer(duration: AppMotion.state(context), curve: Easing.standard, …)
```

`style.motionMultiplier` is the style pack's ONLY motion knob (1.0 default; a pack sets 0.6–1.2 in
[standards/design-language.md](standards/design-language.md)). Widgets consume the multiplier through `AppMotion`;
they never read it directly and never branch on the pack.

HARD RULE: every animated duration in `lib/features/` and `lib/core/widgets/` is an `AppMotion.*` call; `Durations.`, `Duration(milliseconds:` and `Curves.` (non-`Easing`) literals in those folders fail review. CI gate: `grep -rnE "Durations\.|Duration\(milliseconds|Curves\." lib/features lib/core/widgets` returns 0 lines.
HARD RULE: when `MediaQuery.disableAnimationsOf(context)` is true, every `AppMotion.*` duration is `Duration.zero`, shimmer / parallax / auto-advancing carousels stop, and route transitions become a 100 ms crossfade. No animation ships on a path that bypasses `AppMotion`.

## Page transitions

Set once in `AppTheme.build()` (`lib/core/theme/app_theme.dart`); routes never pass their own transition.

| Platform | Builder | Notes |
|---|---|---|
| Android | `FadeThroughPageTransitionsBuilder()` (animations 3.0.0, 2026-08) | M3 fade-through for peer and parent→child routes. Trade-off: it replaces `PredictiveBackPageTransitionsBuilder` (Android default since Flutter 3.38, 2025-11), so the predictive-back preview animation is lost; keep the predictive builder instead when the product wants the Android 16 back preview. Decide once, record in `app_theme.dart`. |
| iOS | `CupertinoPageTransitionsBuilder()` | native parallax push + interactive edge-swipe back; never replaced. |
| Reduced motion | `ReducedMotionPageTransitionsBuilder` (project-owned, `app_motion.dart`) | `FadeTransition(opacity: animation)` only; selected by `AppTheme.build(reduceMotion: true)` when `View.of(context).platformDispatcher.accessibilityFeatures.disableAnimations` is true; `app.dart` rebuilds on `didChangeAccessibilityFeatures`. |

Tab switches inside `StatefulShellRoute.indexedStack` do not animate (an `IndexedStack` swap, see
[architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)); a product that wants
a crossfade wraps the branch body in `AnimatedSwitcher(duration: AppMotion.state(context))`, never a page route.
Modal flows use `showAppSheet` / `showAppDialog` ([standards/component-system.md](standards/component-system.md)),
which pass `AppMotion.style(context, Durations.medium4)` as their `AnimationStyle`.

## Hero (shared element)

- Tag = `'{{RESOURCE}}-${id}'` (string, stable, unique per `Navigator`); a `Hero` tag constant lives beside the
  entity's UI model, never inline in two screens.
- Exactly one `Hero` per tag per route: a list whose rows all carry `Hero(tag: 'cover')` throws
  "multiple heroes share the same tag" at flight time. Rows pass `id`; `Hero` is omitted for rows without one.
- Both ends must sit in the SAME `Navigator`: a detail pushed on the root navigator from a shell-branch list
  gets no flight. Push the detail on the branch navigator or drop the `Hero`.
- Both ends render the same `ImageProvider` at the same decode size so the flight reuses one bitmap
  ([standards/images-and-assets.md](standards/images-and-assets.md)); a `Hero` around text or an icon is forbidden
  (font metrics differ per route → visible jump).
- `flightShuttleBuilder` only when the two ends differ in aspect ratio; default flight otherwise.
- Hero flight duration follows the route transition (`transform` class); no manual `Hero` timing.

## Implicit vs explicit animation

| Need | Use | Never |
|---|---|---|
| One property changes with state (color, size, padding, opacity, alignment) | `AnimatedContainer`, `AnimatedOpacity`, `AnimatedAlign`, `AnimatedSwitcher`, `AnimatedCrossFade`, `TweenAnimationBuilder` with `AppMotion.state` | an `AnimationController` for a single tween |
| Choreography (stagger, sequence), looping, gesture-driven progress | `AnimationController` + `SingleTickerProviderStateMixin`, `AnimatedBuilder`/`ListenableBuilder` with a cached `child`, `CurvedAnimation(curve: Easing.*)` | `setState` per tick; rebuilding the whole screen from the ticker |
| Fade in a scrolling list row | `FadeTransition` / `AnimatedOpacity` on the row | `Opacity(opacity: animation.value)` (saveLayer per row) |
| Entering list items | first mount only, ≤ 8 rows, 40 ms stagger, total ≤ 400 ms (`surface`) | re-running on pagination append, refetch, filter change or tab return |
| Shimmer | `Skeletonizer` effect owned by [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md); its 1000 ms period (`Durations.extralong4` inside `app_skeleton.dart`) is the ONE `Durations.` literal exempt from the HARD RULE above | hand-built gradient loops |

Every `AnimationController` is created in `initState` and disposed in `dispose`; a controller that repeats
(`repeat()`) stops in `deactivate` and when the hosting tab is not visible. Animated subtrees larger than one
row sit inside a `RepaintBoundary` (budget: [standards/performance-budgets.md](standards/performance-budgets.md)).

## 60 / 120 Hz safety

- Durations are time-based tokens; never count frames (`Future.delayed(const Duration(milliseconds: 16))` as "one
  frame", `for (var i = 0; i < 60; i++)` loops). A `Ticker` callback uses its `elapsed` argument.
- Work scheduled "after the animation" uses `controller.forward().then(…)` or `addStatusListener`, never a delay equal
  to the duration (120 Hz devices and the style multiplier change the real length).
- No allocation per tick: tweens, `Paint`s, `TextPainter`s and `Path`s are built once outside the ticker.
- Frame budget ≤ 8.3 ms at 120 Hz is verified in profile mode on a ProMotion iPhone and a 120 Hz Android device
  before a new animated component ships; iOS ProMotion needs `CADisableMinimumFrameDurationOnPhone` in `Info.plist`
  (unverified for Flutter 3.47 defaults; owned by [operations/platform-config.md](operations/platform-config.md)).
- Tests pump animations with `pump(duration)`; `pumpAndSettle` with a repeating controller hangs
  ([development/testing.md](development/testing.md)).

## When NOT to animate

| Situation | Rule |
|---|---|
| Data refetch, SWR re-emit, pagination append, pull-to-refresh result | no entrance / stagger / count-up; content swaps in place |
| Cold start first frame | no splash choreography before `authResolved` ([architecture/app-startup.md](architecture/app-startup.md)); logo is static |
| During scroll | no parallax or opacity tied to `ScrollController` offset in lists > 20 rows; sticky headers only |
| Error and empty states | fade in with `enter`; never bounce, shake or pulse |
| More than 2 concurrent entrance animations on one screen | reduce to the primary surface |
| `MediaQuery.accessibleNavigationOf(context)` is true | auto-dismiss timers (snack bars, toasts, carousels) pause; nothing moves while a screen reader reads |

## Haptics vocabulary

`AppHaptics` (`lib/core/platform/haptics.dart`) is the only caller of `HapticFeedback`. It is injected like any
service ([architecture/dependency-injection.md](architecture/dependency-injection.md)) and reads the user toggle
`StorageKeys.hapticsEnabled` (default on).

| `AppHaptics.*` | `HapticFeedback` | Fires on | Never on |
|---|---|---|---|
| `select()` | `selectionClick` | tab / segmented change, picker tick (Android only), slider detent | `CupertinoPicker` (iOS already ticks), every scroll tick |
| `toggle()` | `lightImpact` | switch, checkbox, chip select, pull-to-refresh armed | hover / focus / press-down |
| `confirm()` | `mediumImpact` | destructive confirm, drag-and-drop release, long-press menu open | list item tap (visual feedback is enough) |
| `success()` | `successNotification` | form submit succeeded, payment / scan completed | every successful GET |
| `error()` | `errorNotification` | form submit rejected, scan failed, biometric failed | validation while typing |
| `warning()` | `warningNotification` | leaving unsaved changes, going offline | notifications arriving in background |

- One haptic per user action, ≤ 20 ms (impact / selection / notification cues only); `HapticFeedback.vibrate()`
  and `heavyImpact` are forbidden (long buzz, battery, startles screen-reader users).
- A haptic is never the only feedback: the same event also changes something visible or announced
  ([standards/notification-and-feedback.md](standards/notification-and-feedback.md), [standards/accessibility.md](standards/accessibility.md)).
- Haptics fire from the view model's event handler or the catalog widget, never inside `build`, scroll callbacks,
  `AnimationController` listeners or background isolates.

HARD RULE: `HapticFeedback.` appears only in `lib/core/platform/haptics.dart`; features call `AppHaptics` methods.
HARD RULE: `HapticFeedback.vibrate()` and `heavyImpact` are never called; the longest haptic the app emits is a single notification cue.

## Anti-patterns

- `Duration(milliseconds: 280)`, `Durations.medium2`, `Curves.easeInOut` inside `lib/features/` or `lib/core/widgets/`.
- `const Duration(milliseconds: 16)` or `Future.delayed(...)` standing in for a frame or an animation's end.
- `Opacity(opacity: anim.value)` in a list; `setState(() {})` inside an `AnimationController` listener.
- `Hero(tag: 'image')` on every row; a `Hero` wrapping `Text`; Hero ends on different navigators.
- `AnimationController` without `dispose()`; `repeat()` on a hidden tab.
- Stagger or count-up re-running on refetch, pagination or filter change.
- `MaterialPageRoute(builder:)` or `CustomTransitionPage` with its own `transitionDuration` in a feature.
- `HapticFeedback.lightImpact()` in a widget; haptic in `onScroll`; `vibrate()`; haptic without a visible change.
- `if (style.motionMultiplier == 0.6)` or any branch on the pack instead of consuming `AppMotion`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/accessibility.md](standards/accessibility.md) · [standards/performance-budgets.md](standards/performance-budgets.md) · [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) · [standards/notification-and-feedback.md](standards/notification-and-feedback.md) · [standards/images-and-assets.md](standards/images-and-assets.md) · [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [development/testing.md](development/testing.md)
