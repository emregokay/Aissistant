# Disclosure and exit

Anything that opens in place, and anything that must stay mounted while it animates out. Five surfaces re-implemented this and disagreed on hover, on whether an open
row looks selected, on chevron direction and duration; three had no animation at all. One primitive replaces them.

## The region primitive

Everything that opens in place (audit-row diff, table detail row, sidebar group, collapsing notice, calendar day panel, upload strip) uses ONE region. It animates
`grid-template-rows: 0fr → 1fr`, the single sanctioned height animation: no JS measurement, no `scrollHeight`.

| Box | Carries |
|---|---|
| 1. Region | The grid; `inert` when closed, never `hidden` |
| 2. Bare collapsing child | `min-height: 0`, `min-inline-size: 0`; NO padding, border, margin or flex gap |
| 3. Panel | Padding and the header/body rule |

HARD RULE: the collapsing child has no padding, border or margin. A padded child (12 + 4 px + a 1 px border) left a 17 px dead strip when closed and popped 17 px open.

| Motion | Value |
|---|---|
| Open | 340 ms |
| Close | 260 ms |
| Easing | `--ease-out` |
| Reduced motion | Instant growth, opacity only |

Slower than overlays, on purpose: a disclosure grows under the cursor and displaces the rows below. Closing is faster than opening. Chevron direction, rotation and clock come from one shared class.

The primitive is controlled: it does not own open state. Exceptions must be structural and keep only the shared chevron animating: a pivot group whose real `<tr>` children share the column grid; a flat virtualised tree whose rows are the keyboard sequence.

## Hold, then drop

Anything that must stay mounted while it animates out is gated by a hook exposing TWO facts:

| Fact | Means |
|---|---|
| `mounted` | Open, plus the exit duration after closing |
| `expanded` | The `open` prop |

- `{open && <Panel/>}` is forbidden for in-place panels, exactly like `{open && <Modal/>}`.
- Folded panels left mounted also keep fetching and polling, so the mount gate is a request gate too.
- The opening panel is committed CLOSED first, layout forced, then flipped open in the same frame.
- The closing set is computed DURING render, never in an effect.
- The wait reads the duration token times the motion dial at the moment of closing, never a literal. `0` (no tokens, CSS off in a test) drops immediately.

HARD RULE: any JS parsing a CSS duration token accepts BOTH `s` and `ms`. The production minifier rewrites `260ms` to `.26s`, so an `ms`-only parser returned 0 in every built bundle and never in dev; every collapse became fade-then-vanish for weeks. One shared parser, no private copies.

Review animation against a PRODUCTION build.

## A surface opened by data

Upload chips, a selection footer, a progress band: these are disclosures too.

- Hold the last non-empty value in a ref while closing. Never animate a blank panel shut, never print "0 selected" during the collapse.
- Keep its `aria-live` region mounted permanently: a live region that mounts carrying its first message is announced by nobody.
- It never pushes controls. A progress band mounting inside a fixed bottom bar pushed the bar's buttons up from under the pointer that had just pressed one.

## The review dial

Every duration is `calc(var(--duration-x) * var(--motion-character))`. A "slow motion" switch sets the dial to 4 on the ROOT (overlays portal to `body`). At full speed a crushed transition cannot be told from a correct one. A duration that skips the dial ignores the switch, and a source fence catches it.

## Anti-patterns

- `max-height` animation; a measured `scrollHeight`.
- `padding` on the collapsing child.
- `parseInt(duration)`.
- A disclosure that opens with a fill ([standards/state-vocabulary.md](standards/state-vocabulary.md)).
- A live region created at the moment of its first message.

See also: [standards/motion-system.md](standards/motion-system.md) · [standards/state-vocabulary.md](standards/state-vocabulary.md) · [development/browser-proof.md](development/browser-proof.md)
