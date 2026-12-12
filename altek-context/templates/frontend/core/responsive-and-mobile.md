# Responsive and mobile

Every client surface must work on phones and tablets (Safari iOS, Chrome Android),
not only desktop — including admin screens used in the field.

## Viewport and document

```html
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover" />
```

Pinch-zoom must never be blocked — normative rule in
[standards/accessibility.md](standards/accessibility.md). No fixed desktop widths on
root containers; use `max-width` + fluid width.

## Breakpoints

Declared once in `@theme` ([standards/design-tokens.md](standards/design-tokens.md));
JS reads the same values — never a second hardcoded threshold.

| Token | Value | Tier |
|---|---|---|
| `--breakpoint-xs` | 480px | Compact phone |
| `--breakpoint-md` | 768px | Phone / small tablet — the "mobile" switch |
| `--breakpoint-lg` | 1024px | Tablet → desktop |

## Container queries (widget-level responsiveness)

Viewport breakpoints size the **page layout**; components inside a resizable region
(cards in a grid, drawer content, dashboard tiles) adapt to their **container** with
Tailwind v4 native container queries:

```tsx
<div className="@container">
  <div className="grid grid-cols-1 @md:grid-cols-2 @2xl:grid-cols-4 gap-4">
    {kpis.map((k) => <KpiTile key={k.id} {...k} />)}
  </div>
</div>
```

Rule of thumb: `components/{data,charts}/` respond to containers; `app/` and page
shells respond to the viewport. A KpiTile must look right at 280px wide anywhere.

## Viewport units

HARD RULE: `100vh` is forbidden — Safari's collapsing address bar breaks it. Use
`dvh` for full-height shells (`min-h-dvh`) and `svh` for overlay caps.

- Bottom sheets and mobile overlays: `max-h-[85svh]`.
- Sticky bottom bars: position against `dvh`, pad with safe-area (below).

## Touch and interaction

- Minimum tap target 44×44 CSS px; increase padding on buttons and list rows on
  touch, and widen gaps between adjacent destructive/primary actions.
- No hover-only UI for critical actions — provide visible controls or tap/long-press
  on touch devices.

## Overlays: the mobile fallback contract

| Desktop surface | Below 768px | Default |
|---|---|---|
| `Drawer` (side panel) | Bottom sheet, `max-h-[85svh]`, drag handle | `mobileBehavior="sheet"` |
| `Modal` (form/content) | Fullscreen sheet | `responsive` = true |
| `ConfirmDialog` (short confirm) | Stays a centered dialog | opts out via `responsive={false}` |

Sheet gesture physics (drag-to-dismiss thresholds, velocity, snap points) are defined
in [standards/motion-system.md](standards/motion-system.md) — do not re-tune per
surface. Close affordances must remain touch-sized (≥44px).

## Capability, not width

Effects that need a mouse gate on `(hover: hover) and (pointer: fine)` (a `can-hover:` variant), never on width: an iPad in landscape is 1024 px wide with no mouse. `:hover` latches after a tap, so the row just opened stays highlighted behind the drawer. No control exists only on hover: draw it always, quiet, and step it up with `:focus-within`. Mouse-drag handlers check `event.pointerType === "mouse"`. Copy that depends on the input switches with the same variant.

## Containers

A board or grid that scrolls horizontally does it inside its own container; the `min-inline-size: 0` chain up the flex and grid ancestors is what stops the PAGE scrolling sideways. Grids inside resizable regions use `auto-fill` with a minimum tile width, not a viewport breakpoint. A notice whose action must drop below the text uses `flex-wrap`, not a container query. Mirror the breakpoint in CSS, not JS. Check widths per [development/browser-proof.md](development/browser-proof.md).

## Tables and wide data

Wrap wide tables in an `overflow-x: auto` container — never shrink text below
readable size, never let the page itself scroll horizontally. Dense admin tables on
phones: column priority (hide low-priority columns below 768px) or card-per-row.

## Forms and typography

- Single-column forms on phones; labels above fields.
- iOS Safari auto-zooms any focusable field with `font-size < 16px` and never zooms back. Measured: an iPad in landscape had 132 of 139 fields under 16 px. Key the floor on `pointer: coarse`, not a width; write it UNLAYERED, after every `@layer` (inside a layer Tailwind's text utilities outrank it); `!important` because component stylesheets are more specific; `max()` so a larger field stays:

```css
@media (pointer: coarse) {
  input:not([type="checkbox"]):not([type="radio"]):not([type="range"]):not([type="color"]):not([type="file"]):not([type="button"]):not([type="submit"]):not([type="reset"]):not([type="image"]),
  select, textarea, [contenteditable]:not([contenteditable="false"]) {
    font-size: max(16px, var(--field-font-size, 0px)) !important;
  }
}
```

A button-trigger combobox opens no keyboard and needs nothing. A test fences the rule and its position outside any `@layer`: it failed silently twice, invisibly on a desktop. Dense surfaces keep a 14 px base; the 16 px floor applies to focusable fields on coarse pointers.

Custom button-trigger comboboxes must carry `role="combobox"` / `role="searchbox"` /
`data-slot="combobox-trigger"` so this rule catches them. Desktop type scale is
unaffected — the override applies below 768px only.

## Safe areas (notch / home indicator)

Fixed bottom bars, FABs, and full-bleed layouts pad with `env(safe-area-inset-*)`,
combined with `viewport-fit=cover` in the meta tag above.

## PWA / installability

If {{PROJECT_NAME}} needs install-to-home-screen: web app manifest (name, 192/512
icons, `display: "standalone"`, `theme_color` from tokens) + iOS `apple-touch-icon`.
Offline is a separate decision — never add a service worker "for free"; stale-cache
bugs violate the Honest principle.

## Testing

Verify primary flows at **375px** and **414px** widths minimum plus one tablet width;
check landscape where the product is used in the field; confirm the iOS focus-zoom
rule on a real device or Safari device toolbar.

## Anti-patterns

- `100vh` anywhere (grep it) — use `dvh`/`svh`.
- `window.innerWidth` compares against a literal (`<= 768`) instead of the breakpoint token.
- Media queries used to resize a widget that lives in a resizable container.
- Blocking pinch-zoom to "fix" iOS focus zoom.
- Hover-revealed row actions with no touch alternative.

See also: [standards/accessibility.md](standards/accessibility.md) ·
[standards/motion-system.md](standards/motion-system.md) ·
[standards/design-tokens.md](standards/design-tokens.md) ·
[standards/widget-catalog.md](standards/widget-catalog.md)
