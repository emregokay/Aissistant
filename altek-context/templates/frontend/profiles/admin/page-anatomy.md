# Page Anatomy

The inside of one admin page — header slots, summary strip, section cards, folds, the save contract,
headings and landmarks, width tiers and section loading. A page's type and its per-type slots are
[standards/page-types.md](standards/page-types.md); the shell around it is
[standards/admin-shell.md](standards/admin-shell.md).

## Order on every page — top → overview → detail

```text
Topbar (shell)      breadcrumb, only when the page has a parent · ⌘K · bell · user menu
PageHeader          h1 · ≤ 1 primary · ≤ 2 secondary + one overflow menu · summary strip ≤ 4 facts
SectionCard × ≤ 6   needs action → key facts → detail → folded secondary → Danger zone
FooterBar           Editor and Settings: Cancel · Save — Wizard: Back · Next
```

## Page header

| Slot | Rule |
|---|---|
| Breadcrumb | the Topbar renders it ([standards/admin-shell.md](standards/admin-shell.md) §Topbar) only when the page has a parent — Record, Editor, Wizard, a child screen; never on a hub or a section. `PageHeader` has no breadcrumb slot in the admin shell |
| Title (`h1`) | the entry name on its hub and tabbed sections ([standards/navigation-ia.md](standards/navigation-ia.md) §3); the section name on a section-menu screen; the record name on a Record (never "Order details"); "New {{RESOURCE}}" / "Edit <name>" on an Editor; the outcome on a Result. Wraps — never truncated |
| Primary action | ≤ 1 `Button variant="primary"` at the header's end, only when the page has one primary activity; which one per type: [standards/page-types.md](standards/page-types.md) |
| Secondary actions | ≤ 2 visible, then ONE overflow menu (Polaris allows 3; the kit keeps 2 + overflow) |
| Summary strip | Record only: ≤ 4 facts in a `<dl>`, chosen from facts every record has (status, owner, amount, updated) — a fact that can be empty stays out |

```ts
// src/components/layout/PageHeader.tsx — rendered by PageShell; tuple types enforce the caps
interface Fact { label: string; value: ReactNode }
interface PageHeaderProps {
  title: string | undefined;                   // h1, tabIndex={-1}; undefined → title ghost
  primaryAction?: ReactNode;                   // ONE Button variant="primary"
  secondaryActions?: [ReactNode?, ReactNode?]; // ≤ 2 visible
  overflow?: { label: string; onSelect: () => void }[]; // every further action, one menu
  summary?: [Fact, Fact?, Fact?, Fact?];       // ≤ 4 facts
}
```

- An action that affects one section sits in that section's card, never in the header; summary facts are
  not repeated in the first card; a destructive action never takes the primary slot.

HARD RULE: one primary button per page — the header's primary slot, or the footer bar's Save / Next on
Editor, Settings and Wizard, never both ([standards/design-craft.md](standards/design-craft.md) §4).

## Section cards

`SectionCard` is the only body container on Record, Editor and Settings pages; hub blocks are
`SectionCard`s as well ([standards/hub-pages.md](standards/hub-pages.md)).

```ts
// src/components/layout/SectionCard.tsx — renders <section aria-labelledby={`${id}-heading`}>
interface SectionCardProps {
  id: string;                          // outline anchor; the h2 gets id `${id}-heading`
  heading: string;                     // h2 naming the content ("Shipping address")
  description?: string;                // one sentence on one line; omitted when the heading suffices
  actions?: [ReactNode?, ReactNode?];  // ≤ 2, at the end of the card header
  footer?: ReactNode;                  // "View all <type>" on a preview
  tone?: "default" | "danger";         // "danger" only on the Danger zone card
  layout?: "stacked" | "annotated";   // annotated (Settings): heading ⅓ left, body ⅔ right ≥ --bp-md
  children: ReactNode;
}
```

| Rule | Value |
|---|---|
| Visible sections | ≤ 6 per page, Danger zone included; a 7th splits the page into sections of its entry (tabs or section menu — [standards/navigation-ia.md](standards/navigation-ia.md) §3) |
| Order | needs action → key facts → related records → content used in < 20 % of sessions → Danger zone |
| Grouping | fields and facts that change together share one card; one card = one `h2` topic |
| Card actions | ≤ 2 (GOV.UK summary cards stop at 2–3); a card that needs a third holds two topics — split it |
| No data | a data card with 0 items keeps its heading and shows `EmptyState variant="no-data" dense` inside ([standards/empty-states.md](standards/empty-states.md)) |

## Folds

- Secondary blocks inside a card fold behind native `<details>`/`<summary>` whose text names the content
  and its count ("Advanced shipping options (3)") — never "More", "Show more" or "Details".
