---
name: Planlayıcı
description: A personal day loaded like a barbell. Competition-plate colours code life areas on a monochrome ink and chalk ground.
colors:
  ink: "#151617"
  chalk: "#F1F1EF"
  ground-light: "#ECEDEE"
  card-light: "#FFFFFF"
  card-inset-light: "#F6F6F7"
  hairline-light: "#D5D6D9"
  muted-light: "#5E6064"
  ground-dark: "#141516"
  card-dark: "#222326"
  card-raised-dark: "#2B2C30"
  hairline-dark: "#34363A"
  muted-dark: "#A3A5A8"
  plate-work: "#1E5BD8"
  plate-work-dark: "#2F6BEA"
  plate-course: "#E9B500"
  plate-course-dark: "#F4C21B"
  plate-course-stroke: "#AD8200"
  plate-gym: "#D72630"
  plate-gym-dark: "#D72630"
  plate-nutrition: "#1B7F41"
  plate-nutrition-dark: "#23934D"
  plate-personal: "#6B6E73"
  plate-personal-dark: "#E6E6E3"
  on-plate-light: "#1A1500"
  on-plate-dark: "#FFFFFF"
  overdue-coral: "#C4302B"
  signal: "#F26A3A"
  signal-deep: "#DC4A1F"
  tab-bar-light: "#2A2B2E"
  tab-bar-dark: "#2B2C30"
  overdue-coral-dark: "#FF8A80"
typography:
  stamp:
    fontFamily: "SF Pro (system)"
    fontSize: "56px"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "-2px"
    fontFeature: "tnum"
  large-title:
    fontFamily: "SF Pro (system)"
    fontSize: "32px"
    fontWeight: 800
    letterSpacing: "-0.5px"
  count:
    fontFamily: "SF Pro (system)"
    fontSize: "24px"
    fontWeight: 800
    lineHeight: 1.1
    letterSpacing: "-0.6px"
    fontFeature: "tnum"
  hero-title:
    fontFamily: "SF Pro (system)"
    fontSize: "20px"
    fontWeight: 600
    lineHeight: 1.25
    letterSpacing: "-0.2px"
  bar-title:
    fontFamily: "SF Pro (system)"
    fontSize: "17px"
    fontWeight: 600
    letterSpacing: "-0.2px"
  card-title:
    fontFamily: "SF Pro (system)"
    fontSize: "16px"
    fontWeight: 600
    lineHeight: 1.25
  label:
    fontFamily: "SF Pro (system)"
    fontSize: "13px"
    fontWeight: 600
rounded:
  sm: "10px"
  md: "14px"
  lg: "18px"
  xl: "22px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "24px"
  xxl: "32px"
components:
  next-block:
    backgroundColor: "{colors.plate-work}"
    textColor: "{colors.on-plate-dark}"
    rounded: "{rounded.xl}"
    padding: "18px 16px 18px 18px"
  ok-button:
    backgroundColor: "{colors.on-plate-dark}"
    textColor: "{colors.ink}"
    rounded: "999px"
    size: "52px"
  area-card:
    backgroundColor: "{colors.card-light}"
    textColor: "{colors.ink}"
    rounded: "{rounded.lg}"
    padding: "12px 16px"
  area-card-dark:
    backgroundColor: "{colors.card-dark}"
    textColor: "{colors.chalk}"
    rounded: "{rounded.lg}"
    padding: "12px 16px"
  plate-edge:
    backgroundColor: "{colors.plate-gym}"
    rounded: "{rounded.md}"
    height: "7px"
  state-mark:
    size: "22px"
    height: "48px"
    width: "48px"
---

# Design System: Planlayıcı

## Overview
**Creative North Star: "The Loaded Barbell"**

The day is a bar loaded with plates. Each life area owns one competition-plate colour (work blue, course yellow, gym red, nutrition green, personal chalk) and its own stack of cards. Tucked cards show as plate-edge slivers, so an area's load reads before it opens. Everything else is monochrome: cool chalk-concrete ground and white cards in light, rubber-black ground and graphite cards in dark, with ink or chalk as the one interactive tint. Colour codes areas and never decorates.

The build is iOS-native chrome (large title, native tab bar, 44-plus pt targets, SF text) carrying one loud idea. Numerals are stamped: heavy, tabular, tightly tracked system SF; words stay quiet in the same family. It rejects the category default of a grey inset list of counts with a single accent.

**Key Characteristics:**
- Five plate colours as area codes only; interactive tint is ink (light) or chalk (dark).
- Plate-edge slivers under collapsed stacks, narrowing step by step.
- Stamped tabular numerals at weight 800 for times and counts.
- Generous radii (14 to 22), hairline 0.5 px borders, one soft shadow in light only.
- Follows system light and dark; Reduce Motion swaps instantly.

## Colors
Monochrome ground with five saturated plate colours reserved for area identity.

