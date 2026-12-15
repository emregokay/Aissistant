---
version: 1
slug: "el-presentation-screens-panel-screen-dart-21886715"
primary_target: "mobile/lib/features/panel/presentation/screens/panel_screen.dart"
related_targets: []
---

# Bugün (Today) — surface brief

Scope: the Bugün tab of the iPhone app (`mobile/lib/features/panel/`), plus the app-wide theme
it establishes (palette, numerals). Mode: Operate. Audience: the owner, morning glance, daytime
marking, evening close, equally; follows system light/dark.
Job: see the next block and mark it ok in one tap; read each life area's load at a glance; open
one area's stack to see and act on its cards one under another.
Pinned by the user: cards grouped by area, each area its own stack, never mixed; tapping a stack
lays its cards out one under another. Not crowded.
Constraints: offline-first (local Drift store only), iOS HIG (native tab bar, 44 pt targets,
Dynamic Type, Reduce Motion), Turkish copy.

## Direction contract

THESIS: Bugün is the day loaded like a barbell. Each life area owns a competition-plate colour
and its own stack of cards, and the tucked cards show as plate edges, so the area's load reads
before it opens. It refuses the category default: a grey inset list of counts with one accent.

OWN-WORLD: IWF plate colours as area codes only: iş blue, ders yellow, spor red, beslenme green,
kişisel chalk. Rubber-black ground in dark, cool chalk-concrete in light; graphite or white
cards, generous radius. Stamped, heavy tabular SF numerals for times and counts (owner declined
bundling Archivo, 2026-12-16); SF for words. Interactive tint is monochrome ink/chalk; colour never decorates.
Collapsed stacks show plate-edge slivers in the area colour, narrower step by step.

STORY: The owner opens Bugün, sees the next block and how many minutes remain, taps ok. Scans
the area stacks: counts, the top item, overdue in coral. Taps İş: its cards fan out one under
another while the other stacks recede; completes a task from its card; taps again to close.

FIRST VIEWPORT: Large title "Bugün" with the date beneath. A full-width Sıradaki block filled in
its area colour: 58 pt time, minutes-until line, title, area·project line, round ok button top
right. Below, one stack per area (İş, Ders, Spor, Beslenme, then Kişisel when it has items):
area dot and label left, big count right, the top item row, plate-edge slivers. Native tab bar.

FORM: grounded candidate 5 of the first hand ("Ağırlık plakaları"), kept by the user through the
re-roll and refined by their steer to one stack per area; seed:d63888a6670f8a1d.

FINISH: "unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance"

Signature interaction: tapping a stack expands it in place (cards slide down into a column,
siblings dim to 45%); one stack open at a time; Reduce Motion swaps instantly.
Open decisions: targets (protein, kcal, gym days, step) use defaults until settings are editable.