- Fold only content used in < 20 % of sessions (kit constant). A fold holding something that needs
  action — a failed sync, a field with an error — renders `open`; the rest start closed, and only the
  user or a new error inside changes a fold's state.
- No fold inside a fold and no `SectionCard` inside a fold — a section used in < 20 % of sessions is a
  card placed last; the depth gate: [standards/simplicity-checklist.md](standards/simplicity-checklist.md).

## Save contract

| Surface | Save | Confirmation |
|---|---|---|
| Editor; Settings with text or number fields | ONE `<form>` per page and ONE `Button type="submit"` at the right end of the `FooterBar`, Cancel before it | inline beside Save — "Saved · 14:02" — plus `announce()`; no toast |
| Imperative controls: switch, segmented control, a single select that applies at once | autosave on change inside their own card, no Save button ([standards/forms-and-validation.md](standards/forms-and-validation.md) §Autosave) | status text in that card |
| A Save that leaves the page (a create that navigates to the List or the new Record) | submit, then navigate | the mutation toast ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)) |
| Drawer, Modal, list and inline mutations | the factory footer ([standards/crud-surfaces.md](standards/crud-surfaces.md)) | toast |

- `FooterBar` sticks to the viewport bottom (`position: sticky; bottom: 0`) while the form is taller
  than the viewport. Invalid submits (inline errors + error summary) and the unsaved-changes guard on
  every Editor, Settings and Wizard page:
  [standards/forms-and-validation.md](standards/forms-and-validation.md).

HARD RULE: a form's submit button is never `disabled` for validity or pristine state —
`loading={mutation.isPending}` is its only lock (a `ConfirmDialog` typed-name gate is not a form submit).

HARD RULE: one explicit Save per page — no per-card Save under one form, no explicit and auto save on
the same fields; settings that save independently are separate section screens.

## Danger zone

The last `SectionCard` of a Record or Settings page (`tone="danger"`, heading "Danger zone"); nothing
follows it. Rows, tone and typed-name confirmation:
[standards/admin-ux-conventions.md](standards/admin-ux-conventions.md) §Danger zone ·
[standards/crud-surfaces.md](standards/crud-surfaces.md) §Delete flows.

## Headings and landmarks

| Element | Rule |
|---|---|
| `main` | exactly one, rendered by the shell (`main.page-container`) |
| `h1` | exactly one: the `PageHeader` title, the route-change focus target ([standards/accessibility.md](standards/accessibility.md)) |
| `h2`, `h3` | one `h2` per `SectionCard`; `h3` for blocks inside a card; `h4`–`h6` forbidden (Polaris stops at h4, Cloudscape uses three tiers) |
| `section` | always `aria-labelledby` its `h2` — an unnamed `section` is not a landmark (WAI-ARIA APG) |
| `nav` | a unique label once a page has two ("On this page", "Orders sections"); a label never repeats the role ("Navigation menu") |
| Outline | Record, Editor and Settings pages taller than 1.5 screens with ≥ 3 sections: [standards/crud-surfaces.md](standards/crud-surfaces.md) §Long edit pages |

HARD RULE: exactly one `h1` and one `main` per page, one `h2` per `SectionCard`, nothing below `h3`.

## Width and side column

| Tier | Token | Default for ([standards/page-types.md](standards/page-types.md)) |
|---|---|---|
| narrow | `--content-narrow` | Editor, Wizard, Result — and the field column of every form, in any tier |
| default | `--content-default` | Hub, Record, Settings |
| full | `--content-full` | List, Report |

- `PageShell` renders `<div className="page-body" data-width={tier}>`; `src/styles/globals.css` maps
  each `data-width` to `max-width: var(--content-<tier>)` + `margin-inline: auto` (token values:
  [standards/design-tokens.md](standards/design-tokens.md)). `handle.width: "default"` narrows a List or
  Report whose table has ≤ 5 columns — the only override.
- Side column (Record; an Editor taller than 1.5 screens): `grid-template-columns: 2fr 1fr` from a 52rem
  container (the container-query threshold of [standards/navigation-ia.md](standards/navigation-ia.md) §3);
  narrower, its content follows the last section. It holds the outline, a state card and a one-line
  record note ([standards/crud-surfaces.md](standards/crud-surfaces.md) §Long edit pages) — never a form
  or a table — and is smart-sticky.

## Sticky chrome and targets

- Sticky chrome: the Topbar and smart-sticky columns ([standards/admin-shell.md](standards/admin-shell.md)
  §Sticky rules), the outline row, the footer bar; the `PageHeader` is never sticky (NN/g: sticky only
  for elements needed often).
- The scroller sets `scroll-padding-top` ≥ the sticky top chrome's height and `scroll-padding-bottom` ≥
  the footer bar's, so a focused control is never covered (WCAG 2.4.11, AA).
