# Design Language: Planlayıcı — "Pastel"

Instantiated as `standards/design-language.md` (2026-12-17, replaces "Plaka" of 2026-12-16, which replaced
the kit's `cupertino-native` pack). Fills the `AppStyle` slot set owned by [design-tokens.md](design-tokens.md)
through `lib/core/theme/style_pack.dart`; widgets never branch on it. The visual source of truth for people
is the root `DESIGN.md` (+ `.impeccable/design.json`); this file is the code-side recipe.

## Identity

- World: a calm pastel dashboard, pinned by the owner with a reference image (soft finance app). Warm
  off-white ground with painted colour blobs, translucent white glass cards, one dark card for the next
  decision, grey labels above bold numbers.
- Feel: airy, not crowded; colour codes life areas only; the dark Sıradaki card is the one loud object.
- Platform: iPhone only, system light/dark (`ThemeMode.system`), San Francisco (no bundled faces).
- Brand mark (owner, 2026-12-18): a geometric coral "P" (#EC5A40; slanted bowl over a square stem),
  no background in the app (owner removed the black square): `AppLogo` draws the transparent, trimmed
  `AppAssets.logo` straight on the ground, `logoSmall` beside Bugün's greeting, `logoLarge` heading the
  sign-in screen. The app icon (iOS + Android, from the 1024 px source) puts it on the warm ground
  #F4F2F0, since iOS icons cannot be transparent.

## Palette strategy

| Role | Light | Dark |
|---|---|---|
| Ground `surface1` (under the blobs) | warm off-white `#F4F2F0` | `#0F0F12` |
| Glass card `surface2` | white @82% `#D1FFFFFF` | graphite @85% `#D91C1C21` |
| Inner tile `surface3` | white @70% | white @8% |
| Sheets/dialogs `surfaceOverlay` | `#FFFFFF` | `#1C1C21` |
| Card edge (`chrome.cardEdge`) | white @70% | white @8% |
| Ink (`primary`, text) | `#17171A` | `#F5F4F2` |
| Secondary text | `#5C5C61` (≥ 4.5:1 on the blob-tinted ground) | `#9C9CA3` |
| Error / overdue | `#BF3A32` | `#FF8F87` |

The backdrop (owner, 2026-12-18; replaced the three blobs) is one radial glow painted by `AppBackdrop`:
Altek vermilion `#FF4B32` (altekcs.com) from the top-right corner fading into the ground, orange to black in
dark (`AppTokens.chrome.glow`, 95% dark / 50% light). The greeting at the top left stays on the faded part so
muted text keeps ≥ 4.5:1. Never `BackdropFilter`. The dark Sıradaki card is a `heroTop → heroBottom`
gradient with `onHero` / `onHeroMuted` text and `heroChip` pills.

Area colours live in `AppTokens.areas` (`AreaColors`, light/dark pair): `of(area)` is the strong tone (icon,
progress fill, check ring; ≥ 3:1 on its tint and on a card), `tint(area)` the soft circle and track.

| Area | Light strong / tint | Dark strong |
|---|---|---|
| iş (work) | `#3D6FE0` / `#E4ECFC` | `#8AACF7` |
| ders (course) | `#A87400` / `#FBF0D6` | `#F2C14E` |
| spor (gym) | coral-orange `#D9582F` / `#FDE7DC` (kept apart from error red) | `#F4A07E` |
| beslenme (nutrition) | `#238A50` / `#E0F3E7` | `#6CCB8E` |
| kişisel (personal) | lavender `#8466D6` / `#ECE6FA` | `#BBA7F2` |

Dark tints are the strong tone @20%. On the dark card, dots use `AreaColors.dark` in both modes.

## Token recipe

`style_pack.dart`: radii 12 / 18 / 28 (cards) / 32 (sheets); `shadow3` = 1 px contact + 40 px soft warm
shadow (dark: one deep shadow). `AppTokens` getters: `cardInsets` 20, `iconCircle` 44, `iconGlyph` 20,
`areaDot` 8, `progressHeight` 5, `heroAction` 50 (ok pill), `tabBarHeight` 64, `tabItem` 48,
`tabBarShadow`, `heroFill`; goal charts: `chartStroke` 12, `gaugeStroke` 18, `chartGap` 4, `chartLine` 2.5,
`chartDot` 10, `gaugeDiameter` 236, `ringChart` 104, `segmentRing` 92, `columnChartHeight` 88,
`lineChartHeight` 64, colour `chrome.chartTrack` (ink 8% / white 12%).

## Typography

System font everywhere. Slots ([app_typography.dart](../../lib/core/theme/app_typography.dart)):

| Role | Use | Spec |
|---|---|---|
| `displayMedium` | Sıradaki start time | 44 w700, −1.4 tracking, tabular |
| `headlineMedium` | screen title (Bugün date, tab roots) | 30 w700 |
| `headlineSmall` | hero end time | 22 w700 tabular |
| `titleLarge` | hero block title | 19 w600 |
| `titleMedium` | section titles, row values, pushed-page title | 17 w600 |
| `titleSmall` | area names, list titles | 15 w600 |
| `bodyMedium` / `bodySmall` | item titles / subtitles, trailing times | 15 / 13 |
| `labelMedium` | grey labels above values, units, chips | 13 w500 |
| `labelSmall` | counts on the dark card | 12 w600 tabular |

`AppTypography.tabular` / `struck` are the only text decorations. Tab roots get the 30 pt title left-aligned;
a pushed page (`ModalRoute.impliesAppBarDismissal`) gets a centred 17 pt title.

## Motion

`AppMotion`: `expand` 320 ms, `stagger` 45 ms, `dim` 200 ms, `easeOutCubic`. One motion moment per screen:
opening an area (items rise in a stagger, chevron turns). The tab circle cross-fades (`dim`).
`AppMotion.of(context, d)` returns zero under Reduce Motion. Haptics: `selectionClick` on area and tab taps,
light impact on ok/done.

## Component treatments

| Component | Treatment |
|---|---|
| Screen | `AppScaffold` wraps everything in `AppBackdrop`; scaffold and app bar are transparent; status bar style follows the theme |
| Glass card | `AppCard`: `surface2`, radius 28, `cardEdge` hairline, `shadow3`; `AppSection` = titled `AppCard` with hairline-separated rows |
| Header (Bugün) | grey greeting by the hour over the bold date; round glass "+" (`AppCircleButton`) opens the task form |
| Sıradaki | the one dark card: area chip + relative-time pill, grey "Sıradaki", 44 pt start time with muted end time, title, day segments (ok white, done-other grey, next in area colour, open/skipped faint) with "N/M ok", full-width white ok pill |
| Alanlar | `AreaTiles`: glass tiles two up (odd last and ≥1.3× text full width): `AppAreaIcon` badge + `AppProgressRing`, grey name over bold value (muted unit), one line (overdue as alert icon + red count, then the top item); tap (sinks to 0.97) opens the area's items in `showAppSheet` |
| Area progress | spor = gym days / target, beslenme = protein / target, others = finished blocks / (finished + open) |
| Item rows | `TodayRowFrame`: 48 dp `StateMark` (ring open, filled + tick ok, half done-other, struck skipped) or area dot; titles align with the area name |
| Hedefler | under Sıradaki, `GoalsSection` (`features/panel/presentation/widgets/goals_section.dart`): Haftalık plan (`AppGauge` segmented by area's ok blocks over `chrome.chartTrack`, area key, `AppColumnChart` ink ok over planned), Spor (`AppSegmentRing` of the weekly target + week dots) and Kilo (latest, change over 90 days, `AppLineChart` monotone with soft fill; the card logs today's weight through `showAppNumberPrompt`) side by side, stacked at text scale ≥ 1.3, then Beslenme (`AppRings` protein/kcal + protein `AppColumnChart` over target tracks). Charts: `core/widgets/app_charts.dart`, take a `LifeArea` (none = ink), static, `ExcludeSemantics`; the card's `Semantics` label reads the numbers |
| Tasks | `TaskTile`: `AppCheckCircle` in the area colour, title, "area · Bitiş" with "Gecikti" in red, priority badge |
| App bar buttons | back and actions are round glass buttons (`AppCircleButton.styleOf`) on the page inset |
| Undo | every ok / done shows a snackbar (ink fill) with "Geri al" |
| Tab bar | `AppTabBar`: frosted glass pill (`BackdropFilter` blur `tabBarBlur`, fill `chrome.bar`, graphite in dark; the one blurred surface), `AppTab(glyph:, label:)` (labels for VoiceOver), slots `tabSlot` × `tabItem`, idle glyphs quiet grey (`chrome.idle`); the selected slot holds a stadium lens of faint vermilion (`chrome.selected`) with a bloom (`tabLensGlow`) that slides to the new slot leading edge first, so it stretches and settles (`AppMotion.slide`); the selected glyph turns vermilion (`chrome.onSelected`), line → duotone with a fade + scale pop (`dim`), then wiggles once (`AppMotion.shake`); a pressed glyph sinks to 0.86 (`press`); no slide or wiggle under reduced motion; visual order Hafta · Görevler · Bugün · Spor · Daha fazla (`_branchOf` in `app_shell.dart`); ignores text scaling; `extendBody`, so every tab screen ends with `AppBottomInset()` |
| Glyphs | `AppGlyphIcon` (`core/widgets/app_glyph.dart`): the app's own set drawn as Dart paths on a 24 grid (week, tasks, today, gym, more, work, course, nutrition, personal). Line style (1.7 strokes) for idle tabs; duotone (base at 36% + solid key, cut-outs via `BlendMode.clear` in a layer) for the selected tab and `AppAreaIcon` (26 pt in the 44 circle). Colour and size come from `IconTheme`, like `Icon`; adding a glyph = one `_Spec` builder |
| Icons | Lucide (`lucide_icons_flutter`) for small utility icons only (chevrons, plus, check, alert, back): 300 for large empty-state glyphs, 500 elsewhere, 600 for the check tick. Not `phosphor_flutter` 2.1.0 (extends final `IconData`); no Material or Cupertino glyphs |
| Large text | at text scale ≥ 1.2 a row's trailing value moves under the title; subtitles take 3 lines |

## Anti-patterns

- Mixing areas in one list; area colour on chrome, headers or buttons; a second accent colour.
- `BackdropFilter` glass, gradient text, more than one dark card per screen.
- Eyebrows/kickers above headings (grey labels sit above values, not titles), side bars on rounded cards,
  emoji or unicode icons.
- Bundling fonts, `fontSize:` outside `app_typography.dart`, colour literals outside `lib/core/theme/`.
- Animating more than the open-area moment; ignoring Reduce Motion.

See also: [design-tokens.md](design-tokens.md) · [design-craft.md](design-craft.md) · [component-system.md](component-system.md) · [motion-and-haptics.md](motion-and-haptics.md) · [accessibility.md](accessibility.md)
