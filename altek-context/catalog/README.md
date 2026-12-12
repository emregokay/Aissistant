# Catalog — what kind of product, on which kit, with what look

`templates/` knows how to build a React panel or a NestJS backend. It does not know what an ERP needs that a store does
not. The catalog holds that knowledge: everything we learned building a kind of product, ready for the next one of its kind.

```
catalog/
├── README.md            this file
├── catalog.json         machine-readable index of templates, families, lanes, looks
├── registry.json        every project: template, family, lane, look, kit version, last harvest
├── looks.md             proven visual directions
├── PLATFORM_LINK.md     how altekcs-platform will read all this
├── families/
│   ├── _catalog.md      decision aid: which family, what it defaults to
│   └── <slug>/          FAMILY.md + MANIFEST.md + domain docs
└── lanes/
    ├── _catalog.md      decision aid: which component kit
    └── <slug>/          LANE.md + MANIFEST.md + kit docs
```

## Three axes, chosen independently

| Axis | Question | Values | Effect at generation |
|---|---|---|---|
| **Template and profile** | What is being built? | `frontend` `admin` or `ui`, `backend`, `mobile`, … | The base rulebook |
| **Family** | What kind of product? | `erp`, `ops-platform`, `ecommerce`, `health-tourism`, `crm`, `travel-agency`, `recruiting`, `corporate-site`, `session-studio`, `brand-showcase`, `none` | Domain overlay under `domain/`, plus suggested interview defaults |
| **Lane** | Which component kit? | `altek-ui`, `hand-built` | Kit overlay under `standards/` |

A **look** ([looks.md](looks.md)) is the fourth, softer choice: a proven visual direction, used as the starting answer to the
style question. It adds no files of its own.

Example: the back office of a new CRM is `frontend` + `admin`, family `crm`, lane `altek-ui`, look `quiet-enterprise`.

## Family overlay

A family is a folder with:

| File | Job |
|---|---|
| `FAMILY.md` | The spec. Instantiated as `domain/product-family.md` |
| `MANIFEST.md` | Overlay rows and suggested interview defaults |
| `<topic>.md` | Domain docs: state machines, screens, rules only this kind of product has |

`MANIFEST.md` row format: `| Generated path | Source | Package | Condition |`. It may add `## INDEX glosses` and `## Routing rows`, which generation uses as they stand; without them a gloss is the doc's first sentence and the routing table gets one row naming the family's docs.

- `Package` is `any`, `frontend` or `backend`: which generated tree takes the row. In a monorepo a row marked `any` goes into each
  package's tree that it serves, and a doc that serves only one side says so in its first line.
- Generated paths are always under `domain/`, so an overlay never collides with a template doc.
- Links inside overlay docs are written relative to the generated `ai-context/` root, as in templates, and resolve to a template's
  or this family's generated path.

`FAMILY.md` skeleton, fixed, in this order: `# Product family: <Name>` → template note carrying **status** (`proven`, `in-build`,
`planned`) → `## Identity` → `## When to pick this family` (deleted at generation) → `## First decisions` → `## Surfaces` →
`## Core model` → `## Screens` → `## UX rules of this family` → `## Integrations and compliance` → `## Build order` → `## Anti-patterns`.
Optional: `## Data or code`, `## The two engines`.

A family says only what is true for this kind of product. A rule true for any panel goes to `templates/frontend/profiles/admin/`.

## Lane overlay

A lane is a folder with `LANE.md`, `MANIFEST.md` and kit docs. Its rows use `Package` = `frontend`, and generated paths under
`standards/` with the prefix `kit-`, so they never collide with a template doc. A lane with no style pack also instantiates `standards/design-language.md`: its
`design-language.md` replaces the pack, and holds the project's seed, decisions and measured contrast. A lane may also replace a template's `examples/` doc under its own path,
in `examples/` of the lane: the template's code would not compile on the kit. It is written in the kit's real components and it has run. `hand-built` has only `LANE.md`: the base
`component-system.md` and `widget-catalog.md` are that lane.

The generic mechanics of consuming any external kit stay in `templates/frontend/core/ui-kit-consumption.md`; a lane adds what is
true of one named kit: what it ships, its non-negotiables, its pitfalls.

## How generation uses this

ORCHESTRATOR §Greenfield interview asks family (Q1b), lane and look. §Assembly runs in this order:

1. Base template per its MANIFEST.
2. Lane overlay, when the lane has rows.
3. Family overlay: rows whose `Package` matches this tree and whose `Condition` holds.
4. INDEX: a `### Product family` group and a `### UI kit lane` group, numbered in the reading order; the routing table gains the
   family's and lane's rows.
5. `context.stamp.json` beside INDEX, recording the choices.

The family's defaults are suggestions: they prefill the Interview Summary, and each still gets the one confirmation.

## Rules for catalog docs

- English, per [META_RULES.md](../META_RULES.md) §1; length caps per §2; style per §3; one normative home per §4.
- No customer, employee or personal data, no hosts. A catalog doc says "a pharma customer", never a name. `@altek/ui` and repo slugs
  are allowed here: they are ours and this is kit-side (§7).
- A `planned` family is honest about it, in the template note, and regulatory or market claims from secondary sources are marked
  `(unverified)`.
- `tool/selfcheck.sh` covers the catalog: skeleton headings, MANIFEST sources, links, length caps, the privacy scan, and the agreement
  of `catalog.json` and `registry.json` with the folders.

## Adding a family

1. Check it is not a variant: a dental clinic and a hair clinic are one family with two catalogs.
2. Copy the skeleton; write `Status: planned` until something ships.
3. Add `MANIFEST.md`; add its row to [families/_catalog.md](families/_catalog.md) and `catalog.json`.
4. `tool/selfcheck.sh`; CHANGELOG line.

## Adding a lane

The same, under `lanes/`, plus: the kit has a pinned-version mechanism and a generated surface file before it becomes a lane.
