# Responsive and Adaptive Layout

One layout tree serves every window the app can land in: a 360 dp phone, a 2.0× text-scale phone, an unfolded
foldable, a tablet in split-screen. Layout branches on window width and accessibility signals only; platform
differences are expressed through `.adaptive` constructors, never through a second widget tree.

## Window-size classes

Measured with `MediaQuery.sizeOf(context).width` (logical dp), never device type, `Platform.isIOS`, `Orientation`
or `shortestSide`. Thresholds are the M3 window-size classes (Flutter docs defer to them; 600 dp is the official
navigation threshold).

| Class | Width (dp) | Navigation | Panes | Content width | Dialogs |
|---|---|---|---|---|---|
| compact | < 600 | `NavigationBar` (≤ 5 destinations) | 1 | full width | full-width sheet or `AppDialog` |
| medium | 600–839 | `NavigationRail` | 1 (list-detail opt-in) | `tokens.contentMaxWidth` 840 centred | `AppDialog` ≤ `tokens.dialogMaxWidth` 560 |
| expanded | 840–1199 | `NavigationRail` | 2 (list + detail) | 840 per reading pane | 560 |
| large | 1200–1599 | extended `NavigationRail` or `NavigationDrawer` | 2 | 840 | 560 |
| extra-large | ≥ 1600 | `NavigationDrawer` | 2–3 | 840 | 560 |

```dart
// lib/core/utils/window_class.dart — the only place the thresholds are written
import 'package:material_ui/material_ui.dart';

enum WindowClass { compact, medium, expanded, large, extraLarge }

extension WindowClassX on BuildContext {
  WindowClass get windowClass => switch (MediaQuery.sizeOf(this).width) {
        < 600 => .compact,
        < 840 => .medium,
        < 1200 => .expanded,
        < 1600 => .large,
        _ => .extraLarge,
      };
  bool get isCompact => windowClass == .compact;
}
// AppScaffold reads context.windowClass once and picks NavigationBar / NavigationRail / NavigationDrawer.
```

- `AppScaffold` ([standards/component-system.md](standards/component-system.md)) owns the navigation component
  switch; screens never instantiate `NavigationBar` / `NavigationRail` themselves.
- Widgets inside a resizable region (cards in a grid, a detail pane) size themselves with `LayoutBuilder` on their
  own constraints, not on the window class.
- Full-width `ListView` rows on ≥ 600 dp are replaced by `GridView` with `SliverGridDelegateWithMaxCrossAxisExtent`
  (max extent 400 dp) or a `ConstrainedBox(maxWidth: tokens.contentMaxWidth)` centred column.
- `MediaQuery.of(context)` is never called in `build`; use `sizeOf`, `paddingOf`, `viewInsetsOf`, `textScalerOf`,
  `disableAnimationsOf`, `displayFeaturesOf` so a keyboard or text-scale change rebuilds only what depends on it.

HARD RULE: the numbers 600 / 840 / 1200 / 1600 appear only in `lib/core/utils/window_class.dart`; `Platform.isIOS`, `Platform.isAndroid`, `Orientation` and `MediaQuery.sizeOf(context).shortestSide` are never layout inputs. CI gate: `grep -rnE "Platform\.is(IOS|Android)|Orientation\.(portrait|landscape)|shortestSide" lib/features lib/core/widgets` returns 0 lines.

## Orientation policy

Android 16 (API 36, targetSdk since Flutter 3.47, 2026-08) ignores `screenOrientation`, `resizeableActivity=false`
and aspect-ratio limits on displays ≥ 600 dp, and a portrait-locked app is letterboxed on foldables while
`MediaQuery` never reports the unfolded size. Layouts therefore work in both orientations at every class.

