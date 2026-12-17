# Component System

Every reusable UI role in the app has exactly one project-owned widget in `lib/core/widgets/`, the `App*`
catalog. Each catalog widget wraps one `material_ui` widget, reads every visual value from `ThemeData`
(component themes, `AppTokens`, `AppStyle`), and is the only entry point features use for that role. The
catalog is why a design-style swap is a token diff with zero widget changes
([../examples/style-pack-swap.md](../examples/style-pack-swap.md)).

## Catalog

| Role | Widget (file) | Wraps | Variants / API | A11y note |
|---|---|---|---|---|
| Screen frame | `AppScaffold` (`app_scaffold.dart`) | `Scaffold` + `SafeArea` | slots `appBar`, `body`, `bottomBar`, `fab`, `banner`, `detail` (second pane ≥ 840 dp), `safeTop`, `resizeForKeyboard` ([screen-anatomy-and-patterns.md](screen-anatomy-and-patterns.md)); `quiet: true` installs the pack's `quietStylePack` for the subtree — mandatory on forms ≥ 6 fields, data lists / tables, settings and bulk-action screens (what quiet means per slot: [design-language.md](design-language.md)); picks `NavigationBar` / `NavigationRail` / `NavigationDrawer` from `context.windowClass` ([responsive-and-adaptive.md](responsive-and-adaptive.md)) | adds `MediaQuery.paddingOf(context).bottom` under `bottomBar` |
| Action | `AppButton` (`app_button.dart`) | `FilledButton`, `FilledButton.tonal`, `OutlinedButton`, `TextButton`, `IconButton` | `variant: filled \| tonal \| outlined \| text`, `AppButton.icon`, `size: md 40 \| lg 48`, `loading`, `expand`, `analyticsId` (breadcrumb key only, never a label) | min 48×48 dp hit area; `AppButton.icon` requires `semanticLabel` (also rendered as its `tooltip`) |
| Text input | `AppTextField` (`app_text_field.dart`) | `TextField` + `InputDecoration` (never `TextFormField`) | `controller`, `focusNode`, `label`, `hint`, `helper`, `errorText`, `prefix`, `suffix`, `obscure`, `keyboardType`, `textInputAction`, `autofillHints`, `inputFormatters`, `textCapitalization`, `autocorrect`, `onChanged`, `onSubmitted` ([forms-and-validation.md](forms-and-validation.md)) | error announced via `errorText` semantics; label never a placeholder |
| Surface | `AppCard` (`app_card.dart`) | `Card` | `title`, `subtitle`, `child`, `tone: base \| raised \| top` → `style.surface1..3`, `onTap`, `padding: none \| md`; always opaque | tappable card = one `Semantics(button: true)` with a label |
| Row | `AppListTile` (`app_list_tile.dart`) | `ListTile` | `leading`, `title`, `subtitle` (≤ 2 lines), `trailing`, `onTap`, `destructive` | `MergeSemantics` around leading + title + trailing |
| Bottom sheet | `AppSheet` / `showAppSheet<T>()` (`app_sheet.dart`) | `showModalBottomSheet(useRootNavigator: true)` — over the tab shell ([screen-anatomy-and-patterns.md](screen-anatomy-and-patterns.md) §Sheet vs dialog vs full-screen) | `title`, `child` / `builder` (pops with its own context), `scrollable`, `snap` (0.5 · 0.9), `isDismissible` | drag handle 32×4 dp; focus moves to title on open |
| Dialog | `AppDialog` / `showAppDialog<T>()` (`app_dialog.dart`) | `AlertDialog.adaptive` | `confirmAppDialog(context, title:, message:, confirmLabel:, destructive:)` → `Future<bool>`, ≤ 2 actions ([notification-and-feedback.md](notification-and-feedback.md)) | max width `tokens.dialogMaxWidth` 560; title is a heading |
| Transient message | `showAppSnackBar(context?, message, variant:, action:, duration:)` (`app_snack_bar.dart`) | `SnackBar` via one `ScaffoldMessenger` | `variant: neutral \| success \| error \| info`, `action`, `duration`; `showUndoSnackBar()` | live-region text; action ≥ 48 dp |
| Empty | `AppEmptyState` (`app_empty_state.dart`) | `Column` + `Icon` + `Text` + `AppButton` | `variant: noData \| noResults \| offline \| noPermission`, `title`, `message`, `action: AppEmptyAction(label:, onPressed:)`, `dense` ([loading-empty-error-states.md](loading-empty-error-states.md)) | illustration is `ExcludeSemantics` |
| Error | `AppErrorView` (`app_error_view.dart`) | `Column` + `AppButton` | `failure`, `onRetry`, `AppErrorView.compact(failure:, onRetry:)`, auto-retry on reconnect | retry button labelled with the verb, not "OK" |
| Loading | `AppSkeleton` (`app_skeleton.dart`) | `Skeletonizer` (skeletonizer 3.0.0, 2026-09) | `enabled`, `child` = the REAL layout, `delay` (200 ms guard); `AppSkeleton.box(width:, height:)` = one standalone bone (image slots) | shimmer off when `MediaQuery.disableAnimationsOf` |
| Pull to refresh | `AppRefresh` (`app_refresh.dart`) | `RefreshIndicator.adaptive` | `onRefresh`, `notificationPredicate`, `edgeOffset` | announces "Refreshing" via `Semantics(liveRegion: true)` |
| Image | `AppImage` (`app_image.dart`) | `CachedNetworkImage` (cached_network_image 4.0, 2026) | `url`, `width`/`height`, `fit`, `radius`, `heroTag`, `fallback` ([images-and-assets.md](images-and-assets.md)) | `semanticLabel` required or `excludeFromSemantics: true` |
| Status | `AppBadge` (`app_badge.dart`) | `Badge` | `tone: neutral \| success \| warning \| danger \| info`, `label`, `count` | count > 99 renders "99+"; tone never the only signal |
| Filter / tag | `AppChip` (`app_chip.dart`) | `FilterChip`, `InputChip` | `selected`, `onSelected`, `onDeleted`, `avatar` | 48 dp min height via `MaterialTapTargetSize.padded` |
| Mode switch | `AppSegmentedControl<T>` (`app_segmented_control.dart`) | `SegmentedButton<T>` | `segments: Map<T, String>` (2–4), `selected`, `onChanged` | `selectionClick` haptic through `AppHaptics` only |
| Progress | `AppProgress` (`app_progress.dart`) | `CircularProgressIndicator.adaptive`, `LinearProgressIndicator` | `AppProgress.circular(size: 16 \| 24)`, `AppProgress.linear(value)` | determinate variants expose `value` semantics |

