# Empty states

An empty surface is not an error — it is a **guidance opportunity**. Every empty
state renders through the single `<EmptyState>` component; custom empty divs are
forbidden.

## Variant table

HARD RULE: `variant` is required on every `<EmptyState>`. Title/description/icon/
action are overridable per surface.

| Variant | When | Content pattern |
|---|---|---|
| `no-data` | First mount, zero records exist | "No {{RESOURCES}} yet" + **its own description**: what lands in this list and when, or which button adds the first record; **create CTA** ("Add {{RESOURCE}}") for a reader with the create key, a neutral sentence for one without |
| `no-results` | Active filter/search returned nothing | "No results" + **"Clear filters"** action |
| `no-permission` | User lacks view permission | "You need {permission} — ask {role or owner}": names the missing permission and who grants it (warning tone) |
| `error-loading` | Fetch failed | "Something went wrong loading this" + **retry** action (danger tone) |
| `onboarding` | First use / feature intro | Short explanation + getting-started CTA |
| `all-clear` | A work queue or alert list with nothing to do | \"No stock pressure: no product is at a critical level\": a result, not a gap; no action |

A generic "create the first record" showed on queues, logs and read-only lists until 51 sites were rewritten. An empty sentence is computed from the same facts as the heading above it: a card once read "9 today, 9 left" over "nothing planned".

<!-- IF:frontend.profile=admin -->
Admin: denied-route content (permission label, granting role, "Request access"), plan-tier copy
(`no-permission`) and not-configured copy (`onboarding`) are normative in
[standards/role-simplification.md](standards/role-simplification.md) — no new variants.
<!-- /IF -->

## no-data vs no-results vs error (HARD RULE)

The same surface shows three DIFFERENT states:

- Empty with **no filters** → `no-data` (with create CTA).
- Empty with **filters active** → `no-results`, with a button that actually resets
  the filters — not just text.
- Fetch **error** → `error-loading` with retry. Error must never look like empty
  data — the user must not think their records were deleted.

HARD RULE: `hasActiveFilters ? "no-results" : "no-data"` — this branch is mandatory
on every filterable list.

`AsyncBoundary` resolves loading/error/empty in one contract; empty never renders
before loading resolves ([standards/loading-and-skeleton.md](standards/loading-and-skeleton.md)).

## Rules

1. **CTA copy:** short, ends in a verb, names the next step ("Add sponsor",
   "Clear filters"). Generic "Add something" forbidden. Users with create permission
   MUST get a CTA on `no-data` — no dead ends.
2. **Size:** list/page emptiness renders full size; inside a Drawer panel or small
   card use `dense` (icon only, no illustration, tighter spacing).
3. **A11y:** the empty region carries a real heading element, not just a visual;
   announce retry results via the global live region ([standards/accessibility.md](standards/accessibility.md)).

## Illustration spec

- Custom **stroke-based SVG** only — one consistent family across the whole app
  (same stroke width, corner language, level of detail). Random stock art or mixed
  icon packs are forbidden ([standards/design-craft.md](standards/design-craft.md)).
- Colors come from semantic tokens (`currentColor` / `var(--...)`) — auto-correct in
  dark mode. No hardcoded hex inside the SVG.
- Style-pack treatment: the active pack tunes EmptyState only through its token slots
  (surface, radius, border) and optional `--sp-*` extras defined in
  [standards/design-language.md](standards/design-language.md). HARD RULE: `EmptyState` never
  branches on the style name.

## Skeleton → empty transition

When a query resolves to zero rows, cross-fade skeleton → empty state over **150ms**
(`fast` motion token, opacity only). Never hard-swap (flash) and never animate the
empty state in with movement — it is a resting state, not an event
([standards/motion-system.md](standards/motion-system.md)).

## Anti-patterns

- `{rows.length === 0 && <p>No records</p>}` — variant-less custom empty state.
- Showing `no-data` while filters are active.
- Rendering an error as if it were empty data.
- Dead-end empty state with no action for a user who could act.
- Rendering empty before the query resolves (flash of "no data").
- Full-size illustration inside a drawer.
- `no-permission` copy that names neither the permission nor who grants it
  ("You don't have access to this view").

See also: [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[standards/component-system.md](standards/component-system.md) ·
[standards/design-craft.md](standards/design-craft.md) ·
[standards/errors-and-monitoring.md](standards/errors-and-monitoring.md)
