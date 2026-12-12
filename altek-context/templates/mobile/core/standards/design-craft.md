# Design Craft — the Human-Designed Bar for Mobile

Every generated screen must read as if a designer made deliberate choices about hierarchy, rhythm, reach and
words. The style pack ([standards/design-language.md](standards/design-language.md)) supplies the materials;
this doc defines the composition rules and the checklist that proves they were applied.

## 1. AI-tell blocklist

HARD RULE: none of the following ships. Each is the statistically-default output that instantly reads as generated.

| Forbidden tell | Why it reads generated | Do instead |
|---|---|---|
| Default Roboto / San Francisco in every role, no face declared | no typeface decision was made | fill `displayFont / bodyFont / monoFont` from the pack's pairings (§2) |
| Purple-to-blue gradient behind a header or button | the default "modern app" wash | brand discipline ([standards/design-tokens.md](standards/design-tokens.md)); gradients are a pack slot |
| Every row a stock `ListTile`, every card `elevation: 1`, same radius everywhere | flat visual weight, no hierarchy | depth tiers (§6) + one focal element (§4) |
| `EdgeInsets.all(16)` on every container | no rhythm decision | 8-pt rhythm (§3) |
| App bar actions + FAB + bottom bar + inline buttons all primary | competing focal points | ONE filled `AppButton` per screen (§4) |
| Emoji as icons, mixed `Icons.*` and `Symbols.*` | no icon system | one family (§7) |
| `textAlign: TextAlign.center` on paragraphs and lists | center is the no-decision alignment | start-aligned; center only short standalone statements (empty state, success) |
| "Welcome back!", "Oops, something went wrong", "Unlock the power of…" | filler, not domain language | copy rules (§5) |
| Spinner in the middle of a blank screen | no loading design | skeleton over the real layout ([standards/loading-empty-error-states.md](standards/loading-empty-error-states.md)) |

## 2. Typography — roles and pairing

HARD RULE: every project declares three faces — display, body, mono — in `lib/core/theme/style_pack.dart`; the active pack offers exactly 3 named pairings and one is chosen at setup.

| Archetype | Display | Body | Mono | Reads as |
|---|---|---|---|---|
| Editorial | high-contrast serif | humanist sans | geometric mono | considered, publication-grade |
| Technical | tight grotesque | same family, lighter weight | tabular mono | precise, tool-like |
| Warm | rounded display sans | neutral sans | soft mono | approachable product |

Role usage on mobile (sizes are the M3 defaults the `TextTheme` already carries; never restated as numbers):

| Surface | Role | Rule |
|---|---|---|
| Screen title (`AppBar`) | `titleLarge` | display face only on `headline*` / `display*` |
| Hero numeral (KPI, price, balance) | `displaySmall` / `headlineMedium` | `FontFeature.tabularFigures()`, mono face for columns of numbers |
| Section header | `titleMedium` | never bold body text as a header |
| Card title / list primary | `titleMedium` / `bodyLarge` | one line; `maxLines: 1`, `overflow: ellipsis` |
| Reading body | `bodyLarge` | line length 45–75 characters via `tokens.contentMaxWidth` |
| Dense list secondary | `bodyMedium` | `onSurfaceVariant` for de-emphasis |
| Buttons, tabs, chips | `labelLarge` | sentence case |
| Caption, timestamp, helper | `bodySmall` / `labelSmall` | never below `labelSmall`; never as the only carrier of an action |

The focal heading sits ≥ 2 roles above the body it introduces (`bodyLarge` → `headlineSmall`, not `titleMedium`).
Letter-spacing tightens on `headline*`/`display*` (`-0.25` to `-0.5`), set in `app_typography.dart` only.

## 3. 8-pt rhythm on the 4-dp grid

Every margin, padding and gap is a `tokens.space.*` step; craft lives in the BREAKS, not the grid:

- Inside a component: `xs` 4 – `md` 12. Between siblings in a group: `sm` 8 – `lg` 16.
- Between groups: jump two steps at once — `xl` 24 or `xxl` 32 — to create breathing zones. A screen whose
  gaps are all `lg` has no rhythm.
