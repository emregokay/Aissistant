# UI kit consumption — `{{UI_KIT_PACKAGE}}`

> Template note (delete on generation): emitted only when `frontend.ui_kit` is set — see
> this template's `MANIFEST.md`.

This project does not own its component catalog: it consumes `{{UI_KIT_PACKAGE}}`
(pinned `{{UI_KIT_VERSION}}`). The kit's catalog IS the catalog of
[standards/component-system.md](standards/component-system.md); its `tokens.css` and style
pack are the existing design language, and
[standards/design-language.md](standards/design-language.md) records the kit's token names
with this project's values.

## Pinning

HARD RULE: the dependency is pinned to a git tag or an exact version — never a branch. A
branch means the kit's next commit changes this project unannounced.

## Mandatory consumer steps (source-shipping kits)

A kit that ships TypeScript source instead of a build has four steps; skipping one fails
in the browser only, never in typecheck, lint, test or build.

| # | Step | Failure when skipped |
|---|---|---|
| 1 | `vite.config.ts`: `optimizeDeps.exclude: ["{{UI_KIT_PACKAGE}}"]` AND `optimizeDeps.include` derived from the kit's `package.json` dependencies | cold dev-server start: re-bundling loops ("Outdated Optimize Dep" 504s) or a kit dependency served raw and crashing the page |
| 2 | CSS entry: `@import "{{UI_KIT_PACKAGE}}/styles/tokens.css";` followed by `@source "../";` | every utility class in this project's `src/**` missing — pages render unstyled |
| 3 | `ThemeProvider` once at the root | wrong palette: the kit's tokens read `data-theme` on the document element, which only the provider writes |
| 4 | Deep imports by namespace (`components/…`, `models/…`, `lib/…`, `hooks/…`, `styles/…`) | module not found — the namespace is the resolution mechanism, not a naming convention |

## Cascade and brand

- The pack follows the kit: do not instantiate a catalog style pack over a kit with its own language. The kit's radii, elevation, surfaces, weights and motion dial stay the kit's. This project's `src/styles/style-pack.css`, imported AFTER the kit tokens, sets ONLY the type stack, the `--sp-*` extras and one bounded zone; a test fails when a kit slot is written back. Acceptance is a look: open the product beside the kit's catalogue and see one family.
- Brand is one seed: the members (`--brand`, `--brand-fg`, `--brand-ink`, `--brand-hover`, `--brand-soft`, `--brand-tint`, `--brand-ring`, `--brand-ring-soft`, `--brand-on-dark`) are derived from `{{BRAND_COLOR}}` with the kit's helper, written once in this project's CSS entry for light and dark. Run the floors in a test over the files that ship: label on fill ≥ 4.5, words in the brand colour (`--brand-ink`) on each ground ≥ 4.5 and on the light icon tile (`--brand-tint`) ≥ 4.5, a glyph on the dark tile ≥ 3, ring ≥ 3 on every ground. A derived member that misses is hand-tuned, only that member, only as far as the floor needs. The defect is an UNMEASURED member, not a hand-tuned one.
- The kit's motion and hover rules win: a CSS-only kit means no animation library here.
- HARD RULE: no CSS override of a kit component. Kit styles arrive from component modules,
  so the bundler decides the final order — an override that holds in dev can silently lose
  in production. A visual need is a slot value, a prop, or an upstream change.

## The surface file — `reference/ui-kit-surface.md`

`npm run kit:surface` reads the INSTALLED package and writes the component list with import
paths and props; `--check` fails CI when the file is stale. It exists because "the kit does
not allow X" has been claimed about props that existed — the most expensive kind of wrong,
since work gets planned on it.

HARD RULE: a capability is reported as missing only after reading the surface file. A prop
the kit lacks is proposed upstream; the kit is never patched or forked locally.

The surface file marks optional props whose absence removes UI (`onCreate`, `onRetry`, `error`, `href`): the component's checklist lists them, and the browser pass clicks each resulting control. Variants declared through a class-map helper may not appear in it: read the component's source before claiming a gap.

## Project-local components

What the kit lacks lives in `src/components/local/`, gets a catalog row in [standards/component-system.md](standards/component-system.md) and a link to the upstream proposal.

Keep one table: `Gap (kit vX, read from source) | local bridge | delete when`. On every bump re-read each row with `git diff vOLD vNEW` of the components it names, and delete the bridges that closed in the same task. A bridge composes: it never copies or restyles, and carries its `delete when` in a header comment. Each slice that finds a gap writes a dated request document; requests are numbered in value order.

## Upgrade ritual

1. Bump the tag in `package.json`; `npm install`.
2. Check the lockfile: the entry's `resolved` must show a NEW commit. After a history rewrite
   `npm install` prints "up to date" and installs nothing — remove the package folder and
   install again.
3. Stop the dev server; `rm -rf node_modules/.vite`; start it. A running server keeps serving
   the previous version's transform: a renamed prop crashes or is silently ignored while every
   gate stays green.
4. Cold-open the page that uses the kit's heaviest dependency (charts). Confirm the page is styled and the new prop is honoured: a dev server that failed to bind leaves the OLD instance answering. Re-run measured contrast tables. One session upgrades while others are idle.
5. `npm run kit:surface`; update the stack row in [PROJECT_MAP.md](PROJECT_MAP.md) and the
   values in [standards/design-language.md](standards/design-language.md).

## Types across the boundary

The kit declares structural MINIMUMS for what its shell needs (session display fields,
permission predicates); this project's richer types satisfy them by structure. The kit never
imports an application type, and the application never casts to a kit type.

## Anti-patterns

- A branch in `package.json`; `optimizeDeps.exclude` without the matching `include`.
- `class="dark"` or `data-theme` written by hand; a second `ThemeProvider`.
- `!important` or a component-class selector aimed at a kit component.
- Copying a kit component into the project "to fix one thing".
- Claiming a missing prop without the surface file; a surface file edited by hand.

See also: [standards/component-system.md](standards/component-system.md) ·
[standards/design-tokens.md](standards/design-tokens.md) ·
[standards/design-language.md](standards/design-language.md) ·
[development/dev-workflow.md](development/dev-workflow.md)
