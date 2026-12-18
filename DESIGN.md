---
name: Planlayıcı
description: A calm pastel glass dashboard of the day. Soft white cards float over painted colour blobs; each life area keeps its own pastel; one dark card holds the next decision.
colors:
  ink: "#17171A"
  chalk: "#F5F4F2"
  ground-light: "#F4F2F0"
  ground-dark: "#0F0F12"
  glass-light: "#FFFFFF"
  glass-dark: "#1C1C21"
  muted-light: "#5C5C61"
  muted-dark: "#9C9CA3"
  error-light: "#BF3A32"
  error-dark: "#FF8F87"
  hero-top: "#26262B"
  hero-bottom: "#141417"
  hero-muted: "#ABABB2"
  work-blue: "#3D6FE0"
  work-blue-tint: "#E4ECFC"
  course-amber: "#A87400"
  course-amber-tint: "#FBF0D6"
  gym-coral: "#D9582F"
  gym-coral-tint: "#FDE7DC"
  nutrition-green: "#238A50"
  nutrition-green-tint: "#E0F3E7"
  personal-lavender: "#8466D6"
  personal-lavender-tint: "#ECE6FA"
  work-blue-dark: "#8AACF7"
  course-amber-dark: "#F2C14E"
  gym-coral-dark: "#F4A07E"
  nutrition-green-dark: "#6CCB8E"
  personal-lavender-dark: "#BBA7F2"
typography:
  display:
    fontFamily: "SF Pro (system)"
    fontSize: "44px"
    fontWeight: 700
    lineHeight: 1.05
    letterSpacing: "-1.4px"
    fontFeature: "tnum"
  headline:
    fontFamily: "SF Pro (system)"
    fontSize: "30px"
    fontWeight: 700
    lineHeight: 1.15
    letterSpacing: "-0.6px"
  headline-small:
    fontFamily: "SF Pro (system)"
    fontSize: "22px"
    fontWeight: 700
    lineHeight: 1.15
    letterSpacing: "-0.4px"
    fontFeature: "tnum"
  title:
    fontFamily: "SF Pro (system)"
    fontSize: "17px"
    fontWeight: 600
    lineHeight: 1.25
    letterSpacing: "-0.2px"
  body:
    fontFamily: "SF Pro (system)"
    fontSize: "15px"
    fontWeight: 400
    letterSpacing: "0px"
  label:
    fontFamily: "SF Pro (system)"
    fontSize: "13px"
    fontWeight: 500
    letterSpacing: "0px"
rounded:
  sm: "12px"
  md: "18px"
  lg: "28px"
  xl: "32px"
  full: "999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "24px"
  xxl: "32px"
components:
  glass-card:
    backgroundColor: "{colors.glass-light}"
    rounded: "{rounded.lg}"
    padding: "20px"
  hero-card:
    backgroundColor: "{colors.hero-top}"
    textColor: "#FFFFFF"
    rounded: "{rounded.lg}"
    padding: "20px"
  hero-ok-pill:
    backgroundColor: "#FFFFFF"
    textColor: "{colors.ink}"
    rounded: "{rounded.full}"
    height: "50px"
  circle-button:
    backgroundColor: "{colors.glass-light}"
    textColor: "{colors.ink}"
    rounded: "{rounded.full}"
    size: "44px"
  area-icon:
    backgroundColor: "{colors.work-blue-tint}"
    textColor: "{colors.work-blue}"
    rounded: "{rounded.full}"
    size: "44px"
  tab-bar:
    backgroundColor: "{colors.glass-light}"
    rounded: "{rounded.full}"
    padding: "8px"
    height: "64px"
  tab-item:
    textColor: "{colors.muted-light}"
    rounded: "{rounded.full}"
    size: "48px"
  tab-item-selected:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.chalk}"
    rounded: "{rounded.full}"
    size: "48px"
---

# Design System: Planlayıcı

## Overview

**Creative North Star: "The Pastel Daybook"**

A calm dashboard of one person's day. A warm off-white ground (near-black in dark) carries one vermilion glow from the top-right corner, orange fading into the ground; every card is translucent white glass floating over them, with a wide soft shadow. Colour is not decoration: it codes the five life areas, each with its own pastel. Everything else is ink on glass. The owner pinned this look with a reference image (soft pastel finance app, 2026-12-17) after rejecting a heavy, stamped earlier look.

The system follows the iPhone's light/dark setting. Dark keeps the same structure: near-black ground, dimmed blobs, graphite glass, pastels lifted to lighter tones. Type is the platform's San Francisco face only (nothing bundled); numbers are bold with tabular figures. The tab bar and the life areas use the app's own glyph set (drawn in code on a 24 grid): a line style for idle tabs and a duotone style (soft base under a solid key shape, with real cut-outs) for selected tabs and area icons. Small utility icons (chevrons, plus, check, alert) are Lucide.

