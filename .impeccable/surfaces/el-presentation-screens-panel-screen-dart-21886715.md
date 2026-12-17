---
version: 1
slug: "el-presentation-screens-panel-screen-dart-21886715"
primary_target: "mobile/lib/features/panel/presentation/screens/panel_screen.dart"
related_targets: ["mobile/lib/app/router/app_shell.dart"]
---

# Bugün (Today) and the app shell — surface brief

Scope: the Bugün tab (`mobile/lib/features/panel/`), the tab bar, and the app-wide theme it sets
(ground, cards, type, area colours), which Görevler and Ayarlar inherit through the catalog.
Mode: Operate. Audience: the owner, morning glance, daytime marking, evening close, equally;
follows system light/dark (2026-12-17 answer). iPhone only.
Job: see the next block and mark it ok in one tap; see the week's goals as charts (plan, gym,
weight, nutrition; 2026-12-17 owner request with a finance-app gauge reference); read each life
area's load at a glance; open one area to see its items one under another and act on them.
Pinned by the user: items grouped by area, never mixed; tapping an area lists its items one
under another; not crowded. 2026-12-17: whole UI replaced by the owner's reference image
(soft pastel finance app); tab bar as in the image (white pill, icons only, selected = black
circle); each area keeps its own pastel colour.
Constraints: offline-first (local Drift store only), 44 pt targets, Dynamic Type, Reduce
Motion, Turkish copy. No BackdropFilter glass: translucency over painted blobs only.

## Direction contract

THESIS: Bugün is a calm pastel dashboard of the day. One dark card holds the next decision,
everything else floats as soft white glass over drifting colour, and areas read as tinted rows
with progress. It refuses the 2010s grouped list and the heavy "stamped" look the owner rejected.

OWN-WORLD: Warm off-white ground (#F4F2F0) with three large soft colour blobs (peach, rose,
pale blue) painted behind everything; dark: near-black ground with the same blobs dimmed.
Cards are translucent white (graphite in dark), radius 28, hairline inner edge, wide soft
shadow. Ink near-black for text and selection. Grey labels sit above bold tabular SF values.
Each area owns a pastel: iş blue, ders amber, spor coral-orange (kept apart from error red), beslenme green, kişisel lavender,
shown as an icon in a soft circle and a thin progress bar. Lucide thin icons.

STORY: The owner opens Bugün, reads the greeting and date, sees the dark Sıradaki card with
the next block's time and minutes-until, taps ok. Scans the Alanlar tiles: each area's tile
shows its badge, progress ring, count and overdue in red. Taps İş: a sheet lists its items one
under another; completes a task (undo shows inside the sheet); drags the sheet away.

FIRST VIEWPORT: Header row: grey greeting ("İyi akşamlar") over the bold date, round white "+"
button right (new task). No avatar: Bugün holds no profile, and a single owner needs none. Dark Sıradaki card: grey "Sıradaki" + area chip, relative
time chip right, 40 pt time with end time, title and project, full-width white ok pill.
Below, Hedefler (owner chose: every goal its own card, under Sıradaki): Haftalık plan gauge +
day columns; Spor ring + week dots beside Kilo value + line (tap = log today's weight);
Beslenme rings + 7-day protein columns. Then Alanlar (owner, 2026-12-18: the row list looked old): glass tiles two up, each with a
colour badge (white line glyph) and progress ring, grey name over a bold value, one line. Floating white pill tab bar, icons only, selected in a black circle.

FORM: seed: none (pinned) — the owner: "ui ı sil baştan değiştirelim. şu tarz modern bi ui
istiyorum. yaptıkların hep 8 yıl öncesinin ui ı gibi duruyor." with the attached reference image
(three finance screens: greeting header, balance card, round action buttons, budgets list with
progress bars, dark card, floating white pill nav).

FINISH: "unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance"

Signature interaction: a tile sinks under the tap and opens the area's sheet at its content's
height; the items rise in a short stagger; Reduce Motion swaps instantly.
Open decisions: targets (protein, kcal, gym days, step) use defaults until settings are editable.
