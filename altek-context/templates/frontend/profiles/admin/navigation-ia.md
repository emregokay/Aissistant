# Navigation & Information Architecture

What goes in the sidebar, how an entry's related screens are laid out, where settings live and
how a record opens. The shell's mechanics (drawer, rail, topbar, sticky rules) live in
[standards/admin-shell.md](standards/admin-shell.md); URL-state rules in
[standards/routing-and-navigation.md](standards/routing-and-navigation.md).

## 1. Two levels, no more

| Level | Is | Example |
|---|---|---|
| 1 · Entry | a sidebar row named after a work area | "Orders", "Content", "Settings" |
| 2 · Section | a screen of that entry, inside its page | "Orders › Returns" |
| Record | a detail page or drawer opened from a list — not a menu level | one order |

The sidebar row opens the entry's **hub page** — its overview, not its first list
([standards/hub-pages.md](standards/hub-pages.md)); every screen the hub links to is one of the page
types in [standards/page-types.md](standards/page-types.md).

HARD RULE: no third level — group → entry → section → sub-section is forbidden. Deeper
structure is a list that opens records, never another menu.

## 2. The sidebar

| Rule | Value |
|---|---|
| Entries per role | target **8–10** for the widest role, **5–6** for a department's own rail; past about 20 rows for a top role, type-to-filter and favourites, never a ceiling that merges unrelated work |
| Entry granularity | one work area — never one table / collection per row |
| Order | by frequency of use; Settings last, set apart |
| Label | a domain noun, 1–3 words, sentence case, key word first, ≤ 20 characters |
| Groups | 2–4 plain headings, ≤ 7 entries each, **never collapsed by default** |
| Contents | destinations only — search, create, notifications and profile live in the topbar; page actions in the page header |
| Indicators | one per queue: a count on the bell OR a badge on the entry, never both |
| Active state | the entry stays marked (`aria-current="page"`) on every section and record under it |

- The nav config is the single source ([standards/admin-shell.md](standards/admin-shell.md)
  §Nav config): each entry lists its sections; permission filtering drops sections, then
  empty entries, then empty groups.
- Every screen is reachable two ways: the menu and the command palette. The palette indexes
  sections as "Entry › Section" (WCAG 2.4.5 Multiple Ways).
- A short menu is not a goal in itself: merge rows only into a concrete noun the user would
  look for — "Management" or "Tools" buckets are forbidden.
