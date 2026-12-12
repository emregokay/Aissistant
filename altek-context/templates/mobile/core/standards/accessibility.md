# Accessibility

Target: WCAG 2.2 AA plus the Flutter accessibility release checklist (TalkBack + VoiceOver pass, contrast,
tap targets, large text, no no-op controls). Accessibility wins over aesthetics, motion and density: a style-pack
treatment that fails a gate below loses. Every gate here is a test, not a review note.

## Semantics

Flutter builds the semantics tree from widgets; Material widgets (`FilledButton`, `Switch`, `ListTile`, `TextField`)
label themselves. Project rules cover what the framework cannot infer.

| Situation | Rule | Widget |
|---|---|---|
| Icon-only button | `AppButton.icon(semanticLabel:)` (also rendered as the tooltip) or `Semantics(label:)`; the label names the action ("Delete order"), not the glyph ("trash") | `AppButton.icon`, `IconButton` |
| Image carrying meaning | `semanticLabel:` on `Image` / `AppImage`; decorative images set `excludeFromSemantics: true` | `AppImage` |
| Composite tile (avatar + title + subtitle + trailing) read as one item | `MergeSemantics` around the tile; the trailing action stays a separate node | `AppListTile` |
| Decorative layers (gradients, textures, dividers) | `ExcludeSemantics` | `AppScaffold` background |
| Screen title | `Semantics(header: true, headingLevel: 1)` on the `AppBar` title (iOS header trait from heading level, Flutter 3.47, 2026-08) | `AppScaffold` |
| Custom tappable (`GestureDetector` / `InkWell` on a container) | `Semantics(button: true, label:, onTap:)` or use `AppButton` | features |
| Toggle / selection state | `Semantics(toggled:)`, `selected:`, `checked:` mirrors the visual state; colour alone never conveys state | `AppChip`, `AppSegmentedControl` |
| Live status (count updated, upload progress, "3 selected") | `Semantics(liveRegion: true)` on the one status text; snack bars announce via `SemanticsService.announce` inside `showAppSnackBar` ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)) | `AppSnackBar`, bulk bars |
| Dialog / sheet | `Semantics(role: SemanticsRole.alertDialog / .dialog)` set by `showAppDialog` / `showAppSheet`; focus moves into the surface and returns to the trigger on close (route semantics) | `AppDialog`, `AppSheet` |
| Custom gesture (swipe-to-delete, long-press menu, drag reorder) | a visible or semantic alternative: `Dismissible` + trailing action, `Semantics(customSemanticsActions:)`, `ReorderableListView` (built-in actions) | features |
| An action drawn twice across a scroll-driven transition (a collapsing header's expanded and pinned rows) | the copy below 50 % of its fade or scale sits in `IgnorePointer` + `ExcludeFocus` + `ExcludeSemantics` (an `Opacity` above 0 is still tapped, focused and read); a widget test at 25 %, 50 % and 75 % of the collapse finds each action exactly once by semantics label | collapsing headers |

```dart
// Icon action with a real label; the hint says what happens, the label says what it is.
Semantics(
  button: true,
  label: l10n.orderDeleteLabel,          // "Delete order"
  hint: l10n.orderDeleteHint,            // "Removes the order after confirmation"
  child: AppButton.icon(icon: Symbols.delete, onPressed: onDelete, semanticLabel: l10n.orderDeleteLabel),
)
```

Labels and hints are localized strings ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)); a
`Semantics(label: 'Delete')` literal fails the no-raw-strings gate.

HARD RULE: every tappable node has a non-empty semantic label and `meetsGuideline(labeledTapTargetGuideline)` passes for every screen; an `IconButton` without `tooltip` or an `AppButton.icon` without `semanticLabel` fails review.
HARD RULE: no interactive control with a no-op callback (`onPressed: () {}`) and no disabled-looking control that is enabled; unavailable actions are `onPressed: null` (disabled) or hidden ([standards/forms-and-validation.md](standards/forms-and-validation.md)).

## Tap targets

- Minimum 48×48 dp on Android, 44×44 pt on iOS, encoded as `tokens.minTapTarget` (48) and used by every
  catalog widget ([standards/component-system.md](standards/component-system.md)); the visual glyph may be smaller,
  the hit area is not.
- `MaterialTapTargetSize.shrinkWrap` and `VisualDensity.compact` never apply to a tappable catalog widget; dense
  enterprise lists reduce row padding, not the hit area.
