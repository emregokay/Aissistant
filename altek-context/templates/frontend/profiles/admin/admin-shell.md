# Admin Shell

One shell implementation lives in `src/components/layout/` and is wired once in
`src/app/` as the router layout route. Pages never re-render or restyle the shell.

## Structure

```
AppShell (flex row, min-height: 100dvh)
├── Sidebar                 # desktop: sticky column · mobile: edge drawer
└── content column
    ├── Topbar              # breadcrumb · ⌘K · bell · theme · user menu
    └── main.page-container # exactly ONE per page
```

Desktop: `Sidebar` gets `flex: 0 0 var(--sidebar-width)`; content grows naturally.
Mobile (viewport `< --bp-md`): sidebar becomes a fixed drawer sliding from the left
edge (drawer direction contract: [standards/motion-system.md](standards/motion-system.md)).

## LayoutContext

```ts
// src/lib/stores/layout.store.ts — Zustand, `isCollapsed` persisted (key "layout")
interface LayoutState {
  isCollapsed: boolean;     // desktop icon-rail state — survives reload
  isMobile: boolean;        // viewport < --bp-md (single matchMedia listener)
  mobileNavOpen: boolean;
  toggleSidebar(): void;
  openMobileNav(): void;
  closeMobileNav(): void;   // called on every route change while mobile
}
```

Breakpoints: `--bp-sm: 480px` · `--bp-md: 768px` (drawer threshold) · `--bp-lg: 1024px` · `--bp-xl: 1280px`.
HARD RULE: the JS breakpoint value and the CSS `--bp-*` tokens come from ONE source
(`src/lib/theme/tokens.ts`, mirrored in `@theme` —
[standards/design-tokens.md](standards/design-tokens.md)). Never hardcode `768` twice.

## Nav config — typed, permission-filtered

Navigation is data, not JSX: one config drives Sidebar, breadcrumb labels,
CommandPalette entries, and g-chord shortcuts.

```ts
// src/app/nav.config.ts
import type { LucideIcon } from "lucide-react";

export interface NavScreen {
  label: string;           // section label — tab or section-menu row
  to: string;              // own URL: a path or one `?key=value`
  permission?: string;     // e.g. "{{RESOURCES}}.read" — screen hidden without it
  group?: string;          // heading in a section menu
  keywords?: string[];     // what people call it, in the operator's language: the palette matches these
}
export interface NavItem {
  id: string;
  label: string;
  icon: LucideIcon;        // rendered at 18px expanded, 16px in the rail
  screens: NavScreen[];    // ≥ 2 → sections inside the page
  hub?: string;            // the entry's overview route (standards/hub-pages.md); default: first permitted screen
  layout?: "tabs" | "menu";
  shortcut?: string;       // g-chord, e.g. "g d"; only when the project keeps chords
  badge?: PendingKey;      // pending-work count, §Pending-work badge
}
export interface NavSection { id: string; label?: string; items: NavItem[] } // a sidebar group
```

What goes into the config — entry count, grouping, tabs vs section menu, the Settings hub —
is [standards/navigation-ia.md](standards/navigation-ia.md).

- Filter at render: screens by permission, then items with no screen left, then groups with no
  item left — never an empty heading. Pages read one filtered entry through `useNavEntry(id)`
  (`src/lib/hooks/`); `landingFor(can)` in `nav.config.ts` returns the first remaining entry's
  landing ([standards/role-simplification.md](standards/role-simplification.md) §7).
- An entry with a hub lists it as `screens[0]` (`label: "Overview"`, `to` = `hub`), so its tabs and
  section menu render the hub first ([standards/hub-pages.md](standards/hub-pages.md)).
- Active state: `NavLink` sets `aria-current="page"`; styling keys off that attribute.
  The section containing the active route auto-expands on load.
- Routes derive from this config; a detail or wizard route is declared `under:` a row and inherits its gate
  ([standards/access-on-screen.md](standards/access-on-screen.md)).

## Pending-work badge

The operator's first question is "what is waiting for me". An entry may declare `badge`: the count of records in the states that are somebody's job right now, defined once beside the status map. One indicator per queue: a badge or the bell, never both.

- The shell fetches on mount, on every route change, and every 120 s only while the tab is visible: nothing polls a hidden tab.
- A failed poll is swallowed and the badge keeps its last value; a first failure draws no badge. A toast every two minutes for a background counter is noise, and a failed read is never a zero ([standards/honest-data.md](standards/honest-data.md)).
- Screens refresh it after a mutation through one `refreshBadges()`, which invalidates its query. Nothing else goes into the shell's state.

## Collapse → icon rail

- Toggle animates `flex-basis`/`width` between `--sidebar-width: 264px` and
  `--sidebar-rail: 64px` over `var(--duration-slow) var(--ease-out)` (320ms) — the ONE
  sanctioned layout-property transition (user-initiated, single element, never during
  refetch); everything else follows [standards/motion-system.md](standards/motion-system.md).
- Rail mode: icon-only items with label tooltips (300ms delay); section headings
  hidden; logo shrinks to its mark.

## Collapsible sections

Section bodies animate `grid-template-rows: 0fr ↔ 1fr` — height animation without
measuring:

```css
.nav-section-body { display: grid; grid-template-rows: 0fr;
  transition: grid-template-rows var(--duration-base) var(--ease-out); }
.nav-section-body[data-open="true"] { grid-template-rows: 1fr; }
.nav-section-body > div { overflow: hidden; min-height: 0; }
```

