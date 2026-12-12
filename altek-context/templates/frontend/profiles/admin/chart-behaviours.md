# Chart behaviours

[standards/dashboard-and-charts.md](standards/dashboard-and-charts.md) is the contract. These rules came from measured failures: 562 overlap findings in one chart pack at 375, 768 and 1440 in two themes dropped to 0 once nothing was written on top of anything.

## The frame

- State is the caller's: there is no `query` prop. Loading is a skeleton at the REAL height; a spinner in a 240 px box is the 240 px jump.
- The caller decides what "empty" means.
- `summary` (one sentence) is mandatory in practice. The plot is `role="img"`; give a text equivalent OR a hidden table, never both. The hidden table is an `sr-only` DIV around a plain `<table>`: a table ignores `width: 1px`.
- A period with no data draws ONE empty state, not five "no data" frames.

## Motion

One entrance only (`--duration-slow`), then values swap instantly. A library's default animation (Recharts: 1500 ms `ease`, re-run on every data change) is overridden through ONE hook that spells out all four animation props. Labels draw only after the series ends, and a timer that flipped first left every figure undrawn. Sparklines inside dense grids opt out: twelve growing at once reads as the page loading. Stagger 26 ms per mark, capped at 220 ms.

## Fit

Nothing in a chart scrolls sideways.

| Case | Rule |
|---|---|
| Value axis | Width `auto` with a tick formatter, unit in the title: a fixed 60 px cut "12,5 bin TL" |
| Line and area | Fit their box with labels thinned: `preserveStartEnd`, min tick gap 8 |
| Bar chart too narrow | LIES DOWN when the box is narrower than categories × band (band min 3.5 rem, row 2 rem, + 0.75 rem per bar past two), figures at bar ends in short form |
| Grouped bars | Band = max(label width, series × min bar + gap), so 12 months × 2 series fit about 670 px; otherwise an edge fade, never a hidden half |
| Titles | Wrap to 2 lines |
| Legend | Natural height, never inside a fixed-height scroller: 3.5 of 6 rows were cut in a fixed box |

## Donut

No floating tooltip. The slice being read (pointer, tap, or arrow keys; the ring is one tab stop; Home and End; Esc gives the total back; the hole is a polite live region) is written in the hole. The total steps down to fit the measured hole, then the compact form with the exact total under the legend; the full value is in the accessible name. A 15-character amount overflowed a 90 px hole.

## Colour

- Chart fills are their own tokens, not darkened text status colours: chart tones tied to text colours read muddy.
- Series cap 6, tail into "Other" in the data layer. No grey in a categorical series. Fixed order.
- Meaning-bearing fills have their own tone tokens. Text drawn on a series fill takes the theme's on-series colour, never a literal.
- Validate in both themes and hold it with a test: adjacent colour-blind ΔE ≥ 16.8, all pairs of the first three ≥ 9.0, normal vision ≥ 21.5, every series ≥ 3:1 on the card. Two similar hues in a legend make a chart unreadable for about 8 % of men.
- A series is also told apart by legend and label.
- Define dark values in the dark block: a token set only in `:root` stays light.

## Report tabs

Filter → one-sentence lead and scope line → cards → focal chart full width → details → table.

## KPI row

Four cards at most per group. A card hidden by permission closes ranks: never a gap, never "0". The skeleton count equals what the user will get. The column count picks the option leaving the fewest empty slots in the last row: nine cards 3+3+3, not 4+4+1.

## Anti-patterns

- Animation props left at the library's default.
- A chart inside a horizontally scrolling box.
- A tooltip as the only way to read a donut.
- A gradient fill on a data series.

See also: [standards/dashboard-and-charts.md](standards/dashboard-and-charts.md) · [standards/honest-data.md](standards/honest-data.md)
