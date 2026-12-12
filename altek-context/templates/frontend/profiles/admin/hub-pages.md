# Hub Pages

The overview page of a work area — what its sidebar row opens — and the app Home: when an entry has
one, its blocks in fixed order, first run versus returning. Analytics dashboards are Reports
([standards/dashboard-and-charts.md](standards/dashboard-and-charts.md)); the type catalog is
[standards/page-types.md](standards/page-types.md).

## When an entry has a hub

| Entry | Its sidebar row opens |
|---|---|
| ≥ 2 screens with a queue or KPIs to show | its hub |
| ≥ 2 screens, nothing to summarise | its first permitted section: a small panel needs no hub per entry |
| 1 screen, with attention states or KPIs to show | its hub — the entry then has 2 screens |
| 1 screen, nothing to summarise | that screen; no hub |
| Settings | its first permitted section — the section menu is its overview ([standards/navigation-ia.md](standards/navigation-ia.md) §4) |
| The app root `/` | Home (§Home) |

- The hub's route is the entry's base path (`/{{DOMAIN_A}}`) with `handle.pageType: "hub"`, named by the
  nav config's `hub` field ([standards/admin-shell.md](standards/admin-shell.md) §Nav config); sections
  live below it (`/{{DOMAIN_A}}/returns`).
- The hub is the first item of the entry's tabs or section menu, labelled "Overview", and counts toward
  the 2–5 tabs of [standards/navigation-ia.md](standards/navigation-ia.md) §3 — every screen of the entry
  shows the same local navigation, one click from the hub.

## Blocks, in this order

| # | Block — `SectionCard` heading | Built from | Contents | Cap |
|---|---|---|---|---|
| 1 | "Needs attention" | `AttentionQueue` | rows `{ label, count, href, tone }` — "3 returns awaiting approval" → the list filtered to exactly those; count-0 rows are not rendered; order danger → warning → info, then by count | ≤ 5 rows (kit constant; Cloudscape hub previews show 5) |
| 2 | the period, e.g. "Last 30 days" | `KpiTile` | the most global number first (top-left); each tile's `href` opens its filtered list; tile contract in [standards/dashboard-and-charts.md](standards/dashboard-and-charts.md) | ≤ 4 tiles |
| 3 | "Sections" | one `Card` per section | the section's nav-config label as the card's only link + one status line of live data ("12 unfulfilled · oldest 3 days") | one per permitted section |
| 4 | "Recent activity" | activity rows | who · when · what ([standards/admin-ux-conventions.md](standards/admin-ux-conventions.md) §Audit trail), each row → its record; footer "View all activity" when an activity list exists | ≤ 10 rows (kit constant) |

HARD RULE: a hub renders these four blocks in this order and nothing else — no `ChartFrame`, no
`DateRangePicker` (either makes the page a Report), no welcome prose.

HARD RULE: every row, tile and card on a hub links to where the user acts on it; an element without a
destination is removed, and so is a decorative icon beside a number.

- One destination per element: when a KPI and an attention row would open the same filtered list, keep
  the attention row and pick another KPI. A "Sections" card may repeat a tab's URL — the entry's tabs or
  section menu are navigation, exempt from the link-once gate
  ([standards/simplicity-checklist.md](standards/simplicity-checklist.md) §1).
- The KPI heading names the period, so the hub re-displays context instead of asking users to recall
  it; the period is fixed per hub — a period picker belongs to a Report.
- A section with no live count shows its one-sentence description as its status line.
- An empty queue keeps its block and shows `EmptyState variant="no-data" dense` titled "Nothing needs
  attention"; an empty activity block does the same with "No activity yet".
- Header: the entry name as `h1` and, when the entry has a create action, that ONE primary action
  ([standards/page-anatomy.md](standards/page-anatomy.md) §Page header).
- Each block loads through its own query and skeleton
  ([standards/page-anatomy.md](standards/page-anatomy.md) §Section loading and errors); hub queries use
  the dashboard `staleTime` tier (60 s) of [standards/data-fetching.md](standards/data-fetching.md).

HARD RULE: a hub never duplicates its lists — no filters, sorting, pagination, bulk selection or inline
edit on a hub; it summarises and links, the List does the work.

## First run versus returning

```ts
// features/{{DOMAIN_A}}/queries.ts — setup state comes from the server, never inferred in the client
interface SetupStep {
  id: string;
  label: string;               // "Connect a payment provider"
  href: string;                // where the step is done: a Settings section, an Editor, a Wizard
  status: "not-started" | "in-progress" | "completed" | "cannot-start";
  required: boolean;
}
```

- While any required step is not `completed`, the hub body is the first-run state instead of the four
  blocks: `EmptyState variant="onboarding"` titled "Set up <entry>" (the area's purpose in one sentence;
  its one action, labelled with the step, opens the first step that can start and is not `completed`)
  above one `SectionCard` "Setup steps" that lists every step.