Header button carries `aria-expanded`; open state persists with the layout store.

## Mobile drawer

- Edge-drag to open: a 20px left-edge hot zone captures `pointerdown`, stores the
  `pointerId`, and ignores every other pointer until release (multi-touch safety);
  drag follows the finger, release past 50% width → open. Drag left closes likewise.
- Closed drawer gets `aria-hidden="true"` **and** `inert`. Scrim click and `Escape`
  close; focus returns to the menu trigger
  ([standards/accessibility.md](standards/accessibility.md) focus contract).

## Sticky rules

- Desktop sidebar: `position: sticky; top: 0; align-self: flex-start; height: 100dvh;
  overflow-y: auto;` — sidebar holds, content scrolls.
- Mobile: sticky removed; `position: fixed; inset-block: 0; left: 0;` +
  `translateX(-100%)` closed, `translateX(0)` open.
- Topbar: `position: sticky; top: 0;` `--z-shell` ([standards/design-tokens.md](standards/design-tokens.md)); solid `--surface-1`.
- Side columns and section menus that can be taller than the viewport (two-column detail/edit
  pages, a settings menu): `sticky` + `align-self: start` with a computed
  `top = min(gap, scroller.clientHeight − element.offsetHeight − gap)`, re-read by a
  `ResizeObserver` on both — `useSmartSticky(ref)` in `src/lib/hooks/`. A column that fits sticks
  at the top; a taller one sticks when its end is in view.

HARD RULE: never a fixed `top` on a column that can outgrow the viewport — its lower half
becomes unreachable, and a column that ends early leaves a blank strip beside a long one.

## Page container

HARD RULE: `<main class="page-container">` appears exactly once per page, rendered by
the shell — pages supply children only. Legacy inner wrappers are neutralized:
`main.page-container .page-container { margin: 0; padding: 0; background: transparent; }`.
Inside the container the page follows [standards/page-anatomy.md](standards/page-anatomy.md):
`PageHeader` first, then `SectionCard`s — never ad-hoc wrappers.

HARD RULE: a `<main>` that scrolls is `position: relative`. Otherwise every absolutely positioned descendant (each `sr-only`
span, each `absolute inset-0` image) resolves against the initial containing block, escapes its clip and stretches the document:
22 of 70 loads had a scrolling document, and a wheel slid the shell 276 to 500 px over a blank band. A browser probe asserts
`documentElement.scrollHeight === innerHeight` on every screen at 360 to 1440 px, and that a wheel over the top bar moves nothing.

## Cold start

An SPA panel behind a session starts its session read BEFORE React renders: `startBoot(queryClient, pathname)` in `main.tsx`
prefetches into the key the shell reads, then warms the shell's counter and the landing query once permissions are known. It
only warms: no route loader, no blocked render, no page import. A device hint skips the read on the sign-in page. Do not
`modulepreload` the landing chunk: it measured slower (ready 1.23 → 1.32 s). A probe fails when the session read starts after
the route chunk. On a phone profile over HTTP/2 this moved a list's ready time from 1 583 to 1 141 ms.

## Topbar

| Slot | Contract |
|---|---|
| Breadcrumb | Built from matched route `handle.crumb` + nav config labels; last item is plain text, ancestors are links |
<!-- IF:frontend.scope_selector -->
| Scope selector | Which company the panel is working in ([standards/scope-selector.md](standards/scope-selector.md)) |
<!-- /IF -->
| CommandPalette trigger | Search-shaped button showing `⌘K`; opens the palette |
| NotificationCenter | Bell `IconButton` + unread dot; opens panel ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)) |
| Theme toggle | Switches `[data-theme]`; persisted |
| User menu | Avatar → profile, preferences<!-- IF:auth.enabled -->, sign out (`useAuth().logout()` — [standards/auth-and-security.md](standards/auth-and-security.md))<!-- /IF --> |

HARD RULE: `CommandPalette` (cmdk) is mounted in every admin app; `⌘K`/`Ctrl+K` opens
it from anywhere. Entries: nav config items + recent records + actions.

## Keyboard

The ONE listener, the palette's groups and every other key: [standards/keyboard-and-palette.md](standards/keyboard-and-palette.md). A project that keeps g-chords declares them in the nav config's `shortcut`; they stay inert while focus is in a field.
<!-- IF:auth.step_up_levels -->

A step-up prompt mounts once, in the shell, behind one controller seam ([standards/step-up-ux.md](standards/step-up-ux.md)).
<!-- /IF -->

## Anti-patterns

- Per-page sidebars or a second `<main>` — the shell owns both.
- `window.innerWidth` checks in components — read `isMobile` from the layout store.
- Menu built from hardcoded JSX lists — nav config is the single source.
- Drawer left in the DOM focusable when closed (missing `inert`).
- Animating sidebar width with `transition: all`, or any duration off the token scale.

See also: [standards/motion-system.md](standards/motion-system.md) ·
[standards/accessibility.md](standards/accessibility.md) ·
[standards/routing-and-navigation.md](standards/routing-and-navigation.md) ·
[standards/admin-ux-conventions.md](standards/admin-ux-conventions.md) · [standards/navigation-ia.md](standards/navigation-ia.md) ·
[standards/page-anatomy.md](standards/page-anatomy.md) · [standards/hub-pages.md](standards/hub-pages.md) ·
[examples/admin-dashboard.md](examples/admin-dashboard.md)