- Related items sit visibly closer than unrelated ones; a `Divider` added to show grouping means the spacing
  failed first. Dividers are allowed only inside dense data lists (enterprise tables, settings).

| Profile | Density | Screen gutter | Card padding | List row height | Stack gap | Section gap |
|---|---|---|---|---|---|---|
| consumer | airy | 16 (20 on ≥ 600 dp) | 16 | 72 (two-line), 56 (one-line) | 16 | 32 |
| enterprise | dense-but-calm | 16 | 12 | 56 (two-line), 48 (one-line) | 12 | 24 |

Apply the `{{MOBILE_PROFILE}}` row; the values are read as `context.tokens.space.*`, never typed.

## 4. Focal hierarchy

HARD RULE: each screen names exactly ONE primary focal element (hero numeral, headline, or the primary action) in a `// FOCAL:` comment at the top of its `*Screen` widget. Two competing focal points = redesign.

- ONE `AppButton` with `variant: .filled` (the default) per screen; every sibling action is `tonal`, `outlined`,
  `text` or `AppButton.icon` ([standards/component-system.md](standards/component-system.md)).
- Visual weight budget: one large element, at most three medium, everything else quiet (`onSurfaceVariant`,
  `bodyMedium`, `surface1`). De-emphasise with color role and role size — never `Opacity` on text.
- The app bar carries ≤ 2 icon actions plus overflow; anything else moves into the body or a sheet.
- A `FloatingActionButton` exists only when the screen's focal action is "create"; never beside a bottom
  action bar that holds a filled button.

```dart
// lib/features/{{DOMAIN_A}}/presentation/screens/{{RESOURCE}}_summary_screen.dart
// FOCAL: outstanding-balance numeral (displaySmall). PATTERN: hero numeral + quiet list. RHYTHM: xxl after hero, lg between cards.
class {{RESOURCE_CLASS}}SummaryScreen extends StatelessWidget {
  const {{RESOURCE_CLASS}}SummaryScreen({super.key});
  @override
  Widget build(BuildContext context) => AppScaffold(
        appBar: AppBar(title: Text(context.l10n.summaryTitle)),
        body: ListView(padding: EdgeInsets.all(context.tokens.space.lg), children: [
          BalanceHero(),                                // the ONE focal element
          SizedBox(height: context.tokens.space.xxl),   // breathing zone
          for (final s in sections) ...[SectionCard(s), SizedBox(height: context.tokens.space.lg)],
        ]),
        bottomBar: AppButton(label: context.l10n.payNow, onPressed: ..., expand: true), // thumb zone; variant .filled is the default
      );
}
```

## 5. Copy rules

- Buttons are verb + object (`Save order`, `Delete account`), never `OK`, `Yes`, `Submit`, `Continue` alone.
- Titles are nouns; empty states are one line of fact + one action ("No orders yet" + `Create order`).
- Errors say what happened and what to do next, in that order; no "Oops", no blame, no exclamation marks.
  Message text comes from `Failure.messageKey` ([standards/error-handling.md](standards/error-handling.md)).
- Sentence case everywhere (titles, buttons, tabs); no ALL CAPS except two-letter codes.
- Numbers, dates and currency are formatted by `intl`, never concatenated; every string is an ARB key
  ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)). Destructive confirmations repeat the
  object ("Delete 3 photos?") — rules in [standards/notification-and-feedback.md](standards/notification-and-feedback.md).
- Copy uses concrete {{PROJECT_NAME}} nouns; zero marketing filler inside the app.

## 6. Depth and surfaces

- ≤ 3 elevation tiers visible per screen, mapped to `style.surface1..3` + `style.shadow1..3`; a higher surface
  is always a higher tier. Cards never nest inside cards; a card inside a sheet becomes a plain group.
- Section backgrounds alternate `scheme.surface` / `style.surface1`, never gradients.
- Radius is fixed per component type (`radiusSm` chips + inputs · `radiusMd` buttons · `radiusLg` cards ·
  `radiusXl` sheets) and read from `context.style` — a per-screen radius is a defect.