### Primary
- **Ink** (#151617): interactive tint and text in light. **Chalk** (#F1F1EF): the same role in dark.

### Secondary (plate colours, area codes)
- **Barbell Blue** (#1E5BD8, dark #2F6BEA): iş. Filled Sıradaki block, stack dot, plate edges.
- **Plate Yellow** (#E9B500, dark #F4C21B): ders. Text on it is #1A1500. Strokes and marks on a card use the stronger #AD8200 in light (3:1) so the yellow stays legible.
- **Iron Red** (#D72630 in both modes; brighter reds fail 4.5:1 for white text on the hero): spor.
- **Gym Green** (#1B7F41, dark #23934D): beslenme.
- **Chalk Grey** (#6B6E73, dark #E6E6E3): kişisel; appears only when it has items.

### Neutral
- Light: ground #ECEDEE, cards #FFFFFF, inset #F6F6F7, hairline #D5D6D9, muted text #5E6064.
- Dark: ground #141516, cards #222326, raised #2B2C30, hairline #34363A, muted text #A3A5A8.
- **Overdue Coral** (#C4302B, dark #FF8A80): the theme error colour, used for overdue items.

### Signal (owner's choice, 2026-12-16)
- **Signal Orange** (#F26A3A → #DC4A1F, top-to-bottom): the raised Bugün button in the tab bar, and nothing else. It is the one colour that codes no area; white glyph on it (3.4:1, icon-only).

### Named Rules
**The Full-Ink Hero Rule.** Text on a filled hero uses the full on-colour (no alpha); hierarchy there comes from size and weight.

**The Plates Only Rule.** Plate colours identify an area (dot, stack edges, hero fill, state marks); they never decorate headers, buttons or backgrounds of other things.
**The On-Plate Text Rule.** Text on a plate fill is chosen by brightness: #1A1500 on yellow and chalk, white on blue, red, green.

## Typography
**Display and Body Font:** San Francisco (platform system font); no bundled face. Numerals are the signature: heavy, tabular, tight.

### Hierarchy
- **Stamp** (800, 56/1.0, -2 tracking, tabular): the Sıradaki time.
- **Large title** (800, 32, -0.5): "Bugün".
- **Count** (800, 24/1.1, -0.6, tabular): stack counts.
- **Hero title** (600, 20/1.25): Sıradaki block title.
- **Bar title** (600, 17): small nav bars.
- **Card title** (600, 16/1.25): item rows.
- **Label** (600, 13): stack labels and meta.

Struck-through titles mark skipped items.

## Layout
4 dp grid (4, 8, 12, 16, 24, 32). Page side inset 16; section gap 24; content max width 640. Card inner padding 12 by 16; hero padding 18/16/16/18. One CustomScrollView per screen with an iOS large-title bar: 44 nav bar + a 52 title line scaled by Dynamic Type. Tap targets 48 dp. Stacks sit one per area in a single column; one stack open at a time.

## Elevation & Depth
Tonal layering first: ground, card, raised. Depth between stacks comes from plate-edge slivers, not shadow. Light cards carry one soft shadow; dark cards carry none.

**Shadow Vocabulary:** light `0 1px 2px rgba(0,0,0,.08), 0 6px 16px rgba(0,0,0,.06)`. A dark shadow token exists (`0 8px 20px rgba(0,0,0,.6)`) but the stack card does not apply it.

## Shapes
Radii 10, 14, 18, 22. Cards use 18, the hero block 22, plate edges round only their bottom corners at 14. Ok button and state marks are circles. Borders are 0.5 px hairlines.

## Components
**Sıradaki block.** Full-width, filled in the next item's plate colour, radius 22: 56 px stamp time, minutes-until line, title, area and project line, a 52 px round ok button top right.
**Area stack (collapsed).** White or graphite card, radius 18: area dot and label left, large count right, the top item row, then up to three plate-edge slivers (7 px tall, inset 8, 16, 24 px per side, area colour at 100, 70, 45 percent opacity). Empty stacks show a muted line and no edges.
**Area stack (open).** Cards lay out one under another with a 45 ms stagger over 320 ms; sibling stacks dim to 45 percent opacity over 200 ms.
**State mark.** 22 px glyph in a 48 px target: open = ring, done = filled disc with ground-colour tick, other = ring with half fill, skipped = muted ring with strike. Open and done use the area stroke colour.
**Tab bar.** A floating graphite pill (#2A2B2E light, #2B2C30 dark with a 0.5 px #3A3C41 hairline), 64 tall, 16 side insets, resting above the home indicator with a soft shadow (`0 8px 24px`). Order: Hafta, Görevler, Bugün, Spor, Daha fazla. Bugün sits in the middle as a raised 56 px Signal Orange circle with an orange glow (`0 6px 18px`). Side tabs: Lucide icon (300 weight idle, 500 selected) over an 11 px label; selected white, idle #A3A5A8. Labels ignore Dynamic Type, as iOS tab bars do. Content scrolls under the pill; every tab screen ends with room for it.
**Icons.** Lucide (`lucide_icons_flutter`), one set across the app: thin 300 weight for idle chrome, 500 for selected and for small in-card glyphs (chevrons, the rising arrow).

## Do's and Don'ts
### Do:
- **Do** use plate colours only to code the five life areas.
- **Do** set times and counts in tabular 800-weight SF.
- **Do** show an area's load as plate-edge slivers under its collapsed stack.
- **Do** use #AD8200 for yellow strokes on light cards.
- **Do** read spacing and radii from tokens (4 dp grid, 10 to 22).
### Don't:
- **Don't** mix areas in one stack or tint chrome with an area colour.
- **Don't** use a hue accent for buttons or tabs; the tint is ink or chalk. The single exception is the Signal Orange Bugün button.
- **Don't** mix icon sets; Lucide only.
- **Don't** add eyebrows or kickers above titles, or glyph-style decoration.
- **Don't** apply shadows in dark; layer with tone.
- **Don't** animate when Reduce Motion is on.
