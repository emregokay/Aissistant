# CMS-driven pages

> Template note (delete on generation): generate this doc when `frontend.cms` is true on the `ui` profile.

A client can reorder and hide sections freely, with no straight cut and no gradient smear between tones.

## Sections

A home page is a list of sections `{ key, enabled, order, localized content, settings }`. A section renders only if enabled, with a tone entry, and passing its `HAS_CONTENT` predicate: an empty list is skipped.

- Each section receives `from`, the bottom tone of the section above, and computes its top transition and padding from it. `needsBridge(from, to)` only between a light and a deep tone; padding shortens under a bridge.
- Tone classes live in a full-string map, so the CSS generator sees them.
- A light-to-deep boundary is a rounded sheet edge drawn from the neighbour's tone. A 128 px gradient read as a grey smear.

## Copy

`copy(content, key, fallback)`: CMS value if non-empty, else a messages fallback, else `""`, which removes the element. Settings are not localized and are clamped (autoplay 4 to 20 s).

An empty CMS list or missing optional field removes its element AND the heading that introduces it, never a "no items" line or a placeholder. A page with nothing to show is a real 404.

The site classifies every link target an editor typed again when rendering, and draws a blocked one as plain text: an API check alone leaves a stored row as the only guard against an open redirect.

## Blocks

Inner CMS pages are block lists (rich text, image and text, fact sheet, steps, benefits, FAQ, gallery, video, quote, CTA): one `<section>` per block. Unknown types are skipped: an older site never breaks on a newer admin. Grids keep the last row full: 4 items = 4 columns, 2 = 2, else 3.

Adding a block: backend schema, regenerated types, a renderer case, an empty-data guard, a doc row.

## Content as data

Where the copy is not from a CMS yet, editorial copy is data validated at build, not JSX. Every record has a schema whose caps are the design decision: four columns is `items.length(4)`, and a fifth item fails CI instead of silently breaking the grid. Text has two homes split by WHO OWNS the string, not its length: `messages/*.json` hold chrome, `content/` holds editorial copy. Key parity between locales is checked.

Every inner page ends one step from conversion.

## Per-device sections

Where a client asks for a different order or other words on phones, three nullable fields per section hold it: phone visibility, phone order, a strict partial of the content. Null follows desktop; a phone order holds only when EVERY section of the page has one; shared fields are declared and refused (400).

- The site is CSS only: `order` in a flex column below `md`, `md:hidden` and `max-md:hidden`, two spans in one element, ONE `<picture>` so a device downloads its own. No JS breakpoint, no second copy, no repeated id.
- Tab order stays the DOM: `reading-flow` was measured unusable in Chromium 156.
- An e2e at 390 and 1440 counts the picture requests.

## A palette the client picks

Store only the seed `{ preset, bg, text }`, and the server derives the tokens and lifts floors: muted ≥ 4.5:1 on ground and raised ground, accent ≥ 4.5:1, graphics ≥ 3:1. Text on ground under 4.5 is refused with a 422 on the card, compared exactly and displayed truncated, so "4.50" always passes. An approved design's three light presets measured muted 3.85 to 4.01:1 and accent 2.2 to 2.9:1.

- The site writes validated tokens on `<html>` during SSR; photo areas re-pin the dark default.
- A panel preview writes custom properties on its own container, never `document.documentElement`.
- Any twin of the derivation is pinned to backend fixtures.

## Anti-patterns

- A heading over an empty list.
- A tone hard-coded per section position.
- A `Coming soon` block.
- A renderer that throws on an unknown block type.

See also: [standards/marketing-and-landing.md](standards/marketing-and-landing.md) · [standards/empty-states.md](standards/empty-states.md) · [standards/public-rendering.md](standards/public-rendering.md)
