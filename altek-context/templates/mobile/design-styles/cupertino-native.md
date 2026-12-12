# Style Pack: Cupertino Native

Instantiated as `standards/design-language.md`. Fills the `AppStyle` slot set owned by
[standards/design-tokens.md](standards/design-tokens.md) through `lib/core/theme/style_pack.dart`; widgets never branch on it.

## Identity

- Era: iOS 15–18 Human Interface Guidelines — grouped lists, one system tint, hairline separators, system fonts.
- Feel: quiet, familiar, "already installed" — the app disappears behind the platform.
- Communicates: respect for iOS conventions; trust through sameness, not through a visual brand.

Availability (2026-10): iOS 26 Liquid Glass is NOT supported by cupertino_ui 1.1.1 (2026-09) nor by the SDK Cupertino library — the Flutter
team paused Apple '26 work on 2025-06-10 and will do it in `cupertino_ui`. This pack therefore emulates PRE-26 iOS chrome via tokens and M3
`.adaptive` constructors, not a second Cupertino widget tree. Translucent glass is the `liquid-glass` pack (High risk). Community platform-view
glass packages are (unverified) and not adopted; `flutter_platform_widgets` is discontinued at 10.0.1 (2026-02) — never adopt.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| iOS-first consumer apps or iOS-only enterprise fleets | Android-first or equal platform weight (use `material-you`) |
| Brand adjective "native"; product sits beside Settings, Mail, Notes | Brand needs a strong visual identity of its own |
| Settings-rich utilities, grouped forms, long lists | Media/hero-driven products wanting glass (use `liquid-glass`) |

## Palette strategy

Seed `{{BRAND_COLOR}}`, `DynamicSchemeVariant.fidelity` so the tint stays hue-exact (iOS uses ONE tint on near-neutral grays). Dynamic color IGNORED (`dynamicScheme: null`). Neutral surfaces: light = system grouped background (`surfaceContainerLow`) with white cells (`surfaceContainerLowest`);
dark = pure black background (OLED by design — the documented exception) with `surfaceContainerLow` cells. `scheme.copyWith` is NOT used; the black lives in `surface1` only.

HARD RULE: `primary` is the single tint — it appears on text buttons, links, switches, the active tab and selection; filled buttons are the only `primary` surfaces, ≤ 1 per screen.
HARD RULE: separators are `borderWidth 0.5` in `borderColor` (`outlineVariant` at 0.6) — no card shadows in lists, no 1 dp dividers.

## Token recipe

```dart
// lib/core/theme/style_pack.dart — Cupertino Native (emulated iOS 15–18 chrome; seed {{BRAND_COLOR}}, mode {{THEME_MODE}})
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

List<BoxShadow> _sh(Color c, double blur, double y) => [BoxShadow(color: c, blurRadius: blur, offset: Offset(0, y))];
// SF Pro cannot be bundled (Apple license): AppTypography leaves fontFamily null on iOS → San Francisco; Android gets the bundled face.
const _extras = {'sp.systemFontOnIOS': true, 'sp.insetGrouped': true};

AppStyle stylePack(ColorScheme s) => switch (s.brightness) {
<!-- IF:theme.dark -->
      .dark => _dark(s),
<!-- /IF -->
      _ => _light(s) }; // light — and the only arm when the dark recipe is not generated

AppStyle _light(ColorScheme s) {
  final ink = s.shadow.withValues(alpha: 0.10);
  return AppStyle(
    surface1: s.surfaceContainerLow, surface2: s.surfaceContainerLowest, surface3: s.surfaceContainerLowest,
    surfaceOverlay: s.surfaceContainerLowest, // sheets and alerts are opaque in this pack
    blurSigma: 0, borderWidth: 0.5, borderColor: s.outlineVariant.withValues(alpha: 0.6),
    radiusSm: 10, radiusMd: 12, radiusLg: 10, radiusXl: 10, // inset-grouped cells 10 · buttons 12 · sheet top corners 10
    shadow1: const [], shadow2: const [], shadow3: _sh(ink, 20, 8), // only action sheets / popovers float
    displayFont: 'Inter', bodyFont: 'Inter', monoFont: 'JetBrainsMono',
    motionMultiplier: 1.0, extras: _extras,
  );
}
<!-- IF:theme.dark -->
AppStyle _dark(ColorScheme s) {
  final ink = s.shadow.withValues(alpha: 0.6);
  return AppStyle(
    surface1: Colors.black, surface2: s.surfaceContainerLow, surface3: s.surfaceContainer, // OLED black by design
    surfaceOverlay: s.surfaceContainer,
    blurSigma: 0, borderWidth: 0.5, borderColor: s.outlineVariant.withValues(alpha: 0.6),
    radiusSm: 10, radiusMd: 12, radiusLg: 10, radiusXl: 10,
    shadow1: const [], shadow2: const [], shadow3: _sh(ink, 20, 8),
    displayFont: 'Inter', bodyFont: 'Inter', monoFont: 'JetBrainsMono',
    motionMultiplier: 1.0, extras: _extras,
  );
}
<!-- /IF -->

AppStyle quietStylePack(ColorScheme s) => stylePack(s); // inset-grouped lists ARE the quiet variant
```

