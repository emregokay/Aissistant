# Simplicity Checklist

The numeric gates every admin screen passes before merge — cognitive-load laws turned into counts — and
the per-page PR checklist. It counts; it does not define what it counts: page types
([standards/page-types.md](standards/page-types.md)), in-page anatomy
([standards/page-anatomy.md](standards/page-anatomy.md)) and navigation
([standards/navigation-ia.md](standards/navigation-ia.md)) own those.

## 1. Cognitive-load gates

| Law | Gate | How to check |
|---|---|---|
| Hick — decision time grows with the number of choices | ≤ 5 choices at one decision point; at most one recommended — primary-styled or pre-selected | count the action controls side by side in a header, toolbar, card footer, dialog, bulk bar, empty state or option group — Cancel, Close, Clear, the overflow trigger and filter-bar facets ([standards/filters-and-search.md](standards/filters-and-search.md)) do not count |
| Progressive disclosure — past 2 levels users get lost | 2 levels per surface: what shows on open + one fold | no `<details>` inside another; no `Drawer`/`Modal` opened from one (a `ConfirmDialog` for the action in progress excepted) |
| Focal hierarchy + Fitts | 1 primary-styled button per view (an open overlay is its own view), in the same slot on every page of its type; touch targets ≥ 44×44 CSS px | [standards/design-craft.md](standards/design-craft.md) §4 · slot per [standards/page-anatomy.md](standards/page-anatomy.md) · [standards/accessibility.md](standards/accessibility.md) |
| Chunking | ≤ 7 fields under one section heading | count fields per `SectionCard` and per wizard step |
| Tesler + the power of defaults | every setting ships a default; a new record saves with only its required-without-default fields filled | every optional field of a settings schema has `.default(` |
| Information scent | nouns name places, verb + noun names actions (§2) | label review against §2 |
| Clutter | each destination is linked once in `main`'s content — its `nav` landmarks (the entry's tabs or section menu, the outline) are exempt; no decorative icon beside a number | no two `main a[href]` outside a `nav` share a URL (Playwright page check) |
| Jakob — conventions | nav left; search, notifications and profile in the topbar; danger zone last; the help link in one slot on every page (WCAG 3.2.6) | compare three screens of different types |
| Miller — 7±2 is working memory, not a menu limit | never cited to cap a menu or list; caps come from scent and space ([standards/navigation-ia.md](standards/navigation-ia.md)) | review |

- 5 is a kit constant: Hick's law fixes no number (7 is the common alternative); 5 matches the
  radio/segmented limit below and the 2–5 tab limit of navigation-ia.
- Option sets: ≤ 5 short single-choice options → radio or segmented control with the default pre-selected;
  more → `SelectField`, or `Combobox` when long or searchable.
- Overflow and `⋯` menus are exempt from the count — they hold what the gate pushed out, labelled by scent.

HARD RULE: a decision point shows ≤ 5 choices with at most one recommended (primary-styled or
pre-selected); more choices move into an overflow menu, a select or a second step.

HARD RULE: disclosure depth is 2 per surface — nothing is disclosed from inside a disclosed layer.

HARD RULE: every setting has a default; a value with no sensible default is a required field of the
create flow, not a setting.

HARD RULE: inside `main`'s content, each destination (path + query) is linked once — navigation does not
count: the sidebar, the breadcrumb, ⌘K and the entry's own tabs or section menu (a labelled `nav`).

## 2. Labels

| Element | Grammar | Right | Wrong |
|---|---|---|---|
| Place: sidebar entry, tab, section-menu row, section heading, breadcrumb, the title of a Hub, List, Record, Settings or Report page (Editor and Result titles: [standards/page-anatomy.md](standards/page-anatomy.md)) | noun phrase | "Orders", "Returns" | "Manage orders", "More", "Other", "Tools", "Management", "Misc" |
| Fold label ([standards/page-anatomy.md](standards/page-anatomy.md) §Folds) | noun phrase naming what is inside, with its count | "Advanced shipping options (3)" | "More", "Show more", "Details" |
| Action: button, menu item, empty-state action, card footer link | verb + noun; "New {noun}" is the accepted create idiom | "Create order", "New user", "View all invoices" | "OK", "Yes", "Submit", "New", "Click here" |
| Button whose object is named on screen — toolbar, bulk bar, dialog, empty state | verb alone | "Export", "Discard", "Retry" | — |
| Link inside running text | the destination's name | "Settings › Payments" | "here", "this page" |

- One place, one name: the sidebar row, its hub shortcut card, the page title, the ⌘K entry and the
  breadcrumb use the same noun ([standards/hub-pages.md](standards/hub-pages.md)).
