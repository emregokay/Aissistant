# Design Language: Planlayıcı — "Plaka"

Instantiated as `standards/design-language.md` (2026-12-16, replaces the kit's `cupertino-native` pack).
Fills the `AppStyle` slot set owned by [design-tokens.md](design-tokens.md) through
`lib/core/theme/style_pack.dart`; widgets never branch on it. The visual source of truth for people is the
root `DESIGN.md` (+ `.impeccable/design.json`); this file is the code-side recipe.

## Identity

- World: a gym's competition plates. Each life area owns one IWF plate colour; everything else is rubber,
  chalk and graphite. Numbers are "stamped": heavy, tabular, tight.
- Feel: calm iOS chrome, one loud object per screen (the next decision), colour only where it means an area.
- Platform: iPhone only, system light/dark (`ThemeMode.system`), San Francisco (no bundled faces).

## Palette strategy

| Role | Light | Dark |
|---|---|---|
| Ground `surface1` | chalk-concrete `#ECEDEE` | rubber black `#141516` |
| Card `surface2` | white `#FFFFFF` | graphite `#222326` |
| Raised `surface3` | `#F6F6F7` | `#2B2C30` |
| Hairline | `#D5D6D9` @0.5 | `#34363A` @0.5 |
| Tint (`primary`) | ink `#151617` | chalk `#F1F1EF` |
| Secondary text | `#5E6064` | `#A3A5A8` |
| Error / overdue | `#C4302B` | `#FF8A80` |

`ColorScheme.fromSeed(ink, DynamicSchemeVariant.monochrome).copyWith(...)` in `app_theme.dart`: the
interactive tint is monochrome, so it never competes with area colours.

Area colours live in `AppTokens.areas` (`AreaColors`, light/dark pair; [design-tokens.md](design-tokens.md)):

| Area (`LifeArea`) | Light | Dark | Text on it |
|---|---|---|---|
| work (iş, meeting) | `#1E5BD8` | `#2F6BEA` | white |
| course (ders) | `#E9B500` (stroke `#AD8200`) | `#F4C21B` | `#1A1500` |
| gym (spor) | `#D72630` | `#D72630` (brighter reds fail white text) | white |
| nutrition (beslenme) | `#1B7F41` | `#23934D` | white |
| personal (kişisel, rest, idea) | `#6B6E73` | `#E6E6E3` | by brightness |

Signal orange (`#F26A3A`→`#DC4A1F`, `AppTokens.chrome`) is the owner's one exception to the monochrome tint (2026-12-16): the raised Bugün tab button only.

HARD RULE: an area colour appears only as (a) the filled hero card of that area, (b) its dot, state mark
and plate-edge slivers. Never on headers, buttons, backgrounds or text runs. `AreaColors.on(area)` picks the
text colour on a fill; `stroke(area)` is for thin marks (yellow fails as a hairline on white).

## Token recipe

`style_pack.dart`: radii 10 / 14 / 18 / 22; light cards float on a two-layer soft shadow (`shadow3`),
dark cards are tonal with a deep shadow. `AppTokens` geometry getters used by Bugün: `stackEdge` 7
(sliver height), `stackEdgeStep` (= `space.sm`, sliver inset), `areaDot` 10, `heroAction` 52 (round ok),
`navBar` 44 + `largeTitle` 52 scaled by the text scaler (large-title bar), `cardInsets`, `heroInsets`.

## Typography

System font everywhere. Slots ([app_typography.dart](../../lib/core/theme/app_typography.dart)):

| Role | Use | Spec |
|---|---|---|
| `displayMedium` | hero start time | 56 w800, height 1, −2 tracking, tabular |
| `headlineMedium` | large title | 32 w800 |
| `headlineSmall` | stack counts (3, 1 / 3, 74 / 140 g) | 24 w800 tabular |
| `headlineLarge` | hero title | 20 w600 |
| `titleLarge` | collapsed bar title | 17 w600 |
| `titleSmall` | card titles | 16 w600 |
| `labelMedium` | stack labels | 13 w600 |

`AppTypography.tabular` / `struck` are the only text decorations. Times and amounts are always tabular and
right-aligned. The theme sets no `appBarTheme.titleTextStyle` (it would shrink the large title).

## Motion

`AppMotion`: `expand` 320 ms, `stagger` 45 ms, `dim` 200 ms, `easeOutCubic`. One motion moment per screen:
opening a stack (cards rise in a stagger, siblings dim to 0.45). `AppMotion.of(context, d)` returns zero
under Reduce Motion. Haptics: `selectionClick` on stack taps, light impact on ok/done.

## Component treatments

| Component | Treatment |
|---|---|
| Hero ("Sıradaki") | card filled with the area colour, all text in full `on(area)` (no alpha: AA); huge start time, "N dk sonra · bitiş HH:MM", title, "area · project"; round 52 ok button in `on(area)` |
| Stack (collapsed) | `surface2` card: dot + area label (+ "· N geciken" in error), big count right; first real item; up to 3 plate-edge slivers below (opacity 1 / .7 / .45) |
| Stack (open) | header row with a collapse chevron, then each item as its own card; one stack open at a time |
| State mark | ring = open, filled + tick = ok, half = done other, struck = skipped; 48 dp tap box |
| Undo | every ok / done shows a snackbar with "Geri al" |
| Tab bar | `AppTabBar` (core/widgets): floating graphite pill, Bugün raised in the middle as a Signal Orange circle (`AppTokens.chrome.signal`), visual order Hafta · Görevler · Bugün · Spor · Daha fazla mapped to branches in `app_shell.dart`; labels ignore Dynamic Type; `extendBody` on the shell scaffold, so every tab screen's scroll view ends with `AppBottomInset()` |
| Icons | Lucide only (`lucide_icons_flutter`): `LucideIcons300` idle, `LucideIcons500` selected and small in-card glyphs. Not `phosphor_flutter` 2.1.0 (extends `IconData`, which is final in Flutter 3.47); no Cupertino or Material glyphs |
| Large text | at text scale ≥ 1.2 a row's trailing value moves under the title (3 title lines) |

## Anti-patterns

- Mixing areas in one stack; area colour on chrome; a second accent colour.
- Eyebrows/kickers above headings, side bars on rounded cards, emoji or unicode icons.
- Bundling fonts (owner declined Archivo, 2026-12-16), `fontSize:` outside `app_typography.dart`.
- Animating more than the open-stack moment; ignoring Reduce Motion.

See also: [design-tokens.md](design-tokens.md) · [design-craft.md](design-craft.md) · [component-system.md](component-system.md) · [motion-and-haptics.md](motion-and-haptics.md) · [accessibility.md](accessibility.md)