- Overflow is not a fix: Shopify truncates app navigation after 7 items behind "View more" and Carbon's
  left panel stops at two tiers and sends the rest to in-page tabs — a row that would land behind
  "More" is merged into a work area instead ([Sources](#sources)).

## 3. Sections inside an entry

| Situation | Pattern |
|---|---|
| 2–5 related screens the user does not compare side by side | **Tabs** under the page title |
| > 5 sections, or each section is its own form (settings) | **Section menu** — grouped vertical list beside the content |
| Same records, another layout (list ↔ board, table ↔ grid) | **View toggle** (segmented control) in the header — never a tab |
| A list opened from one block of a page (a landing page's slides) | **Child screen** — its own title and a back link to the entry, no tabs |
| One record | detail page or drawer from its list ([§5](#5-records-peek-before-detail)) |

- Each section has its own URL (a path, or one `?key=` value) — bookmark, share and Back work;
  old deep links keep working when screens are regrouped.
- Page header on a TABBED section: the entry's title with the section's actions beside it; the
  section's description sits under the tabs. A section-menu screen takes its section's name
  ([standards/page-anatomy.md](standards/page-anatomy.md) §Page header). A long description in the
  header pushes the actions onto their own line on a tablet.
- Tabs: 1–2 word labels in the same grammatical form; the hub first — labelled "Overview",
  opened by the sidebar row and counted in the 2–5 ([standards/hub-pages.md](standards/hub-pages.md))
  — then by frequency of use; one row that never wraps; on overflow the strip scrolls and fades
  the edge with more tabs behind it; the active tab is marked twice (colour + 2px underline);
  ≥ 44px tall.
- Section menu: plain group headings; below a content width of **52rem** (container query —
  the sidebar takes its share first) it becomes a native grouped `<select>`; it follows the
  smart-sticky contract ([standards/admin-shell.md](standards/admin-shell.md) §Sticky rules).

HARD RULE: section tabs are navigation — a `<nav>` of links with `aria-current="page"`. The
WAI-ARIA `tablist` pattern is only for panels inside ONE page. Never mix both in one row.

- Focus: moving between sections of one entry focuses the newly active tab / menu row;
  entering an entry focuses the page `h1` ([standards/accessibility.md](standards/accessibility.md)).

## 4. Settings hub

- ONE Settings entry, last in the sidebar. Everything configured once lives in it: site
  settings, structure (menus, locations, redirects), languages and UI texts, users and roles,
  system logs — not as top-level entries.
- Layout: the section menu of §3, grouped by what is configured ("Site", "Structure",
  "Languages", "Team", "System"). Each role sees only the sections it may open; an empty
  group disappears.
- Personal preferences (profile, theme, password) stay in the profile menu — never in the hub.
- The feature a setting configures links to it ("CRM not connected — Settings › CRM").
- Destructive options come last, in a visibly marked area.

## 5. Records: peek before detail

- A row in a work list (leads, orders, tickets) opens a **peek drawer** first: identity,
  status, primary contact actions, the few fields that decide the next step — and an "Open
  details" button to the full record. Open state follows the drawer URL contract
  ([standards/crud-surfaces.md](standards/crud-surfaces.md) §Drawer URL contract).
- A modified click (Cmd/Ctrl/middle) on the row link opens the full record in a new tab.
- Detail pages show only fields that have a value — never a column of "—".
- Secondary blocks (attribution, sync status, consent log) fold behind a one-line summary
  (`<details>`); a block that needs action (a failed sync) opens by default.
- Two-column detail and edit pages: both columns follow the smart-sticky contract — the side
  that ends first never leaves a blank strip beside the long one.

## 6. Responsive

| Viewport | Sidebar | Tabs | Section menu |
|---|---|---|---|
| ≥ 1024 | fixed | one row | beside the content when the content column is ≥ 52rem |
| 768–1023 (tablet portrait) | drawer | one row (≤ 7 short labels fit 720px) | native grouped select |
| < 768 | drawer | scroll + edge fade | native grouped select |

Verify the sidebar at 1024×768: every entry visible without scrolling — footer rows that
duplicate the profile menu (sign out, view site) are what pushes the last entry below the fold.

## Anti-patterns

- A menu row per table / collection ("Hero slides", "Stats", "Logos" as siblings of "Orders").
- Vague buckets: "Management", "Tools", "Other".
- Groups collapsed by default; hover-only submenus; important entries behind "More".
- Tabs for list/board, or tabs that switch panels mixed with tabs that change the URL.
- Settings screens scattered as top-level entries.
- The same link or count in two places (sidebar footer + profile menu; badge + bell).
- Plain `position: sticky` on a column that can be taller than the viewport.

## Sources

NN/g — [left-side vertical nav](https://www.nngroup.com/articles/vertical-nav/) ·
[tabs used right](https://www.nngroup.com/articles/tabs-used-right/) ·
[progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/) ·
[accordions on desktop](https://www.nngroup.com/articles/accordions-on-desktop/) ·
[top IA mistakes](https://www.nngroup.com/articles/top-10-ia-mistakes/).
Design systems — [Shopify app navigation](https://shopify.dev/docs/apps/design/navigation) ·
[Carbon UI shell left panel](https://carbondesignsystem.com/components/UI-shell-left-panel/usage/) ·
[GitLab Pajamas sidebar](https://design.gitlab.com/patterns/navigation-sidebar) and
[tabs](https://design.gitlab.com/components/tabs) ·
[Fluent 2 Nav](https://fluent2.microsoft.design/components/web/react/core/nav/usage) ·
[Apple HIG sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars) ·
[GOV.UK tabs](https://design-system.service.gov.uk/components/tabs/).
Accessibility — [WAI-ARIA APG tabs](https://www.w3.org/WAI/ARIA/apg/patterns/tabs/) ·
[aria-current](https://developer.mozilla.org/en-US/docs/Web/Accessibility/ARIA/Reference/Attributes/aria-current) ·
[WCAG 2.4.5 Multiple Ways](https://www.w3.org/WAI/WCAG22/Understanding/multiple-ways.html).
Products — [Stripe Dashboard](https://docs.stripe.com/dashboard/basics) ·
[Linear sidebar](https://linear.app/changelog/2024-12-18-personalized-sidebar) ·
[HubSpot navigation](https://knowledge.hubspot.com/help-and-resources/a-guide-to-hubspots-navigation).

See also: [standards/admin-shell.md](standards/admin-shell.md) ·
[standards/hub-pages.md](standards/hub-pages.md) · [standards/page-types.md](standards/page-types.md) ·
[standards/page-anatomy.md](standards/page-anatomy.md) · [standards/role-simplification.md](standards/role-simplification.md) ·
[standards/crud-surfaces.md](standards/crud-surfaces.md) ·
[standards/routing-and-navigation.md](standards/routing-and-navigation.md) ·
[standards/responsive-and-mobile.md](standards/responsive-and-mobile.md)