- Sanctioned non-verb action labels: "Advanced" (filter builder,
  [standards/filters-and-search.md](standards/filters-and-search.md)) and a wizard's "Back" / "Next"
  ([standards/forms-and-validation.md](standards/forms-and-validation.md)).
- "More" is banned for authors and overflow alike — no "More"/"View more" row in navigation
  ([standards/navigation-ia.md](standards/navigation-ia.md)).

## 3. Icons

Icon-only controls are the topbar set plus the owner-mandated controls below — nothing else:

| Icon-only control | Where (owner) | Requirement |
|---|---|---|
| Notification bell, theme toggle, user avatar | topbar ([standards/admin-shell.md](standards/admin-shell.md)) | `aria-label` + tooltip |
| Entry icons in rail mode, sidebar collapse toggle, mobile menu trigger | sidebar ([standards/admin-shell.md](standards/admin-shell.md)) | label tooltip |
| Overflow trigger `⋯` | page header, card header ([standards/page-anatomy.md](standards/page-anatomy.md)) | `aria-label` naming the page or card |
| Row actions `⋯`, copy ID | table rows, ID display ([standards/admin-ux-conventions.md](standards/admin-ux-conventions.md)) | `aria-label` naming the row or ID |
| Row-expand chevron, column visibility | table ([standards/data-table-standard.md](standards/data-table-standard.md)) | `aria-label`, `aria-expanded` on the chevron |
| Close `×`, chip remove `×` | overlays, filter chips ([standards/filters-and-search.md](standards/filters-and-search.md)) | `aria-label` ("Remove filter Status: active") |

- Every other control carries visible text; an icon may accompany text, never replace it — a header or
  `SectionCard` action is never an `IconButton`, only their overflow trigger is.
- No decorative icon beside a number (KPI value, count, total) — it costs scan time and says nothing; a
  glyph that carries meaning (the `KpiTile` delta ▲/▼) stays. Icon family and sizes:
  [standards/design-craft.md](standards/design-craft.md) §6.

HARD RULE: icon-only controls exist only in the set above, each with an `aria-label` and a tooltip.

## 4. Complexity budget per page type

Numbers come from the linked owners or from §1 — this table only collects them for review.

| Page type | Primary-styled buttons | Visible sections | Type caps (owner) |
|---|---|---|---|
| Hub | ≤ 1 — the entry's most frequent create | fixed blocks: attention queue → ≤ 4 KPIs → section shortcuts → recent activity ≤ 10 | [standards/hub-pages.md](standards/hub-pages.md) |
| List | ≤ 1 — the collection's create action | 1 — the table or card grid | ≤ 7 visible columns ([standards/admin-ux-conventions.md](standards/admin-ux-conventions.md)) · ≤ 4 visible bulk actions ([standards/data-table-standard.md](standards/data-table-standard.md)) |
| Record | ≤ 1 — the step the status calls for, else "Edit" | ≤ 6 | summary ≤ 4 facts ([standards/page-anatomy.md](standards/page-anatomy.md)) · a related list > 10 → 5-row preview + "View all" ([standards/page-types.md](standards/page-types.md)) |
| Editor | 1 — Save in the footer bar | ≤ 5 field groups ([standards/page-types.md](standards/page-types.md)) | ≤ 7 fields per group (§1) · field count picks the surface ([standards/crud-surfaces.md](standards/crud-surfaces.md)) |
| Settings | ≤ 1 — the page's one Save | ≤ 6 per screen | autosave only on imperative controls · danger zone last ([standards/page-anatomy.md](standards/page-anatomy.md)) |
| Wizard | 1 per step — Next | ≤ 6 for the current step | ≤ 7 fields per card (§1) · review step last ([standards/forms-and-validation.md](standards/forms-and-validation.md)) |
| Report | 0 — range picker and Export stay secondary | ≤ 6 | ≤ 4 KPIs · ≤ 6 series per chart · one date range ([standards/dashboard-and-charts.md](standards/dashboard-and-charts.md)) |
| Result | 1 — to a safe place, in the footer | 0 cards | outcome title + one-sentence reason ([standards/page-types.md](standards/page-types.md)) |

Every type: ≤ 5 choices per decision point · fold depth 1 · tabs 2–5, more → section menu
([standards/navigation-ia.md](standards/navigation-ia.md)).

## 5. Per-page PR checklist

Copy it into every PR that adds or changes an admin screen; the page-structure lines of the
[development/dev-workflow.md](development/dev-workflow.md) gate point here.

- [ ] Page type declared (`handle.pageType`) and the screen matches it — [page-types](standards/page-types.md)
- [ ] Header slots: title never truncated · ≤ 1 primary · ≤ 2 secondary + overflow · summary ≤ 4 facts —
  [page-anatomy](standards/page-anatomy.md)