- Adjacent destructive and primary actions keep ≥ 8 dp (`tokens.space.sm`) between hit areas.
- Custom hit areas: `ConstrainedBox(constraints: BoxConstraints(minWidth: tokens.minTapTarget, minHeight: tokens.minTapTarget))`
  around the `InkWell`, never a `Padding` the ink does not cover.

## Contrast

- Text and essential icons ≥ 4.5:1 against their surface; large text (≥ 18 dp, or ≥ 14 dp bold) and UI boundaries
  ≥ 3:1; disabled controls are exempt. `textContrastGuideline` runs in light AND dark.
- Colour pairs come from the generated `on*` roles and `AppTokens` semantic pairs; mixed pairs and
  `scheme.copyWith` overrides re-run the gate ([standards/design-tokens.md](standards/design-tokens.md)).
- `MediaQuery.highContrastOf(context)` → `contrastLevel: 0.5` in `AppTheme.build` (owner: design-tokens) and
  `style.blurSigma` treated as 0 (glass packs fall back to solid `surface*`).
- Text over images or gradients sits on a scrim ≥ 40 % `onSurface`-contrasting fill; no body text on a blur.
- State is never colour-only: error adds an icon + text, selection adds a check or weight change, status adds a label.

## Focus and reading order

| Rule | Artifact |
|---|---|
| Reading order equals visual order top-to-bottom, start-to-end; a `Stack` whose visual order differs declares `Semantics(sortKey: OrdinalSortKey(n))` | overlay-heavy screens |
| Keyboard traversal (tablets, external keyboards, switch access): `FocusTraversalGroup(policy: OrderedTraversalPolicy())` with `FocusTraversalOrder` only where reading order is wrong; `Tab` reaches every control, `Enter` activates / submits, `Esc` closes sheets and dialogs | `AppScaffold`, forms |
| Focus is visible: the M3 focus indicator stays on; `focusColor: Colors.transparent` and `overlayColor` removing the focus state are forbidden | component themes |
| On route change, the screen header is read first (`header: true`); on sheet open, focus enters the sheet; on close, it returns to the trigger (framework route scoping, never manual `requestFocus` to the body) | `showAppSheet` / `showAppDialog` |
| Form submit failure focuses the first invalid field ([standards/forms-and-validation.md](standards/forms-and-validation.md)) | `AppTextField` |
| No automatic context switch while typing: no navigation, no sheet, no focus jump triggered by a text change (search results update in place) | search / filter screens |

## Screen-reader test matrix

Run per release on the top 5 primary flows (sign-in, main list → detail, the key mutation, settings, error / offline).

| Device | OS | Reader | Checks |
|---|---|---|---|
| Low-end Android | API {{MIN_ANDROID_SDK}} | TalkBack | labels, reading order, 48 dp targets, 2.0× text, offline banner announced |
| Current Android | API 36 | TalkBack | predictive back + edge-to-edge insets, high-contrast + colour inversion detected (Flutter 3.47, 2026-08) |
| iPhone | iOS {{MIN_IOS}} | VoiceOver | header traits, rotor navigation by headings, custom actions |
| Current iPhone | iOS 26 | VoiceOver | Dynamic Type at AX5, Reduce Motion, Increase Contrast, Bold Text |

Per flow: every control is announced with role + label + state · reading order matches layout · modals trap and
return focus · custom gestures have an alternative · async results are announced (snack bar or live region) ·
auto-dismissing surfaces stay while `MediaQuery.accessibleNavigationOf(context)` is true · nothing is read twice.

## Dynamic type, motion and other system preferences

| Signal (`MediaQuery.*Of`) | Honoured by | Rule |
|---|---|---|
| `textScalerOf` | all text | usable at 2.0×; policy, `AutoSizeText` slots and clamp rules: [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) |
| `boldTextOf` | `Text` (automatic); custom `RichText` / `TextPainter` / `CustomPaint` text | read the flag and apply `FontWeight.bold` |
| `disableAnimationsOf` | `AppMotion` → `Duration.zero`, shimmer / parallax / carousel off, 100 ms route crossfade | owner: [standards/motion-and-haptics.md](standards/motion-and-haptics.md) |
| `highContrastOf` | `contrastLevel: 0.5`, blur off, borders from `style.borderColor` at full alpha | owners: [standards/design-tokens.md](standards/design-tokens.md), [standards/design-language.md](standards/design-language.md) |
| `invertColorsOf` | `AppImage` wraps photos in `ExcludeSemantics` + leaves them uninverted only when the platform supports it; otherwise no action | `AppImage` |
| `accessibleNavigationOf` | snack bars, toasts, carousels, countdowns | no auto-dismiss; `SnackBar` duration ≥ 10 s or persistent with action |
| `onOffSwitchLabelsOf` (iOS) | `Switch.adaptive` | automatic; custom toggles show I/O labels |
| Haptics | `AppHaptics` | never the only feedback (owner: motion-and-haptics) |

