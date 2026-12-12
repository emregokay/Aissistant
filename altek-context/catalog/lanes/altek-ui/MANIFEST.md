# MANIFEST — lane altek-ui

Overlay rows for `frontend.ui_kit=@altek/ui`. Format and rules: [../../README.md](../../README.md) §Lane overlay.

| Generated path | Source | Package | Condition |
|---|---|---|---|
| standards/design-language.md | design-language.md | frontend | always |
| standards/kit-lane.md | LANE.md | frontend | always |
| standards/kit-components.md | components.md | frontend | always |
| standards/kit-shell.md | shell.md | frontend | always |
| standards/kit-easy-to-miss.md | easy-to-miss.md | frontend | always |
| standards/kit-pitfalls.md | pitfalls.md | frontend | always |
| standards/kit-list-params.md | list-params.md | frontend | frontend.profile=admin |
| standards/kit-design-values.md | design-values.md | frontend | always |
| standards/kit-next-consumption.md | next-consumption.md | frontend | frontend.rendering=next |
| examples/admin-users-page.md | examples/admin-users-page.md | frontend | frontend.profile=admin |
| examples/admin-record-page.md | examples/admin-record-page.md | frontend | frontend.profile=admin |
| examples/admin-dashboard.md | examples/admin-dashboard.md | frontend | frontend.profile=admin |
| examples/admin-hub-page.md | examples/admin-hub-page.md | frontend | frontend.profile=admin |
| examples/admin-settings-hub.md | examples/admin-settings-hub.md | frontend | frontend.profile=admin |
| examples/wizard-flow.md | examples/wizard-flow.md | frontend | always |

Generation notes: the six `examples/` rows replace the template's docs of the same path, the same names in real kit code; the template docs `examples/motion-recipes.md`, `examples/skeleton-gallery.md` and `examples/style-pack-swap.md` are skipped on this lane; `{{UI_KIT_PACKAGE}}` is `@altek/ui`; `standards/design-language.md` records the kit's token names with this project's seed, per the pack-follows-the-kit rule.

## INDEX glosses

- `standards/kit-lane.md`: what `{{UI_KIT_PACKAGE}}` is: fact sheet, locale gate, non-negotiables, extending, brand
- `standards/kit-components.md`: which kit component for which job; read before creating any component
- `standards/kit-shell.md`: the kit's app shell, page shell and navigation contracts
- `standards/kit-easy-to-miss.md`: props and behaviours that are easy to miss, per component
- `standards/kit-list-params.md`: list state in the URL: the hook the package does not ship
- `standards/kit-pitfalls.md`: what has broken consumers of this kit, and the accessibility bridges
- `standards/kit-design-values.md`: the house language: surfaces, type, density, motion, charts, themes
- `standards/kit-next-consumption.md`: what fails only at prerender when a Next.js tree consumes the kit

## Routing rows

| Task | Read first | Package |
|---|---|---|
| Choosing or adding a component | `standards/kit-components.md`, `standards/kit-easy-to-miss.md`, `standards/kit-pitfalls.md` | frontend |
| Shell, navigation, brand | `standards/kit-shell.md`, `standards/kit-lane.md`, `standards/design-language.md` | frontend |
