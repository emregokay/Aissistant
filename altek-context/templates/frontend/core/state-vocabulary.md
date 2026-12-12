# State vocabulary

A screen speaks through a small set of visual signals. Each signal means one thing. The same complaint, "this looks selected", arrived five times about
five different controls; the shape of the signal was the problem, not its tone.

| Signal | Means | Looks like | Never |
|---|---|---|---|
| **Fill or tint** | Selected, current | `--brand-soft` ground; `aria-selected` / `aria-current` | On an open row, a picked-up card, an open menu trigger, a duplicate-marked chip |
| **Leading hairline** | Open | 2 px `--brand` line on the leading edge, rotated chevron | Fill, frame, outline or ring |
| **Focus indicator** | Keyboard is here | Chosen by control class (below) | A shape selection is also drawn in |
| **Elevation** | Lifted | One step of shadow on a picked-up card | A way to mark selection |
| **Absent** | You may not do this | Control not rendered | Disabled with no reason |
| **Disabled with a reason** | Not now, because of this record's state | Muted control + visible reason | A tooltip as the only reason (touch has no hover) |

HARD RULE: in a product with real selection, a fill means selected and nothing else may wear it. In a list with checkboxes, "I opened this" against "this is selected" otherwise becomes a data-entry error: the bulk action hits the wrong rows.

Dimming the tint does not fix it: the signal is the presence of fill. Hover and open differ in two directions: hover is fill plus a stronger border line; open is no fill plus the brand line. A real selection inside a grid (a heatmap cell, a calendar day) uses `aria-selected` and may fill. Pin it with a source fence ([development/browser-proof.md](development/browser-proof.md)).

## Focus indicator, by control class

One contract in the base layer, split by class, never per component.

| Class | Indicator | Why |
|---|---|---|
| Button, link, tab, option, checkbox, radio | A 2 px opaque ring, drawn as an `outline` two pixels off the control | A low-alpha halo read 1.28:1 on white, and as a `box-shadow` it lost to every shadow utility |
| `input`, `textarea`, `[contenteditable]` | INSIDE the box: `inset 0 0 0 1px var(--brand)` plus a brand border colour; no outward ring | A ring around the panel's widest control read as a selected block |
| Row-shaped (list, tree and table rows, quote blocks) | 2 px brand underline inside the bottom edge plus the row surface, opted in by class at the call site | A ring the width of a row is the shape selection is drawn in |
| Small square (segment, palette cell, thumbnail) | The ring | No conflict at this size |
| Overlay PANEL | None: it takes programmatic focus to anchor the trap | A brand edge down a 480 px drawer |
| Tab | Drawn around the label, inside its padding | An outside ring is clipped by the scroll strip |

- `:focus-visible` only. The ring is an `outline`, never a `box-shadow`: a shadow in the base layer loses to every `shadow-*` utility. A KPI card shipped with no keyboard indicator that way, and one kit's catalogue measured 402 of 3,169 focusable elements with none.
- A control with its own treatment writes `outline-color: transparent` beside it, never `outline: none`: forced-colours mode paints the transparent outline and drops a shadow.
- The indicator reaches 3:1 on every ground it lands on ([standards/accessibility.md](standards/accessibility.md)). A low-alpha ring cannot: it is a tint, never an indicator.
- A hard outline in the fill's own colour was once read as selection. On a light theme the ring is a step lighter than the fill, stands off the control and shows only for a keyboard. If that report comes back, tune the ring's colour; never lower its alpha or go back to a shadow.
- An overlay's focus lands on the panel, not on Close: a ring on the exit the moment it opens points at the door.
- Declare cursors once in the base layer: `pointer` for buttons, `summary`, `label[for]` and interactive roles (Tailwind 4 Preflight dropped it), `not-allowed` for disabled.

## Permission against state

| Blocked by | Render | Reason text |
|---|---|---|
| Permission | Not rendered | None: the action does not exist for this person |
| Record state (already posted, withdrawn) | Disabled | Visible, in words |
| Temporary condition (saving, scanning) | Locked, `aria-busy` | Status line |

A pending switch uses `aria-busy` plus a click guard, never `disabled`: disabling pulls focus away.

## Words that carry state

- Unread is a word too: a visually hidden "Unread:" before the title, with the dot decorative.
- Status is text plus colour plus icon. A bare coloured dot is not a status.
- An unmapped enum prints raw and sticks out. It never becomes an empty cell.

## Anti-patterns

- `aria-expanded` row with a tinted background.
- `:hover` as the only way to tell a row is interactive.
- A disabled control whose reason lives in `title`.
- One global `outline` for every control.

See also: [standards/accessibility.md](standards/accessibility.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md)