**Key Characteristics:**
- Painted blobs behind translucent glass cards; no real blur.
- One pastel per life area, used for area identification only.
- At most one dark card per screen (the Sıradaki hero).
- Grey small labels above bold tabular values.
- Floating white pill tab bar, icons only.
- iPhone only; Dynamic Type and Reduce Motion respected.
- Brand mark: geometric coral "P", no background in the app (Bugün header, sign-in); the app icon sets it on the warm ground.

## Colors

A warm neutral ground and ink text, with five pastels that each mean one life area.

### Primary
- **Ink** (#17171A): text, filled buttons, the selected tab circle. In dark, Chalk (#F5F4F2) takes this role.

### Secondary (life areas; strong tone / soft tint)
- **İş Blue** (#3D6FE0 / #E4ECFC): work. Dark: #8AACF7 over a 20% tint.
- **Ders Amber** (#A87400 / #FBF0D6): course. Dark: #F2C14E.
- **Spor Coral** (#D9582F / #FDE7DC): gym, a coral-orange kept apart from error red. Dark: #F4A07E.
- **Beslenme Green** (#238A50 / #E0F3E7): nutrition. Dark: #6CCB8E.
- **Kişisel Lavender** (#8466D6 / #ECE6FA): personal. Dark: #BBA7F2.

### Neutral
- **Warm Ground** (#F4F2F0 light, #0F0F12 dark): the page under the blobs.
- **Glass** (white at 82% light, #1C1C21 at 85% dark): cards. Inner tile: white 70% / white 8%.
- **Muted** (#5C5C61 light, #9C9CA3 dark): secondary text and idle tab icons.
- **Hero Graphite** (#26262B to #141417 diagonal; dark #34343B to #232328): the dark Sıradaki card; muted text on it #ABABB2.
- **Error** (#BF3A32 light, #FF8F87 dark): failures and overdue emphasis only.
- **Glow** (2026-12-18, replaced the blobs): Altek vermilion #FF4B32 (altekcs.com) radiating from the top-right corner and fading into the ground: orange to black in dark (95% at the corner), a peach wash on off-white in light (50%).

### Named Rules
**The Area Pastel Rule.** A pastel appears only to name its life area (area badge, progress ring and bar, check circle, dot). Never use one as a generic accent, and never mix areas in one stack.
**The Coral Is Not Red Rule.** Spor coral and error red must stay distinguishable; overdue states do not borrow the gym colour for meaning.
**The One Dark Card Rule.** Only the next-block hero is dark; everything else is glass or tinted.

## Typography

**Display / Body Font:** SF Pro via the platform default (no bundled face). Weight and tabular figures carry the character, not a custom family.

### Hierarchy
- **Display** (700, 44px, 1.05, -1.4 tracking, tabular): the hero's block time.
- **Headline** (700, 30px, 1.15): screen-level headings.
- **Headline Small** (700, 22px, tabular): values and the date.
- **Title** (600, 19/17/15px): card and row titles.
- **Body** (400, 16/15px): item text; Small is 13px for subtitles.
- **Label** (500-600, 12-15px): chips, pills, button text; 12px labels are tabular.

## Layout

Single column, page inset 16px, content capped at 640px wide. Spacing on a 4px grid (4, 8, 12, 16, 24, 32); gap between sections 24px; card padding 20px. Touch targets 48px minimum (tab items 48, icon circles 44). Every screen ends with a bottom inset that clears the floating tab bar. At text scale 1.2 and above, rows reflow so titles keep their width.

## Elevation & Depth

Depth is soft glass over colour, not borders. Cards sit on a wide, low-contrast shadow with a 0.5px light hairline edge.

**Shadow Vocabulary**
- **Card (light):** `0 1px 3px rgba(43,26,20,.05), 0 4px 12px rgba(43,26,20,.08), 0 20px 44px -6px rgba(43,26,20,.14)` (contact, lift, warm ambient; the earlier single 8% layer read as no shadow on the blobs, 2026-12-18).
- **Card (dark):** `0 1px 3px rgba(0,0,0,.25), 0 14px 34px rgba(0,0,0,.45)`.
- **Area badge:** `0 4px 10px` of the badge colour at 28% (35% in dark).
- **Tab bar:** `0 10px 30px` of ink at 10% (black 35% in dark, `chrome.barShadow`); the selected lens blooms vermilion (`0 0 18px`, spread -2).

### Named Rules
**The Painted Glass Rule.** Translucency reads over painted radial blobs only. Never apply BackdropFilter blur.

## Shapes

Generous and round. Cards 28px radius; sheets and dialogs 32 and 28; inner shapes 12-18; everything interactive that is small is a full circle or stadium (icon circles, check circles, ok pill, tab bar). Progress bars are 5px tall with fully rounded ends.

## Components

### Glass Card
Translucent white (graphite in dark), 28px radius, 0.5px light edge, soft shadow, 20px padding. Optional tap makes the whole card an ink-splash target. Section cards divide rows with inset hairlines.

### Hero Card (Sıradaki)
The one dark card: diagonal graphite gradient, same 28px radius, white text, muted grey label. Holds an area chip and relative-time chip (soft white-12% stadiums), a 44px tabular time, title, a segmented day-progress strip, and a full-width white ok pill (50px, ink text, check icon).

### Area Tile, Badge and Sheet
Alanlar is a two-up grid of glass tiles (12px gaps); an odd last tile, and every tile from 1.3× text size, goes full width with the badge left and the ring right. A tile holds the area badge top left and a 30px progress ring top right (4px stroke, the strong tone over itself at 16%), then the grey area name over a bold tabular value with a muted unit, then one line: overdue as a red alert icon and count, then the most actionable item. The badge is a 44px rounded square (14px corner) filled with the area's saturated tone lit from the top left (light: 30% white to the tone; dark: the light set's tones, ±12%), a 22px white line glyph (stroke ×1.15: iş briefcase, ders mortarboard, spor dumbbell, beslenme bowl with sprout, kişisel person with sparkle) and a soft drop shadow in its colour. A tile sinks to 0.97 under a tap (120ms, none under Reduce Motion) and opens the area's sheet: drag handle, 56px badge, name and value, the area's progress bar, then its items one under another rising in a 45ms stagger; the sheet opens at its content's height and keeps its own snack bar layer, so undo shows above the barrier. An empty area's tile reads "Bugün boş" and does not open.

### Goal Charts (Hedefler)
Under Sıradaki on Bugün, each goal in its own glass card; Spor and Kilo share a row (stacked at large text). Haftalık plan: a half-circle gauge (18px stroke, round caps, 4px gaps) filled left to right by each area's ok blocks in its strong tone over a neutral track, the ok count in 44px tabular inside with "Bu hafta ok" above and "N bloktan" below, an area key, then seven ink columns (ok) over grey tracks (planned), today's label bold. Spor: a ring split into the weekly target's segments (coral filled, tint open), the week as seven dots (gym days filled, today ringed), the next workout below. Kilo: the latest weight bold with the change over the 90-day window, a monotone line with a soft green fill and an end dot; the whole card is a button that logs today's weight (empty: a green "Kilo ekle" pill). Beslenme: two concentric rings (protein, kcal: green and green at 50%) around the duotone bowl with keys, then seven green protein columns over target-height tracks. Charts are painted once with no entrance motion and are hidden from VoiceOver; each card reads its numbers instead.

### Check Circle
24px circle in the area's strong tone: 2px outline when open, filled with a check when done; 48px tap area.

### Circle Button
44px glass circle with 0.5px edge, ink icon; used for header actions such as new task.

### Tab Bar
Frosted glass pill floating above the bottom inset (background blur 24, white 72% / graphite 65% in dark, hairline edge; bar 64px, 8px padding, 56×48 slots), icons only. Visual order: Hafta, Görevler, Bugün, Spor, Daha fazla. Glyphs: Hafta calendar with a solid header and today's cell, Görevler two stacked cards with a tick, Bugün a sun with alternating rays, Spor a dumbbell, Daha fazla three tiles and a circle. Idle glyphs are 1.7-unit line drawings in a quiet grey. The selected item sits in a stadium lens of faint Altek vermilion (#FF4B32 at 10%, 16% in dark) with a soft vermilion bloom; the lens slides to a newly selected tab, leading edge first, so it stretches and settles (420ms). The selected glyph turns vermilion duotone with a small pop (fade + scale from 0.7, 200ms), then wiggles once (damped rotation, about 14° at most, 460ms). A pressed glyph sinks to 86%. No slide or wiggle under reduced motion. (2026-12-19: owner found solid orange icons and circle too loud.) Selection triggers a light haptic; it ignores text scaling.

### Buttons
Filled buttons are ink pills (50px minimum height); snackbars invert (ink on light, chalk on dark).

## Do's and Don'ts

### Do:
- **Do** take every colour, radius and space from the theme tokens (AppTokens, AppStyle); features never type a literal.
- **Do** keep each life area in its own stack and in its own pastel.
- **Do** use the app glyph set (`AppGlyph`) for tabs and areas, line idle and duotone selected; Lucide only for small utility icons. No Material or Cupertino glyphs.
- **Do** use bold tabular SF numerals under grey labels for values.
- **Do** swap animations to instant under Reduce Motion.

### Don't:
- **Don't** add BackdropFilter blur; paint blobs instead.
- **Don't** put a second dark card on a screen.
- **Don't** use Material or Cupertino glyphs, or bundle a display font.
- **Don't** use area pastels as generic accents, or coral where error red is meant.
- **Don't** return to the heavy stamped look, competition-plate colours, or a coloured raised tab.