As built (2026-12-17, Pastel pack): `app_card.dart` holds `AppBackdrop` (painted ground + blobs; every
`AppScaffold` wraps in it), `AppCard` (glass surface: `child`, `onTap`), `AppAreaIcon(area:)` (soft pastel
circle), `AppProgressBar(value:, area:)` and `AppCircleButton(icon:, label:, onPressed:)` (44 pt glass button;
`AppCircleButton.styleOf` also styles app bar buttons). `AppCheckCircle(value:, area:, semanticLabel:, onTap:)`
(`app_check_circle.dart`) is the round completion toggle. `AppGlyphIcon(glyph, duotone:)` (`app_glyph.dart`) paints the app's own glyphs in the ambient `IconTheme`; product icons are these code-drawn glyphs, not SVG assets. Catalog widgets take a `LifeArea`, never a `Color`.
Goal charts (`app_charts.dart`, 2026-12-17): `AppGauge(segments:, total:, child:)`, `AppSegmentRing(area:, done:, target:, child:)`,
`AppRings(area:, values:, child:)` (+ `AppRings.colorOf` for key dots), `AppColumnChart(columns: [AppColumn(label:, value:, capacity:, emphasized:)], area:)`
and `AppLineChart(values:, at:, area:)`; one number prompt `showAppNumberPrompt` (`app_dialog.dart`).

