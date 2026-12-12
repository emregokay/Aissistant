# Kit shell and layout

> Template note (delete on generation): instantiated as `standards/kit-shell.md`. Fixed positions settle into memory; one decision per product prevents two bars and a rail fighting.

## Geometry

`AppLayout` is a flex COLUMN of `h-dvh`: `AppNavbar` 64 px FULL WIDTH above the rail, an optional Banner row for standing conditions, then a row of `AppSidebar` (240 px, own scroll; 64 px collapsed; below 1024 px a `variant="sheet"` inside a drawer that closes on navigation) and ONE `<main id="main">`, its own scroller.

Active nav item: white text, a 2 px `--brand-on-dark` left bar, a 10 % white wash. A filled brand block on chrome is forbidden. Notifications and approvals are separate icons.

`PageShell`: `title` string is the document's only `h1` (24 px / 600), 13 px muted one-line description, actions wrap, 24 px between blocks, content max 1440 with 24 px gutters, at most ONE filled brand button per page. Before v3.37.0 header actions did not wrap and slid the page sideways on a phone: on an older tag wrap them yourself, and consider a project `Page` wrapper that places title and tabs from the nav table.

## Five navigation archetypes

ONE question picks: what is the top strip for? Two on one product means the question was not answered.

| Answer | Archetype |
|---|---|
| A place to leave from | AppNavbar + AppSidebar |
| A tool reached 200 times a day: scope, saved views, bulk, chords | OpsNavbar: never wraps, counted overflow, a selection band replaces the context band in place |
| A sentence answering "am I all right?" | LedgerNavbar: four links, one filled action, a status chip drawn even when fine, figure and as-of beside it, condenses with hysteresis |
| Hundreds of pages in modules | RailSplitNav: the rail never disappears, two navs with different labels, one tab stop each |
| A deep data hierarchy | EntityTreeNav: `role=tree`, lazy branches, windowed |

## Navigation is data, owned by the application

The kit ships only the filter: `visibleNav`, `availablePanels`, `flattenNav` once at module scope, `navItemFor`, `buildSidebarGroups(catalog, areas, alwaysVisibleAreas)`.

`NavGroup.aboutOthers` is a REQUIRED boolean: a new panel must not default to the personal side. `alwaysVisibleAreas: ["workspace"]` must be passed, or a narrowed rail silently loses the personal tools.

## Host contracts

The host satisfies structural minimums, never the reverse: `ShellIdentity` (`user.email`, optional `employee`, `scopes.legalEntities`) and `ShellPermissions` with METHODS `can`, `canForOthers`, `isModuleEnabled`. Method syntax with `this: void`, so a narrower key union stays assignable under `strictFunctionTypes`.

## Slots over imports

AppNavbar takes `companySlot`, `notificationsPanel`, `approvalsPanel`, `profilePanel`: the bar owns anchoring, the caller owns content; on phones the same content goes into a Drawer. A queue icon is drawn only when it OPENS something. On AppNavbar the search placeholder is fixed text; OpsNavbar has `searchPlaceholder`. The palette listener takes both modifiers and steals Ctrl+K on a Mac: the app listens and passes `shortcut={false}`.

Sidebar active state comes from the placement (`activeHref`), not `NavLink`, which drops `aria-current` on views.

## Sizes

Closed sets: Drawer `width` 480 | 640; Modal `width` 420 | 560 | 720; below 768 px both become bottom sheets.

## Z ladder

`--z-sticky` 10 < `--z-shell` 20 < `--z-dropdown` 40 (in-flow menus that never open inside a dialog) < `--z-launcher` 45 < `--z-overlay` 50 < `--z-modal` 60 < `--z-anchored` 65 (every portalled layer hung off a trigger) < `--z-toast` 70. A local portalled layer sits on `--z-anchored`, never on `--z-modal` (it ties, and wins only by portal order) nor on `--z-dropdown` (it opens behind the dialog).

See also: [standards/kit-lane.md](standards/kit-lane.md) · [standards/admin-shell.md](standards/admin-shell.md) · [standards/keyboard-and-palette.md](standards/keyboard-and-palette.md)
