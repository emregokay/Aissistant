# Design source map

> Template note (delete on generation): generate this doc when `frontend.design_export` is true.

The site is built from a client-approved design export (Figma Make, a prototype repo).

An export carried 20 elements the brief had removed, 2.25:1 placeholders, 9 px text, blur layers, a 2.7 s preloader and a title overlapping at 1440. Later client changes landed as rows here instead of drift.

HARD RULE: port, never paste. Every export file is rewritten server-first with tokens and the project's primitives, and passes `verify`. Look, spacing and copy structure stay; the export's mock data never ships.

The brief, or the decision log that replaces it, wins on scope; the export wins on look. A new disagreement is a row in the same task.

An approved export outranks a kit rule only as a named row here: the rule, the export's element, and the measure that shows the result holds (contrast, INP, frames). A rule that asks for confirmation by name still asks.

## What this doc holds

| Section | Rows |
|---|---|
| Export file → target | Every file, with its port changes |
| Removals | Export path and line, with the brief's reason |
| Brief versus export | Each delta, and which side won |
| Improvements that keep the look | What changed, measured: contrast, size, target |
| Port hazards | Refs read during render, `window` read in `useState`, `document.title` effects |

## Measure the export like anything else

- Contrast is measured on the export's own colours before the first port; a failing value gets a row and a fix that keeps the look.
- Reference renders of the export at the project's widths, with a measured diff against the port, stop a slow drift from the approved look.
- A motion or effect the export has is a question to confirm, not a decision ([standards/performance-budgets.md](standards/performance-budgets.md) §Interaction effects).

## Anti-patterns

- Copying a component from the export because "it already works".
- A client change applied to code with no row.
- A mock image URL surviving into a shipped page.

See also: [standards/design-craft.md](standards/design-craft.md) · [standards/marketing-and-landing.md](standards/marketing-and-landing.md)