- Targets: the kit's 44 × 44 CSS px ([standards/responsive-and-mobile.md](standards/responsive-and-mobile.md))
  — desktop icon buttons in page and card headers may use WCAG 2.5.8's 24 × 24 CSS px floor, never less.

## Section loading and errors

| Moment | What renders |
|---|---|
| t = 0 | `PageHeader` (a title ghost only where the title is data: Record, Editor), every card's heading, description and actions, outline entries, `Stepper` labels — as real text |
| identity query pending | the title ghost + one ghost per summary fact |
| a section's query pending | that card's own skeleton in its final geometry (5 preview rows, the chart-frame height) behind the 200 ms guard ([standards/loading-and-skeleton.md](standards/loading-and-skeleton.md)) |
| a section's query fails | `EmptyState variant="error-loading" dense` + Retry that refetches THAT query, inside the card; the outline marks the section |
| the identity query fails | the full-page `error-loading` — the only full-page error |
| a refetch | `ContentDim` on that card, never a skeleton |

- ONE identity query (the record and its summary facts) plus ONE query per data section — never an
  aggregate query that gates the page, never one per field. All ≤ 6 sections fetch on mount; only
  closed folds and inactive tab panels wait (`enabled: open`).
- One `AsyncBoundary` per `SectionCard`, none per field or row (React: no boundary finer than the reveal
  sequence); under Suspense a component's section queries share ONE `useSuspenseQueries` — two
  `useSuspenseQuery` calls run in series (TanStack Query).

Record chrome and language: [standards/records-and-language.md](standards/records-and-language.md). Switching tabs without a page load: [standards/panel-motion.md](standards/panel-motion.md).

## Anti-patterns

- Two `variant="primary"` buttons in one page; a header primary on a page that has a footer Save.
- `breadcrumb=` on `PageHeader`/`PageShell`; `truncate` or `text-overflow: ellipsis` on the `h1`.
- `disabled={!isValid}`, `disabled={!isDirty}`, `disabled={!formState.isValid}` on `type="submit"`.
- `toast.success(` in the submit handler of a page that stays open; a Save button inside every card.
- `<section>` without `aria-labelledby`; a second `<h1`; any `<h4`.
- `<details open>` on every fold; `<details>` inside `<details>`; a `SectionCard` wrapped in `<details>`.
- A card after the Danger zone; a seventh `SectionCard`; `max-w-7xl`, `max-w-prose` or `max-w-[` on a
  page wrapper; `position: sticky` on `PageHeader`; sticky chrome without `scroll-padding-*`.
- One aggregate `useQuery` gating a sectioned page; `toast.error(` in a section query; a `SectionCard`
  that renders `null` on error; `<Suspense>` around a single field or row.

## Sources

Headers and sections — Polaris [page](https://shopify.dev/docs/api/app-home/polaris-web-components/structure/page) · Polaris [section](https://shopify.dev/docs/api/app-home/latest/web-components/layout-and-structure/section) · Cloudscape [header levels](https://github.com/cloudscape-design/components/blob/main/src/header/interfaces.ts) · GOV.UK [summary list](https://design-system.service.gov.uk/components/summary-list/).
Saving and disclosure — Primer [saving](https://primer.style/product/ui-patterns/saving/) · Primer [progressive disclosure](https://primer.style/product/ui-patterns/progressive-disclosure/) · NN/g [progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/) · NN/g [accordions](https://www.nngroup.com/articles/accordions-complex-content/) · NN/g [sticky headers](https://www.nngroup.com/articles/sticky-headers/) · NN/g [breadcrumbs](https://www.nngroup.com/articles/breadcrumbs/).
Accessibility — WCAG 2.2 [2.4.6 headings](https://www.w3.org/WAI/WCAG22/Understanding/headings-and-labels.html) · [2.4.11 focus not obscured](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html) · [2.5.8 target size](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) · APG [landmark regions](https://www.w3.org/WAI/ARIA/apg/practices/landmark-regions/) · APG [disclosure](https://www.w3.org/WAI/ARIA/apg/patterns/disclosure/).
Loading — React [Suspense](https://react.dev/reference/react/Suspense) · TanStack Query [request waterfalls](https://tanstack.com/query/latest/docs/framework/react/guides/request-waterfalls) · Carbon [loading pattern](https://carbondesignsystem.com/patterns/loading-pattern/) · Cloudscape [errors](https://cloudscape.design/patterns/general/errors/).

See also: [standards/page-types.md](standards/page-types.md) ·
[standards/hub-pages.md](standards/hub-pages.md) · [standards/crud-surfaces.md](standards/crud-surfaces.md) ·
[standards/simplicity-checklist.md](standards/simplicity-checklist.md) ·
[standards/forms-and-validation.md](standards/forms-and-validation.md) ·
[examples/admin-settings-hub.md](examples/admin-settings-hub.md)