HARD RULE: no `SystemChrome.setPreferredOrientations(...)` in `lib/app/` or `lib/core/`, and no `android:screenOrientation` on any activity ([operations/platform-config.md](operations/platform-config.md)). The single exception is a camera / scanner / signature capture route that locks in `initState` and restores `DeviceOrientation.values` in `dispose`; the lock never outlives the route.

<!-- IF:mobile.tablet -->
## Tablets and foldables

Target Android Adaptive Tier 2 ("Adaptive Optimized", guidelines renamed 2026-10); Tier 3 ("Adaptive Ready": no
letterboxing, critical tasks completable, basic keyboard / mouse / stylus) is the release floor.

| Rule | Artifact |
|---|---|
| Two-pane list-detail from `expanded` (≥ 840 dp): list stays, detail replaces the right pane; the same typed route renders in-pane or full-screen by `context.windowClass` | `AppScaffold(detail:)` slot; [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) for route reuse |
| Forms become two columns at ≥ 600 dp; a field never spans a hinge | `Wrap` / `Row` inside `ConstrainedBox(maxWidth: 840)` |
| Hinge and cutout avoidance: pane split follows `MediaQuery.displayFeaturesOf(context)` when a `DisplayFeatureType.hinge` is present | `AppScaffold` pane divider |
| Physical size (when it matters, e.g. camera preview) comes from `View.of(context).display.size`, not `MediaQuery` | capture screens |
| Keyboard: `Tab` order follows reading order, `Enter` submits forms, `Esc` closes sheets; focus ring visible | [standards/accessibility.md](standards/accessibility.md) |
| Test matrix before release: foldable 841×701 dp (unfolded) · 8-inch tablet 1024×640 · 10.5-inch tablet 1280×800 · resizable emulator with a fold/unfold and a split-screen resize | `integration_test/` + goldens per class ([development/testing.md](development/testing.md)) |
| Store listing ships tablet and foldable screenshots | [operations/store-compliance.md](operations/store-compliance.md) |

<!-- IF:mobile.profile=enterprise -->
Dense tables, bulk actions and large-screen conventions for internal apps:
[standards/enterprise-ux-conventions.md](standards/enterprise-ux-conventions.md).
<!-- /IF -->
<!-- /IF -->

## Safe areas and edge-to-edge

Flutter defaults to `SystemUiMode.edgeToEdge` (since 3.27) and Android 16 removes the opt-out; content draws under
both system bars, so every screen handles insets explicitly.

| Inset | Read via | Rule |
|---|---|---|
| Status bar, notch, home indicator (partially obscured) | `MediaQuery.paddingOf(context)` | `AppScaffold` wraps the body in `SafeArea(bottom: false)` and gives scroll views `SliverSafeArea` / bottom padding `paddingOf(context).bottom`; `Scaffold` already handles `AppBar` and `NavigationBar` |
| Custom bottom UI (sticky CTA bar, mini player, sheet footer) | `paddingOf(context).bottom` | added to the widget's own padding; never a hard-coded 34 dp |
| Keyboard (fully obscured) | `MediaQuery.viewInsetsOf(context).bottom` | see Keyboard insets |
| Insets ignoring the keyboard | `MediaQuery.viewPaddingOf(context)` | sheets that must keep the home-indicator gap while the keyboard is open |
| Hinges / cutouts | `MediaQuery.displayFeaturesOf(context)` | tablets section |

- `SystemUiOverlayStyle` follows `scheme.brightness` through one `AnnotatedRegion` in `AppScaffold`
  ([standards/design-tokens.md](standards/design-tokens.md)); full-bleed media screens override it route-scoped.
- `SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive*)` is route-scoped (video, scanner) and restored in `dispose`.

HARD RULE: `android:windowOptOutEdgeToEdgeEnforcement` never appears in any `styles.xml`, and `SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual / leanBack)` never appears in `lib/`. Every top-level route body is inside `AppScaffold` or wraps itself in `SafeArea` / `SliverSafeArea`.

## Keyboard insets

