# Accessibility

Target: **WCAG 2.2 AA** — non-negotiable. In the principle conflict order, accessibility
wins over instant feedback, aesthetics, performance, and novelty. If a design-style
treatment breaks contrast or focus visibility, the treatment loses.

## Non-negotiables

- Use Radix primitives (or the project wrapper built on them) for every interactive
  element: keyboard support, focus trap, and ARIA wiring come from the primitive, not
  hand-rolled listeners.
- Keyboard-first: every interactive element reachable and operable with Tab / Enter / Esc. A clickable table row keeps `<tr>` semantics: the primary cell holds a real link or button as the keyboard path, and a row click is a pointer shortcut. `role="button"` on a `<tr>` breaks cell navigation.
- A composite is ONE tab stop with a roving index: rail, toolbar, tree, board, heatmap. Every drag has a non-drag path (WCAG 2.5.7).
- Chrome that slides away but stays mounted is `inert`: `aria-hidden` alone leaves its links focusable. `scroll-padding` on `html` equals the fixed header and bottom bar, so a focused element is never hidden under fixed UI (WCAG 2.4.11).
- A new tab is stated twice: a visible glyph and "(opens in a new tab)" in the accessible name, with `rel="noopener noreferrer"`.
- An `aria-label` that differs from the visible text starts with that text (WCAG 2.5.3). Text in another language carries `lang`.

- Viewport zoom: `<meta name="viewport" content="width=device-width, initial-scale=1" />`.

HARD RULE: `user-scalable=no` and `maximum-scale=1` are forbidden — pinch-zoom is
required for low-vision users. iOS focus zoom is mitigated with the 16px input rule in
[standards/responsive-and-mobile.md](standards/responsive-and-mobile.md), never via viewport restriction.

- `aria-label` on every icon-only button; `role="status"` on loading regions;
  `role="alert"` on error regions; state never conveyed by color alone.
- Contrast (WCAG 2.2 AA): body text ≥ 4.5:1; large text (≥ 24px, or ≥ 18.66px bold) ≥ 3:1;
  non-text UI — input borders, meaningful icons, the focus ring — ≥ 3:1 against adjacent colours.
  This project's measured pairs: [standards/design-language.md](standards/design-language.md) §Measured contrast.

## Focus management contract

| Event | Focus goes to | Owner |
|---|---|---|
| Overlay opens (Drawer/Modal/Sheet) | First interactive element; if none, the overlay heading (`tabIndex={-1}`) | Radix + overlay wrapper |
| Overlay closes | The element that triggered it | Radix `onCloseAutoFocus` (default) |
| Route change | Page `<h1 tabIndex={-1}>` | `PageShell` |
| Form submit fails | First invalid field (`setFocus`) or error summary | Form wrapper |
| Submit pending, or fails with no field error | stays on the submit button (`loading` = `aria-disabled`, never `disabled`); the error is announced | `Button` |
| A control removes itself (row deleted, chip ×) | What the person last stood on, else what stood beside it, else the page `h1`; never `<body>` ([standards/write-safety.md](standards/write-safety.md)) | One shell observer |
| An action replaces the focused region (entering a reorder mode) | Into the new region (`tabIndex={-1}`); back to the trigger on close | The region |

```tsx
// PageShell: focus the h1 on every route change
const h1Ref = useRef<HTMLHeadingElement>(null);
const { pathname } = useLocation();
useEffect(() => { h1Ref.current?.focus({ preventScroll: false }); }, [pathname]);
return <h1 ref={h1Ref} tabIndex={-1} className="outline-none">{title}</h1>;
```

## Focus ring and skip link

The indicator is chosen by control class: [standards/state-vocabulary.md](standards/state-vocabulary.md). What follows is the mechanism.

- ONE global focus style, token-driven — components never restyle it per-instance:

```css
:focus-visible { outline: 2px solid var(--color-focus); outline-offset: 2px; }
```

HARD RULE: `outline: none` without an equivalent visible replacement is forbidden
— UNLESS the project owner has explicitly decided otherwise and that decision is
recorded in the generated `standards/accessibility.md`.

That escape hatch exists because it comes up in practice: an owner sees the ring
appear while tabbing, reads it as a stuck selection, and asks for it gone
everywhere. Before doing it, establish three things and say them once:

1. `:focus-visible` does not match a plain pointer click, but it can match a clicked
   link after any later key press: an active sidebar row stayed boxed in the ring after a
   click and an arrow-key scroll in Chrome. Reproduce the complaint before explaining it away.
2. Restyling usually satisfies the real complaint. The accent colour is the
   usual culprit: on a ring it reads as an error state. Try the ground's
   opposite (ink on light, paper on dark) before removing anything.
3. Removing it fails WCAG 2.4.7 and makes the product unusable by keyboard.

If the owner reaffirms after that, implement it fully and record it as a
DECISION with the trade-off named, so the next agent does not "fix" it back.

