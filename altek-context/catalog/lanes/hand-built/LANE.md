# Lane: hand-built

> Template note (delete on generation): instantiated as `standards/kit-lane.md` when the project owns its component set. The base `standards/component-system.md` and `standards/widget-catalog.md` are this lane's catalog.

The project owns its components, because the product is public-facing with its own art direction, or small enough that a kit costs more than it gives, or not in the kit's language.

## When

| Choose it for | Refuse it for |
|---|---|
| Storefronts, marketing sites, service sites: anything with art direction | A back office in the kit's language with more than a handful of screens: the kit's tables, filters, forms and charts cost months to rebuild |
| A non-Turkish panel, until the kit has locale support | A second copy of what the kit already does |
| A small panel with a strict budget | |

## Rules

- **Compose, never restyle.** A screen imports primitives from one folder (`src/ui`) and writes no button, input, table, badge, drawer or chart CSS of its own. A missing primitive is added to the folder, never inlined in a page.
- **Tokens only.** Every colour, spacing step, radius, duration and shell dimension comes from one theme file.
- **The hard parts are primitives from day one:** the skeleton frame, the anchored-layer hook, the disclosure region, the delayed-loading hook. Each exists so no screen re-solves layout shift, exit animation or click-through.
- **A destructive confirm is a hook**, `useConfirm()`; `window.confirm` is forbidden.
- **One library per capability:** carousel, lightbox, toast, overlays, icons. A public site carries no toast library.
- **A token-driven SVG chart kit is allowed** for a small panel: one such panel met a 122 KB budget with no chart library, its colours read from tokens at render.
- **Name your decisions.** 3 to 5 decisions that make the look itself, plus a "what this language is not" list ([standards/design-craft.md](standards/design-craft.md)). See `catalog/looks.md` in the kit for directions that shipped.

## What the kit would have given you

Build these deliberately, or accept their absence in writing: keyboard paths on composites, a focus contract by control class, the iOS zoom floor, chart motion control, money and phone fields, a date field with its traps handled ([standards/field-behaviours.md](standards/field-behaviours.md)).

## Anti-patterns

- A bought theme adopted with no audit: demo hosts, a second CSS framework, unused vendor files, a form posting to a third party.
- Four competing card recipes in one repo.
- Radix and a custom dropdown side by side.

See also: [standards/component-system.md](standards/component-system.md) · [standards/widget-catalog.md](standards/widget-catalog.md) · [standards/design-craft.md](standards/design-craft.md)
