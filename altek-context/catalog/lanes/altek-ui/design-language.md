# Design Language: {{PROJECT_NAME}}

> Template note (delete on generation): instantiated as `standards/design-language.md` on this lane, in place of a style pack. `{{UI_KIT_PACKAGE}}` is the language; this doc records this project's seed, its decisions on top, and the contrast measured from the pinned kit. `tool/measure-contrast.py <tokens.css> --members`, then `--seed <hex>`, print the two tables, from the pinned tag's file (`git show <tag>:src/styles/tokens.css`), never a working tree. Without Python, compute the same WCAG ratios by hand. Every comment below ends as concrete text.

**The kit's own language, on this project's brand.** Someone who opens this panel beside the `{{UI_KIT_PACKAGE}}` catalogue sees one family. No catalog style pack is instantiated over the kit. Theme mode **{{THEME_MODE}}**, light the default, dark through `data-theme`, owned by the kit's `ThemeProvider`. Mechanics: [standards/design-tokens.md](standards/design-tokens.md); the kit contract: [standards/ui-kit-consumption.md](standards/ui-kit-consumption.md), [standards/kit-lane.md](standards/kit-lane.md).

<!-- GENERATOR: one sentence on the feel, from the chosen look; with no look, delete this comment. -->

## Brand

Seed `{{BRAND_COLOR}}`.

<!-- GENERATOR: where the seed comes from (the kit's own, the customer's) and what a tenant may change, in one or two sentences. -->

A new seed goes through the kit's helper and a contrast test, one change: [standards/kit-lane.md](standards/kit-lane.md) §Brand.

<!-- GENERATOR: brand members, from tool/measure-contrast.py --members. A project on its own seed lists the nine derived members it stores. -->

`computed` means the browser computes the value (`color-mix()`, `color()`, `oklch()`): the kit holds it by its own tests. The kit re-maps every tier-2 token in dark. Words in the brand colour, ghost buttons included, are `--brand-ink`: `text-brand` paints it at least 4.5:1 on `--surface`, `--bg-app`, `--surface-2`, `--brand-soft` and the light theme's icon tile `--brand-tint`; the dark tile carries a glyph only, at least 3:1.

## What makes this look

The axes stand as [standards/kit-design-values.md](standards/kit-design-values.md) states them: surfaces, type, density, motion, charts, themes. This section holds the look's decisions and what this project decided on top of them.

<!-- GENERATOR: 3 to 5 decisions as a `| Decision | Value |` table, from the chosen look's table in the kit's looks catalogue when there is one; or the line "No decision beyond the kit's." -->

## What this language is not

- No gradient, no blur, no glass, no decorative brand block on chrome.
- Brand only where [standards/kit-design-values.md](standards/kit-design-values.md) §Colour rule allows it. "Make it feel more branded" is refused.
- No CSS override of a kit component: a visual need is a prop, a slot or a token ([standards/kit-lane.md](standards/kit-lane.md)).
- A public or art-directed surface leaves this lane.
- No hover on new components: `:focus-visible`, `:active`, `aria-selected`, `aria-current` carry the states ([standards/kit-lane.md](standards/kit-lane.md)).
<!-- GENERATOR: what else this project refuses, as bullets; with nothing to add, delete this comment. -->

## Measured contrast

Computed from `{{UI_KIT_PACKAGE}}` {{UI_KIT_VERSION}} `src/styles/tokens.css`, sRGB relative luminance, on {{GENERATED_DATE}}. The worst ground of each row is what counts.

<!-- GENERATOR: measured contrast, from tool/measure-contrast.py --seed. A FAIL row is fixed, or goes to MAINTENANCE_NOTES.md §Open drift; it is never deleted. -->

Re-measure on every kit upgrade: these values are this version's.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/kit-design-values.md](standards/kit-design-values.md) · [standards/kit-lane.md](standards/kit-lane.md) · [standards/accessibility.md](standards/accessibility.md)