- Texture (`style.textureAsset`) renders at 2–4 % opacity on the scaffold background only.

## 7. Thumb zones and reach

| Zone (portrait phone) | Place here | Never here |
|---|---|---|
| Bottom third (easy reach) | primary action (`AppScaffold.bottomBar`, FAB), navigation bar, sheet actions | destructive action adjacent to the primary one |
| Middle (stretch) | content, lists, forms | — |
| Top (hard reach) | title, back, ≤ 2 contextual icon actions, search | the screen's primary action |

- The sticky bottom action adds `MediaQuery.paddingOf(context).bottom` and sits above the keyboard inset.
- Every swipe gesture (dismiss, reorder, pull-to-refresh) has a visible tap alternative; gestures are
  discoverable, never required. Tap target ≥ 48 dp is owned by [standards/accessibility.md](standards/accessibility.md).
- Destructive and primary actions are separated by ≥ `space.xl` or by placing destructive in the overflow menu.

## 8. Iconography

- One family: material_symbols_icons 4.x (unverified) (`Symbols.*`), app-wide `IconThemeData(weight: 400, opticalSize: 24, fill: 0)`;
  `fill: 1` marks the selected navigation destination only. Sizes are `tokens.iconSm / iconMd / iconLg`.
- `Icons.adaptive.*` for share / back / more; every icon-only control has a `tooltip` or `Semantics(label:)`.
- Illustrations (empty, error, onboarding) are custom SVGs drawn with `currentColor` + one brand accent so they
  inherit the theme ([standards/images-and-assets.md](standards/images-and-assets.md)); stock packs and emoji graphics are forbidden.

## 9. Craft in the workflow

Compose BEFORE writing widgets. Every new `*Screen` records three decisions in its header comment:
**FOCAL** (§4), **PATTERN** (hero numeral · list + sticky action · form + sticky submit · grid · quiet/data), and
**RHYTHM** (where the breathing zones fall, §3). A screen without the comment fails review.

## 10. Shipping checklist — run before any screen is marked done

1. `// FOCAL:` names one element; exactly one filled `AppButton` on the screen.
2. Display face only on `headline*`/`display*`; no `fontSize:` anywhere in the feature.
3. Gaps use ≥ 2 distinct `space.*` steps with a two-step jump between groups.
4. Primary action inside the bottom third; destructive action not adjacent to it.
5. ≤ 3 surface tiers; radius per component type, from `context.style`.
6. One icon family, one weight; every icon-only control labelled.
7. Copy: verbs on buttons, nouns on titles, no filler, all strings from ARB.
8. Brand color only on primary action / selected state / focus / one accent.
9. Verified light + dark, text scale 1.0 and 2.0 goldens, `meetsGuideline` tests green.
10. The anti-pattern grep below returns nothing for the feature folder.

## Anti-patterns (greppable)

- `Opacity(opacity: 0.5` or `withValues(alpha: 0.5)` on text for de-emphasis instead of `onSurfaceVariant`.
- `Text('OK')`, `Text('Submit')`, `'Oops'`, `'Welcome back'` — copy failures; any string literal in a `Text(`.
- `textAlign: TextAlign.center` on a `bodyLarge` / `bodyMedium` paragraph.
- Two filled `AppButton`s (default variant, or `variant: .filled`) in one screen file; `FloatingActionButton` plus a `bottomBar` button.
- `Icons.` and `Symbols.` in the same feature; emoji characters inside `Text(`.
- `EdgeInsets.all(context.tokens.space.lg)` as the only spacing step in a screen file.
- `Card(child: Card(` or `AppCard` nested in `AppCard`.
- `Divider()` between cards in an airy consumer screen.
- A `*Screen` file without a `// FOCAL:` header comment.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-language.md](standards/design-language.md) · [standards/component-system.md](standards/component-system.md) · [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) · [standards/accessibility.md](standards/accessibility.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/notification-and-feedback.md](standards/notification-and-feedback.md)