- `Scaffold.resizeToAvoidBottomInset` stays `true` (default); the body is a scroll view so the focused field can be
  brought into view ([standards/forms-and-validation.md](standards/forms-and-validation.md) owns scroll-to-field and `textInputAction`).
- A sheet with text input pads its content with `EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom)`
  inside `showAppSheet` (`isScrollControlled: true`); the sheet never exceeds 90 % of `sizeOf(context).height`.
- A bottom-anchored action bar moves with the keyboard via `AnimatedPadding(duration: AppMotion.state(context))`
  ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)); it never disappears while a field is focused.
- Keyboard dismiss: tapping outside a field unfocuses (`AppScaffold` `GestureDetector(onTap: FocusManager.instance.primaryFocus?.unfocus)`), `ScrollViewKeyboardDismissBehavior.onDrag` on long forms.
- Landscape phones (height < 480 dp with keyboard open) keep the submit action reachable: the form scrolls, the CTA is not pinned.

## Text scaling

Android 14+ scales text non-linearly, so scaling is a `TextScaler`, never a factor. The app renders every screen
usable at 2.0× (Android "Largest", iOS accessibility sizes); the preferred policy is NO clamp with fluid layouts.

| Rule | Artifact |
|---|---|
| Read scale with `MediaQuery.textScalerOf(context)`; scale a custom size with `textScaler.scale(size)`; `textScaleFactor` (deprecated since Flutter 3.16, 2023-11) never appears | `grep -rn textScaleFactor lib` → 0 |
| Fixed-height slots (navigation labels, chips, tab labels, KPI tiles, badges) use `AutoSizeText(maxLines: 1, minFontSize: 11, stepGranularity: 1)` (auto_size_text, version unverified); `minFontSize` is a multiple of `stepGranularity` or the package asserts | `App*` catalog widgets |
| Every other slot is fluid: `Flexible` / `Expanded` / `Wrap`, `maxLines` with `overflow: TextOverflow.ellipsis`, heights derive from content, never `SizedBox(height: 48)` around text | screens, list tiles |
| Icon-only chrome and decorative glyphs do not scale: `MediaQuery.withNoTextScaling(child: Icon(...))` | `AppScaffold` bars, `AppBadge` dot |
| Clamp only after a UX audit proves breakage above a value, never below 2.0: `MediaQuery.withClampedTextScaling(minScaleFactor: 1.0, maxScaleFactor: 2.0)` placed ONCE in `lib/app/app.dart` `builder`, with the audit date recorded in this doc's generated copy | `app.dart` |
| Goldens at scale 1.0 and 2.0, light + dark, for every catalog widget and key screen | [standards/accessibility.md](standards/accessibility.md), [development/testing.md](development/testing.md) |

HARD RULE: no `MediaQuery.withClampedTextScaling(maxScaleFactor: < 2.0)` anywhere, and no clamp at all until the audit is recorded. Text that cannot fit at 2.0× is redesigned (wrap, two lines, hide the label behind a tooltip), not shrunk below `minFontSize` 11.
<!-- IF:mobile.profile=enterprise -->
<!-- IF:mobile.kiosk -->
- The single accepted exception to the clamp rule: kiosk / shared-device mode fixes the text scale at 1.15 with `MediaQuery.withClampedTextScaling(minScaleFactor: 1.15, maxScaleFactor: 1.15)` inside `AppLockGate` (`lib/app/app.dart` `builder`), never in a feature; owner: [standards/kiosk-and-device-modes.md](standards/kiosk-and-device-modes.md).
<!-- /IF -->
<!-- /IF -->

## Scale helpers

Layout values come from tokens and constraints, not from a device-width multiplier.

HARD RULE: no global scale factor derived from screen width (`sizeOf(context).width / 390`, `flutter_screenutil`, `.w` / `.h` / `.sp` extensions, a `PhoneScale`-style singleton). Spacing is `context.tokens.space.*`, type is a `TextTheme` role, sizes adapt by window class and `LayoutBuilder`.