HARD RULE: feature code (`lib/features/**`) never instantiates a raw widget for a catalog role. Greppable
list: `Scaffold(`, `FilledButton`, `ElevatedButton`, `OutlinedButton(`, `TextButton(`, `IconButton(`,
`TextField(`, `TextFormField(`, `Card(`, `ListTile(`, `showModalBottomSheet(`, `showDialog(`,
`showAdaptiveDialog(`, `SnackBar(`, `ScaffoldMessenger.of`, `RefreshIndicator`, `Skeletonizer(`,
`CachedNetworkImage(`, `Image.network(`, `Badge(`, `FilterChip(`, `InputChip(`, `SegmentedButton(`,
`CircularProgressIndicator(`, `LinearProgressIndicator(` — zero matches under `lib/features/`.

## Contract shape

```dart
// lib/core/widgets/app_button.dart — contract; full implementation in examples/theme-and-tokens.md
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/widgets/app_progress.dart';

enum AppButtonVariant { filled, tonal, outlined, text }
enum AppButtonSize { md, lg } // 40 · 48 dp

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed, // null = disabled (and announced as such)
    this.variant = .filled,
    this.size = .md,
    this.icon,
    this.loading = false, // label stays; 16 dp AppProgress replaces icon; taps ignored
    this.expand = false,
  });
  final String label; final VoidCallback? onPressed; final AppButtonVariant variant;
  final AppButtonSize size; final IconData? icon; final bool loading; final bool expand;

  @override
  Widget build(BuildContext context) => switch (variant) {
        .filled => FilledButton.icon(onPressed: loading ? null : onPressed, icon: _leading, label: Text(label)),
        .tonal => FilledButton.tonalIcon(onPressed: loading ? null : onPressed, icon: _leading, label: Text(label)),
        .outlined => OutlinedButton.icon(onPressed: loading ? null : onPressed, icon: _leading, label: Text(label)),
        .text => TextButton.icon(onPressed: loading ? null : onPressed, icon: _leading, label: Text(label)),
      };
  Widget? get _leading => loading ? const AppProgress.circular(size: 16) : (icon == null ? null : Icon(icon));
}
```

- Sizes, colors, shapes and padding come from `FilledButtonThemeData` etc. — the widget passes no `style:`
  of its own except the `size` height from `tokens`. The label never flips to "Loading…".
- Every public parameter is documented with `///`; the widget has one `const` constructor per named role
  (`AppButton.icon`), never a `type` string.

## Composition rules

- Slots over flags: a widget exposes at most 2 `bool` parameters; the third becomes an `enum` variant or a
  `Widget?` slot (`trailing`, `footer`). `showHeader`/`hasFooter` pairs are rejected in review.
- Values: colors via `context.colors` (M3 roles) and `context.tokens` (status colors); spacing via
  `context.tokens.space`; radius/shadow/border/blur via `context.style`; durations via `AppMotion`. A
  catalog widget never branches on the design-style name ([design-tokens.md](design-tokens.md)).
- Reusable UI is a `StatelessWidget` class with a `const` constructor, never a `Widget _buildX()` helper
  method; `MediaQuery.of(context)` is replaced by `sizeOf`/`paddingOf`/`textScalerOf`
  ([performance-budgets.md](performance-budgets.md)).
- Text inside a catalog widget uses `context.text.<role>` only; no `fontSize:`; fixed-height slots use
  `AutoSizeText` ([responsive-and-adaptive.md](responsive-and-adaptive.md)).
- Tap targets ≥ 48×48 dp (44 pt iOS); icon-only controls carry `tooltip` or `Semantics(label:)`
  ([accessibility.md](accessibility.md)); haptics only through `AppHaptics`
  ([motion-and-haptics.md](motion-and-haptics.md)).
- One public class per file; `lib/core/widgets/widgets.dart` is the only barrel; features import
  `package:planlayici/core/widgets/widgets.dart`.