## CI gates

```dart
// test/helpers/a11y.dart — called by EVERY screen and catalog widget test
import 'package:flutter_test/flutter_test.dart';

Future<void> expectMeetsA11y(WidgetTester tester) async {
  final handle = tester.ensureSemantics();       // without this the matchers are vacuous
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  handle.dispose();
}
// testWidgets('order list', (tester) async { await pumpScreen(tester, ...); await expectMeetsA11y(tester); });
```

- `pumpScreen` ([development/testing.md](development/testing.md)) runs each screen test twice: light / dark; the
  contrast gate therefore covers both schemes.
- Goldens (alchemist 0.14.0, 2026-04) render every catalog widget and key screen at text scale 1.0 and 2.0, light
  and dark; an overflow at 2.0× is a failing golden, not a warning.
- Each new string in `Semantics(label:)` / `tooltip:` is an ARB key; the untranslated-messages gate catches misses.

HARD RULE: every `*_screen_test.dart` and every `lib/core/widgets/` test calls `expectMeetsA11y(tester)`; a screen or catalog widget without it fails CI. `tester.ensureSemantics()` is called before the first `meetsGuideline` and its handle is disposed.
HARD RULE: no `// ignore` or `skip:` on an a11y gate and no catalog-level `excludeFromSemantics: true` on an interactive widget; a gate that fails is fixed in the widget, never muted.

## Checklist (every screen)

- [ ] Every icon-only control has a localized `tooltip` / label; images carry `semanticLabel` or are excluded.
- [ ] `expectMeetsA11y` passes light + dark; goldens pass at 1.0× and 2.0×.
- [ ] Hit areas ≥ 48 dp; destructive and primary actions ≥ 8 dp apart.
- [ ] State not colour-only; text on media has a scrim; `on*` pairs used.
- [ ] Reading order verified with TalkBack / VoiceOver; keyboard `Tab` / `Enter` / `Esc` work on ≥ 600 dp.
- [ ] Async result announced; auto-dismiss suspended under `accessibleNavigation`.
- [ ] Reduced motion → nothing moves; high contrast → no blur, strong borders.
- [ ] Custom gestures have a visible or semantic alternative; no no-op controls.

## Anti-patterns

- `IconButton(icon: Icon(Symbols.close), onPressed: …)` with no `tooltip`; `Semantics(label: 'Close')` literal.
- `GestureDetector(onTap:)` on a `Container` with no `Semantics(button: true)`.
- `MaterialTapTargetSize.shrinkWrap`, `VisualDensity.compact` on a tappable; `SizedBox(width: 32, height: 32)` hit area.
- `Text(style: TextStyle(color: scheme.primary))` on `primaryContainer`; grey-on-grey captions below 4.5:1.
- `focusColor: Colors.transparent`; `FocusScope` manually re-focusing the body after a sheet closes.
- Navigation triggered from `onChanged` of a text field; a carousel auto-advancing under a screen reader.
- `meetsGuideline` without `tester.ensureSemantics()`; `skip: true` on an a11y test; `excludeFromSemantics: true` on a button.
- `Semantics(label:)` on a parent AND on the child (double announcement) without `excludeSemantics: true`.
- Reduced-motion or contrast logic re-implemented in a feature instead of consuming `AppMotion` / `AppTheme`.

See also: [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/design-tokens.md](standards/design-tokens.md) · [standards/component-system.md](standards/component-system.md) · [standards/forms-and-validation.md](standards/forms-and-validation.md) · [standards/notification-and-feedback.md](standards/notification-and-feedback.md) · [standards/i18n-and-formatting.md](standards/i18n-and-formatting.md) · [development/testing.md](development/testing.md)