When a ring must never stay after a click, one hook sets `<html data-input>` to `keyboard` on
Tab and Shift+Tab and to `pointer` on pointer press, and the one global rule draws the ring in
keyboard mode only. Keyboard users keep the ring, so WCAG 2.4.7 holds. A kit that draws the ring
itself takes this upstream.
Turning the ring off means BOTH `outline: none` and a `transparent` focus-ring
token — component libraries (shadcn, Base UI) draw their rings with
`ring-*`/`border-*` utilities that an `outline` rule does not reach.

- Skip link: first focusable element in the app shell, `href="#main"`, visually hidden
  until focused; `PageShell` renders `<main id="main">`.

## Global announcer (ONE aria-live region)

HARD RULE: exactly one `aria-live="polite"` region exists, created by
`@/lib/utils/announce` — components never render their own live regions.

```tsx
// src/lib/utils/announce.ts
let region: HTMLElement | null = null;
export function announce(message: string) {
  if (!region) {
    region = document.createElement("div");
    region.setAttribute("aria-live", "polite");
    region.className = "sr-only";
    document.body.append(region);
  }
  region.textContent = ""; // clear first so repeated messages re-announce
  requestAnimationFrame(() => { region!.textContent = message; });
}
```

Callers: the toast wrapper (every toast is announced), async mutation results, table
result counts after filter/sort resolve ("42 results"), and bulk selection changes
("3 rows selected"). See [standards/notification-and-feedback.md](standards/notification-and-feedback.md).

## Table accessibility

- `<th scope="col">` on every header; `<th scope="row">` on row-header cells.
- Sortable headers carry `aria-sort="ascending" | "descending" | "none"` and are real
  `<button>`s inside the `<th>`.
- Selection checkboxes: header checkbox `aria-label="Select all rows"`, row checkbox
  `aria-label={`Select ${row.name}`}` — never unlabeled.
- Bulk action bar appearing/disappearing is announced through `announce()`.

## Form error summary

On submit failure with 2+ field errors, render an error summary box above the form:
`role="alert"`, heading "{n} fields need attention", one link per error whose
`href="#field-id"` moves focus to the field. With a single error, skip the summary and
call `setFocus` on the field. Full pattern: [standards/forms-and-validation.md](standards/forms-and-validation.md).

## Keyboard shortcut help (`?` overlay)

1. `useShortcutRegistry` singleton store; components call
   `useRegisterShortcut({ id, keys, description, group, handler })` on mount;
   auto-removed on unmount.
2. `<ShortcutHelpModal>` mounted once in the app shell listens for `?` (Shift+/) and
   renders the registry grouped by `group`.
3. The `?` listener is suppressed while focus is inside an input, textarea,
   contenteditable, or `role="combobox"` / `role="searchbox"`.

## User preference matrix

| Preference | Respected via | Effect |
|---|---|---|
| `prefers-reduced-motion` | Global CSS + `useMotionSafe` — normative home [standards/motion-system.md](standards/motion-system.md) | Transform/scale animations become opacity-only fades |
| `prefers-reduced-transparency` | Style-pack fallback (mandatory per style) | Blur/glass surfaces fall back to solid `--surface-*` |
| `prefers-contrast: more` | Token overrides in `globals.css` | Stronger `--border-color`, 3px focus outline, decorative dims removed |

HARD RULE: the reduced-motion CSS block lives ONLY in
[standards/motion-system.md](standards/motion-system.md) — never copy it into other files or components.

## Testing

- Every catalog component ([standards/widget-catalog.md](standards/widget-catalog.md)) ships a `vitest-axe`
  test: `expect(await axe(container)).toHaveNoViolations()`. A new catalog component
  without one fails review.
- Keyboard path (Tab order, Enter submit, Esc close) covered in Playwright smoke flows.

## Checklist (every feature)

- [ ] `:focus-visible` ring visible on every interactive surface.
- [ ] Focus trap in overlays; focus returns to trigger on close. The opener is kept in a ref, never read from `document.activeElement`: Safari and Firefox on a Mac do not focus a pressed button, so it reads `<body>`. A WebKit test presses Esc and asserts the trigger has focus.
- [ ] Route change focuses the `h1`; overlay open focuses first interactive/heading.
- [ ] `aria-label` on icon-only buttons; labels on all form fields.
- [ ] Async results announced through the single `announce()` util.
- [ ] Contrast AA on text and UI states; state not color-only.
- [ ] Touch targets ≥ 44×44 CSS px; pinch-zoom not blocked.
- [ ] vitest-axe passes on new/changed components.

## Anti-patterns

- `user-scalable=no` / `maximum-scale=1` in the viewport meta.
- `outline: none` (or `focus:outline-none` without `focus-visible:` replacement).
- Hand-rolled `aria-live` regions per component instead of `@/lib/utils/announce`.
- `<div onClick>` for actions — use `<button>` or the clickable-row recipe above.
- Icon-only button without `aria-label`; sortable header without `aria-sort`.
- Re-implementing dialogs/menus/tooltips instead of Radix-based catalog components.

See also: [standards/motion-system.md](standards/motion-system.md) ·
[standards/responsive-and-mobile.md](standards/responsive-and-mobile.md) ·
[standards/forms-and-validation.md](standards/forms-and-validation.md) ·
[standards/notification-and-feedback.md](standards/notification-and-feedback.md) ·
[development/testing.md](development/testing.md)