- Glass is a slot VALUE, not a pack name: when `style.blurSigma > 0`, `AppSheet`, `AppDialog` and the navigation
  shell wrap themselves in `ClipRRect` → `BackdropFilter.grouped` over `style.surfaceOverlay`; `AppCard`, inputs and
  buttons stay opaque. `AppScaffold` paints `extras['sp.backdropAsset']` / `extras['sp.auroraAsset']` (read with a
  `null` default) under the shell inside one `RepaintBoundary` + `ExcludeSemantics`. Per-screen blur caps and the
  high-contrast / reduced-motion / `DeviceClass.low` fallback are the pack's rules ([design-language.md](design-language.md)).

HARD RULE: a catalog widget accepts no `Color`, `BorderRadius`, `BoxShadow`, `TextStyle` or `Duration`
parameter. Visual values are read from `ThemeData` inside the widget; a caller that needs a different look
adds a variant, never a parameter.

HARD RULE: a catalog widget has at most 2 `bool` parameters.

## Theming: component themes first

| Need | First choice (in `AppTheme.build()`) | Only if the theme cannot express it |
|---|---|---|
| Button shape, padding, colors | `FilledButtonThemeData`, `OutlinedButtonThemeData`, `TextButtonThemeData`, `IconButtonThemeData` | `AppButton` variant |
| Input look | `InputDecorationTheme` (filled, `style.radiusSm`, `style.borderWidth`) | `AppTextField` variant |
| Card / sheet / dialog surfaces | `CardThemeData`, `BottomSheetThemeData`, `DialogThemeData` (`style.surface*`, `style.radiusLg/Xl`) | `AppCard.tone` |
| Rows, chips, badges, progress, snack bars | `ListTileThemeData`, `ChipThemeData`, `BadgeThemeData`, `ProgressIndicatorThemeData`, `SnackBarThemeData` | catalog variant |
| Navigation chrome | `NavigationBarThemeData`, `NavigationRailThemeData`, `AppBarTheme` | — |

A visual change that touches ≥ 2 screens is a component-theme or token change in `lib/core/theme/`, never
an edit in a feature ([../examples/theme-and-tokens.md](../examples/theme-and-tokens.md)).

## Adding a widget (run in order, stop at the first hit)

1. Catalog has the role → use it; do not write a new widget.
2. A variant covers it → add an `enum` value to the catalog widget, update its goldens.
3. Used by one feature → `features/<feature>/presentation/widgets/<name>.dart`, named after the domain
   (`OrderStatusRow`), composed from catalog widgets.
4. Used by ≥ 2 features or it is a new generic role → promote to `lib/core/widgets/`, add a catalog row
   here and a `PROJECT_MAP.md` entry in the same PR; features never import another feature's widget
   ([../architecture/project-structure.md](../architecture/project-structure.md)).

HARD RULE: every catalog widget ships, in the same PR, a widget test, goldens in light + dark at text scale
1.0 and 2.0 (alchemist 0.14.0, 2026-04) and a `meetsGuideline` pass for the four a11y guidelines
([../development/testing.md](../development/testing.md)). A widget without a catalog row does not exist.

## Anti-patterns

| Violation | Greppable signal |
|---|---|
| Raw Material widget for a catalog role in a feature | any term of the HARD RULE list under `lib/features/` |
| Styling leaked into call sites | `style: ButtonStyle(`, `decoration: InputDecoration(`, `Color(0x`, `BorderRadius.circular(1` in `lib/features/` |
| Flag explosion | ≥ 3 `bool` fields on one widget class |
| Helper-method widgets | `Widget _build` in `lib/core/widgets/` |
| Style-pack branching | `style.name ==`, `DesignStyle.` in a widget |
| Second icon source or loose sizes | `Icons.` beside `Symbols.`; `size: 20` on an `Icon` |
| Legacy import | `package:flutter/material.dart` in new files |
| Cross-feature widget import | `package:planlayici/features/<other>/presentation/widgets/` |

See also: [design-tokens.md](design-tokens.md) ·
[screen-anatomy-and-patterns.md](screen-anatomy-and-patterns.md) ·
[loading-empty-error-states.md](loading-empty-error-states.md) ·
[notification-and-feedback.md](notification-and-feedback.md) ·
[accessibility.md](accessibility.md) · [design-craft.md](design-craft.md)