## Platform adaptivity

Material 3 is the single design language; Flutter already adapts transitions, back gesture, scroll physics,
scrollbars, fonts, text selection and overflow icons per platform. The product adds Cupertino chrome only where it
is noticed, through `.adaptive` constructors (`material_ui` 1.5.0, 2026-09; `cupertino_ui` 1.1.1, 2026-09).

| Surface | Use | Not |
|---|---|---|
| Switch, Checkbox, Radio, Slider | `Switch.adaptive`, `Checkbox.adaptive`, `Radio.adaptive`, `Slider.adaptive` | `Platform.isIOS ? CupertinoSwitch : Switch` |
| Indeterminate progress | `CircularProgressIndicator.adaptive` | hand-picked spinner per OS |
| Pull-to-refresh | `RefreshIndicator.adaptive` inside `AppRefresh` | `CupertinoSliverRefreshControl` in features |
| Alert dialog | `showAdaptiveDialog` + `AlertDialog.adaptive` inside `showAppDialog` | two dialog implementations |
| Back / share / more icons | `Icons.adaptive.arrow_back`, `.share`, `.more` | `Icons.arrow_back_ios` hard-coded |
| Date / time pickers, action sheets, segmented control | one app-owned wrapper in `lib/core/widgets/` that reads `Theme.of(context).platform` | `Platform.isIOS` in a screen |
| Page transitions, scroll physics, fonts, text selection | framework defaults ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)) | `BouncingScrollPhysics()` forced everywhere |

- `Theme.of(context).platform` (overridable in tests and goldens) is the only platform read, and only inside
  `lib/core/widgets/`; `dart:io` `Platform` never appears in presentation code.
- `flutter_platform_widgets` is discontinued (10.0.1, 2026-02) and is not added.
- Material 3 Expressive and iOS 26 Liquid Glass are not in-framework (2026-10); style packs emulate them with tokens
  ([standards/design-language.md](standards/design-language.md)); no community platform-view "native glass" packages.

## Testing widths

Goldens and widget tests run at 360×800 (compact small), 390×844 (compact), 600×960 (medium) and 840×1180
(expanded) at text scale 1.0 and 2.0; `tester.view.physicalSize` / `devicePixelRatio` are set per case and reset
in `addTearDown`.
<!-- IF:mobile.tablet -->
Tablet builds add 1280×800 landscape and 841×701 (unfolded foldable) to the same matrix.
<!-- /IF -->

## Anti-patterns

- `Platform.isIOS ? … : …` or `Orientation.portrait` deciding layout; `shortestSide >= 600` as "is tablet".
- `SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp])` in `main.dart` / `bootstrap.dart`.
- `if (width < 700)` — a threshold outside `window_class.dart`.
- `MediaQuery.of(context).size` in `build`; `MediaQuery.of(context).padding.bottom` hard-coded as `34`.
- `android:windowOptOutEdgeToEdgeEnforcement`; `SafeArea` missing on a custom bottom bar.
- `textScaleFactor:`; `MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3)`; `FittedBox` shrinking body text.
- `SizedBox(height: 48, child: Text(...))`; `AutoSizeText(minFontSize: 10.5, stepGranularity: 1)`.
- `ScreenUtil`, `.w`, `.sp`, `width / 390` multipliers.
- Full-width `ListView` of cards on a tablet; a dialog wider than 560 dp.
- `CupertinoSwitch` / `CupertinoAlertDialog` imported in `lib/features/`.

See also: [standards/accessibility.md](standards/accessibility.md) · [standards/design-tokens.md](standards/design-tokens.md) · [standards/component-system.md](standards/component-system.md) · [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) · [standards/forms-and-validation.md](standards/forms-and-validation.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [operations/platform-config.md](operations/platform-config.md) · [development/testing.md](development/testing.md)