- [ ] ≤ 6 visible sections, each a `SectionCard` with an h2 (description ≤ one line); a 7th splits into
  tabs or a section menu — [page-anatomy](standards/page-anatomy.md)
- [ ] Headings: one h1, one h2 per section, h3 inside it, nothing below h3 —
  [page-anatomy](standards/page-anatomy.md)
- [ ] One Save per page, never disabled, or autosave on imperative controls only; danger zone last —
  [page-anatomy](standards/page-anatomy.md)
- [ ] A new section: its entry's hub links it (shortcut card or attention row) — [hub-pages](standards/hub-pages.md)
- [ ] A section: reachable from the sidebar or section nav AND from ⌘K as "Entry › Section" —
  [navigation-ia](standards/navigation-ia.md)
- [ ] Failed read, empty, not measured and zero render differently ([honest-data](standards/honest-data.md)); one press is one write ([write-safety](standards/write-safety.md))
- [ ] Looked at in a browser in every state ([scenario-matrix](development/scenario-matrix.md))
- [ ] §1 gates: ≤ 5 choices per decision point · fold depth 1 · a default for every setting · no
  duplicate link in `main`'s content
- [ ] §2 labels, §3 icons and the §4 budget row of this page type hold
- [ ] A mounted drawer keys by record and open counter ([drawer-lifecycle](standards/drawer-lifecycle.md)); a list that fits one page shows only its count ([data-table-standard](standards/data-table-standard.md)); no rule id, phase or provider word on screen ([records-and-language](standards/records-and-language.md))
<!-- IF:auth.enabled -->
- [ ] Checked as the lowest role that can reach it; the role matrix passes —
  [role-simplification](standards/role-simplification.md)
<!-- /IF -->

HARD RULE: a PR that adds or changes an admin screen carries this checklist with every box ticked; an
unticked box blocks merge.

## Anti-patterns

- Two `variant="primary"` buttons in one view (owner: [standards/page-anatomy.md](standards/page-anatomy.md)).
- `<details` nested in another `<details`; a `Drawer`/`Modal` opened from inside one (`ConfirmDialog` excepted).
- `label: "More"`, `"Other"`, `"Tools"`, `"Management"`, `"Misc"` in `nav.config.ts`; fold labels
  "More", "Show more" or "Details".
- Place labels that start with a verb — `label: "Manage `, `label: "View `, a page titled "Manage orders".
- Button text `OK`, `Yes`, `Submit`, `Click here`.
- `<IconButton` as `primaryAction`, in `secondaryActions` or in a card's `actions`; an icon beside a count.
- `.optional()` without `.default(` in `forms/*settings*.schema.ts`.
- A radio or segmented group with > 5 options — use `SelectField` or `Combobox`.
- The same `to=` twice in one page — a row link plus a "View" button for the same record.
- The help or docs link in a different slot on different pages.
- A menu or list cap justified with "7±2".
- `disabled={!isValid}` or `disabled={!isDirty}` on a Save — save contract in
  [standards/page-anatomy.md](standards/page-anatomy.md).

## Sources

Laws of UX — [Hick's law](https://lawsofux.com/hicks-law/) · [Miller's law](https://lawsofux.com/millers-law/) · [Tesler's law](https://lawsofux.com/teslers-law/) · [Jakob's law](https://lawsofux.com/jakobs-law/) · [Fitts's law](https://lawsofux.com/fittss-law/) · [Chunking](https://lawsofux.com/chunking/).
NN/g — [progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/) · [information scent](https://www.nngroup.com/articles/information-scent/) · [minimize cognitive load](https://www.nngroup.com/articles/minimize-cognitive-load/) · [complex applications](https://www.nngroup.com/articles/complex-application-design/) · [short-term memory](https://www.nngroup.com/articles/short-term-memory-and-web-usability/) · [the power of defaults](https://www.nngroup.com/articles/the-power-of-defaults/).
Components and standards — [Smashing: decision trees for UI components](https://www.smashingmagazine.com/2024/05/decision-trees-ui-components/) · [Polaris page](https://shopify.dev/docs/api/app-home/polaris-web-components/structure/page) · [Pencil & Paper navigation UX](https://www.pencilandpaper.io/articles/ux-pattern-analysis-navigation) · [WCAG 2.2 SC 3.2.6 Consistent Help](https://www.w3.org/WAI/WCAG22/Understanding/consistent-help.html).

See also: [page-types.md](standards/page-types.md) · [page-anatomy.md](standards/page-anatomy.md) ·
[hub-pages.md](standards/hub-pages.md) · [role-simplification.md](standards/role-simplification.md) ·
[design-craft.md](standards/design-craft.md) · [admin-record-page.md](examples/admin-record-page.md)