## Typography direction (pick ONE at instantiation)

| Pairing | Display (Android) | Body (Android) | Mono | Notes |
|---|---|---|---|---|
| A (default) | Inter | Inter | JetBrainsMono | closest open metrics to SF Pro; iOS uses San Francisco via `sp.systemFontOnIOS` |
| B | PublicSans | PublicSans | IBMPlexMono | slightly narrower, gov/health tone |
| C | Lora | Inter | JetBrainsMono | serif display echoing New York for reading apps |

iOS large titles map to `headlineMedium` (bold), grouped-section headers to `labelLarge` uppercase, cells to `bodyLarge` ([standards/design-craft.md](standards/design-craft.md)). Faces bundled under `assets/fonts/` for Android.

## Motion character

`motionMultiplier: 1.0` through `AppMotion` ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)). iOS keeps the Cupertino parallax
push and edge-swipe back from the platform defaults; Android keeps FadeThrough. No custom page transitions in the pack. Pickers already tick on iOS — `AppHaptics.select()` is NOT called from picker scrolls.

## Component treatments

| Component | Treatment |
|---|---|
| Button | text button in `primary` as the default action style; one `FilledButton` (`radiusMd` 12, height 50 dp) per screen; destructive = `error` text, confirmed in an adaptive action sheet |
| Card | inset-grouped section: `surface2` cell block on `surface1`, `radiusLg` 10, 16 dp side insets, 0.5 dp separators between rows, no shadow |
| Input | grouped cell row: label left, value right-aligned in `onSurfaceVariant`, no outline, 0.5 dp separator; focus = caret only; `Switch.adaptive`, `Checkbox.adaptive` |
| Sheet | `showAdaptiveDialog` / `AlertDialog.adaptive` for alerts; bottom sheets opaque `surfaceOverlay`, `radiusXl` 10 top corners, 36×5 dp grabber, `shadow3`; scrim 0.4 |
| Nav | bottom tab bar on `surface2`, hairline top border, active = `primary` icon + label, inactive `onSurfaceVariant`; ≤ 5 tabs, labels always; `NavigationRail` ≥ 600 dp |

## Quiet variant

`quietStylePack(s) == stylePack(s)`: inset-grouped lists and cell-row forms are iOS's own data-dense idiom. Forms ≥ 6 fields become grouped sections of ≤ 6 rows with a `labelLarge` header each; density toggles belong to the catalog ([standards/component-system.md](standards/component-system.md)).

## A11y & performance warnings

- `primary` as text on `surfaceContainerLowest` must reach 4.5:1 — iOS system blue passes, light brand tints (yellow, mint) fail; re-run `textContrastGuideline` light + dark after choosing the seed, or switch the tint role to `onPrimaryContainer`.
- `borderWidth 0.5` renders as 1 physical px on 2×/3× screens; it is a separator, never the only affordance — rows change `surface3` fill on press.
- iOS tap targets 44 pt, Android 48 dp: cell rows are ≥ 48 dp tall so both guidelines pass in one layout.
- Pure black `surface1` in dark: avoid long `bodyLarge` paragraphs in `onSurface` at full white — use `onSurfaceVariant` for secondary text to limit halation.
- Zero blur, zero shadows in lists — cheapest pack with `enterprise-clean`; no high-contrast fallback branch needed.

## Anti-patterns

- A parallel `CupertinoApp` / `CupertinoPageScaffold` tree beside `MaterialApp.router`; `Platform.isIOS` layout branches.
- `flutter_platform_widgets`, community Liquid Glass platform-view packages, `BackdropFilter` anywhere in this pack.
- Bundling SF Pro `.otf` files, or `fontFamily: '.SF Pro Text'` strings in widget code.
- Shadows on inset-grouped cells; 1 dp dividers; `Divider(thickness: 1)`.
- More than one `FilledButton` per screen; brand color on surfaces or headers.

## Suitability

Consumer: **good** for iOS-first utilities and settings-heavy apps. Enterprise: good for iOS-only fleets (ABM Custom Apps), poor for mixed fleets.
Pairs-with: `minimalism` (content zones), `liquid-glass` (ONE hero/shell zone, High risk stated). Never-mix: `material-you`, `material-expressive`, `neubrutalism`, `claymorphism`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)
