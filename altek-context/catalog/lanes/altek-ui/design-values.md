# Kit design values

> Template note (delete on generation): instantiated as `standards/kit-design-values.md`. The house language, an instance of `enterprise-clean`. A product re-seeds the brand; components never branch on any of this.

| Axis | Value |
|---|---|
| Tiers | 1 raw ramps (9 families × 11 steps); 2 semantic (brand × 12 members, bg, surface, border, fg, shell, status base, `-bg`, `-fg`, `-on-dark`, chart, heat 0..4); 3 `@theme` utilities. Components read tier 2 only |
| Surfaces | `--bg-app` < `--surface` < `--surface-2` < `--surface-3` < overlay. The shell is dark navy in both themes. Three border tiers: `--border` object edge, `--border-subtle` line inside an object, `--border-strong` emphasis. A 2 px border means an error state only |
| Elevation | `--shadow-1` card, `-2` sticky and dropdown, `-3` modal and drawer only. No stacking, no blur, no gradient |
| Radius | xs 4 (kbd), sm 6 (button, badge, chip), md 10 (input, select), lg 14 (card, panel), xl 16 (modal, drawer) |
| Type | Inter for display and body, tracking −0.01em; JetBrains Mono for columns and identifiers; `--type-figure` = the body face with `tabular-nums` for lone figures. Scale 11, 12, 13, 14, 16, 20, 24, 28, 34; base 14; `th` 11 / 600 uppercase +0.04em; `td` 13; KPI figure up to 28. Weights through `--fw-*`: an undefined token silently falls to the browser default |
| Density | Row 40, comfortable 48. Controls 32, 36, 44 touch. Touch targets 44, grab 24 on fine pointers, 8 px between adjacent destructive and primary. Under `pointer: coarse` `--touch-floor`, both control heights and `--row-h` are 44, and a checkbox box 24; a fine pointer stays as written. Content max 1440, gutter 24, block gap 24, grid 12 columns with 16 gap |
| Colour rule | Brand only on primary action, focus, active nav, selected, and as a tint on icon tiles (`--brand-tint`). `--brand` is a fill; words in the brand colour are `--brand-ink`, ≥ 4.5:1 on `--surface`, `--bg-app`, `--surface-2`, `--brand-soft` and the light theme's tile; the dark tile carries a glyph only, ≥ 3:1. Status colours never decorative. Text on a filled surface uses `-fg`; warning text on a neutral surface uses `--warning-ink`, and plain `--warning`, 4.71:1 at worst, stays for text on `--warning-bg`, borders, bars and icons |
| Focus | `:focus-visible` is a 2 px opaque `--brand-ring` outline, 2 px off the control, ≥ 3:1 on every ground: `#0788A5` reads 4.14 on `--surface`, 3.77 on `--bg-app`, 3.38 on `--surface-2` and 3.65 on the shell. Text entry and rows state focus inside themselves, an inset `--brand` line and a 2 px underline, and write `outline-color: transparent`. A scroll box that is its own stop draws the ring inside itself (`[data-scroll-stop]`, offset −2 px): its parent is as often as not a rounded card that clips. The classes: [standards/state-vocabulary.md](standards/state-vocabulary.md) §Focus indicator |
| Life | Comes from the chart palette, icon tiles and badge grounds, never brand on surfaces |
| Motion | Informational, CSS only, no animation library. 100, 150, 200, 320, 600 ms, shimmer 1600. Overlay 140 and 110; disclosure 340 and 260. One dial `--motion-character`. No `linear`. Reduced motion 0.01 ms |
| Charts | 6 categorical plus a tone set, tuned to 3:1 as marks; series cap 6 and "Other"; one shared tooltip; axes size themselves; gaps never zeros; entrance once; summary plus hidden table. A project with a brand far from the kit's re-declares series and heat ramp, and validates them |
| Themes | Light default, dark through `data-theme`, owned by ThemeProvider. Every tier-2 token is re-mapped; a token existing in one theme only is a defect |

## Trade-offs recorded by shipped products

| Product kind | Choice on the kit |
|---|---|
| Dense business panel | Light default; kit teal or the customer's seed; Inter and JetBrains Mono |
| Operations console | Dark default seeded once in the first-paint file; the company's orange through measured members; one variable sans; one bounded aurora zone |
| Client back office beside a branded site | The kit's colours, with the client's logo in `brandMark` only: a sanctioned option |

See also: [standards/kit-lane.md](standards/kit-lane.md) · [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-language.md](standards/design-language.md)
