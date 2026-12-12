# Lanes

Which component kit a frontend stands on. Kit-side, never emitted. Rules: [../README.md](../README.md).

| Lane | Package | Use for | Refuse for |
|---|---|---|---|
| `altek-ui` | `@altek/ui`, by git tag | Back offices, ERP, consoles, staff tools, in Turkish | Public sites, storefronts, a non-Turkish product until upstream locale support |
| `hand-built` | none | Public sites with art direction, a small panel with a strict budget, a non-Turkish panel | A large Turkish back office |

## Decision

1. Is the surface public or art-directed? `hand-built`.
2. Is the product's language Turkish? If not, `hand-built`, and say why at confirmation.
3. Otherwise `altek-ui`.

Current kit tag and each project's pin: `catalog.json`, `registry.json`.

## What a lane changes

| Generated doc | `altek-ui` | `hand-built` |
|---|---|---|
| `standards/ui-kit-consumption.md` | Emitted | Skipped |
| `standards/kit-*.md` | All six, and `kit-next-consumption.md` on Next | `kit-lane.md` only |
| `standards/design-language.md` | The kit's token names with this project's seed; no catalog pack over the kit | One catalog style pack, instantiated |
| `examples/motion-recipes.md`, `skeleton-gallery.md`, `style-pack-swap.md` | Skipped | Emitted |
| Motion | CSS only, no library | Per profile and look |
| Hover on new components | None | Guarded, optional |

## Adding a lane

The kit needs a pinned-version mechanism and a generated surface file first. Then: `<slug>/LANE.md`, `<slug>/MANIFEST.md`, a row here and in `catalog.json`.