- The list follows the GOV.UK task list: steps in dependency order, each a link with its status as a
  `Badge` (tone map: [standards/admin-ux-conventions.md](standards/admin-ux-conventions.md)); "Completed"
  is plain text; a `cannot-start` step is plain text "Cannot start yet", not a link. The step the
  onboarding action opens is plain text marked `aria-current="step"` — that action is its only link.
- When the last required step completes, the four blocks and the header's create action replace the
  first-run state — until then the onboarding action is the page's one primary.
- No new `EmptyState` variants: configuration required is this `onboarding` state; a plan-gated entry is
  the `no-permission` case of [standards/role-simplification.md](standards/role-simplification.md).

HARD RULE: first run and returning are exclusive — the setup list replaces the four blocks, never sits
beside them and never opens in a modal.

## Home

Composition, persona order and the owner's view: [standards/home-composition.md](standards/home-composition.md). Tone, zero and failed reads: [standards/honest-data.md](standards/honest-data.md).

- `/` renders Home: `handle.pageType: "hub"`, title "Home", no primary action — each entry owns its
  creates.
- Its queue merges every entry the role can open, each row naming its entry ("Orders · 3 returns
  awaiting approval"), and keeps the 5 most severe rows; the full queues live on the entry hubs.
- Its KPIs are the app's ≤ 4 most global numbers and its activity spans all entries; it has no
  "Sections" block — the sidebar already lists every entry.
- First run lists the app-level setup steps (invite the team, connect providers) with the same contract.
- The post-sign-in landing, and `/` for a role without a permitted Home:
  [standards/role-simplification.md](standards/role-simplification.md) §7.

## Static or configurable

HARD RULE: a hub is static or configurable as a whole, never both — no fixed blocks beside a
"Customize" mode.

- Static is the default. A configurable hub lets each user show or hide each block and choose its ≤ 4
  KPIs; block order stays fixed, and the shipped default passes this doc — most users never customize.

## Phone and permissions

- Below 768 px the blocks stack in the same order, KPI tiles sit 2 × 2, and recent activity sits in a
  closed `<details>` ("Recent activity (10)").
<!-- IF:auth.enabled -->
- Rows, tiles, cards and activity follow the permission cascade of
  [standards/role-simplification.md](standards/role-simplification.md); a hub left without blocks is
  handled there.
<!-- /IF -->

## Anti-patterns

- `<DataTable`, a filter bar, `<Pagination` or bulk selection on a hub route.
- `<ChartFrame` or `<DateRangePicker` on a hub; a fifth `<KpiTile`.
- A `KpiTile` or attention row without `href`; a row rendered with `count: 0`; a row that opens an
  unfiltered list; a KPI and an attention row linking the same filtered URL.
- A welcome paragraph, a "Quick links" list, cards of prose.
- A setup checklist in a modal, or under the returning blocks; the next step linked in the list as well
  as in the onboarding action.
- A hub for the Settings entry, or for a one-screen entry with nothing to summarise.
- A "Sections" card labelled differently from its nav-config section.
- Fixed blocks plus a "Customize" button.

## Sources

Dashboards and hubs — Cloudscape [service dashboard](https://cloudscape.design/patterns/general/service-dashboard/) · Cloudscape [dashboard items](https://cloudscape.design/patterns/general/service-dashboard/dashboard-items/) · Cloudscape [details page as a hub](https://cloudscape.design/patterns/resource-management/details/details-page-as-hub/) · Stripe [Dashboard basics](https://docs.stripe.com/dashboard/basics) · Pencil & Paper [dashboard patterns](https://www.pencilandpaper.io/articles/ux-pattern-analysis-data-dashboards).
Cognitive load — NN/g [dashboards](https://www.nngroup.com/articles/dashboards-preattentive/) · NN/g [minimize cognitive load](https://www.nngroup.com/articles/minimize-cognitive-load/) · NN/g [complex applications](https://www.nngroup.com/articles/complex-application-design/) · NN/g [customization vs. personalization](https://www.nngroup.com/articles/customization-personalization/).
First run — GOV.UK [task list](https://design-system.service.gov.uk/components/task-list/) · GitLab Pajamas [empty states](https://design.gitlab.com/patterns/empty-states).

See also: [standards/page-types.md](standards/page-types.md) ·
[standards/page-anatomy.md](standards/page-anatomy.md) ·
[standards/dashboard-and-charts.md](standards/dashboard-and-charts.md) ·
[standards/role-simplification.md](standards/role-simplification.md) ·
[standards/navigation-ia.md](standards/navigation-ia.md) ·
[examples/admin-hub-page.md](examples/admin-hub-page.md)
