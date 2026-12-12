# Role Simplification

How the admin UI shrinks when a capability is missing — hidden, read-only, or disabled with a reason —
so every role sees a smaller product, never an empty or broken one. NOT the nav-config filter mechanics
([standards/admin-shell.md](standards/admin-shell.md)) and NOT the EmptyState catalog
([standards/empty-states.md](standards/empty-states.md)).

## 1. Hidden, read-only or disabled

A capability is whatever an action needs — a permission, a plan tier, a record state, a prerequisite.
Decide per control; the first matching row wins.

| The user … | Treatment | Renders as |
|---|---|---|
| cannot obtain it in this UI (no permission and no request or upgrade path; module not deployed) | **Hidden** | nothing — no greyed control, no lock icon, no teaser |
| may view but not change it (view-only permission, archived record, system-managed value) | **Read-only** | the value as text or a `readOnly` field: focusable, announced, no edit affordance, no Save |
| can obtain it here (request access, upgrade plan) | **Disabled + reason + path** | the §2 reason plus one link to the request or upgrade flow |
| will meet it later (record state, quota, missing prerequisite) | **Disabled + reason** | the §2 reason naming the unblock condition |
| holds it, but the form is invalid or unchanged | **Submit enabled** | errors inline on submit; only `loading` locks it — save contract in [standards/page-anatomy.md](standards/page-anatomy.md) |

HARD RULE: a capability the user cannot obtain in this UI is hidden — never disabled, greyed, locked or
teased. Disabled means "not yet", read-only means "not yours", hidden means "not here".

- A blocked whole surface renders a §4 state — never a page of disabled controls.
- Read-only is never built from `disabled`: disabled fields leave the Tab order and render dimmed, so the
  user could not read or reach what they are allowed to see.

## 2. Disabled needs a visible reason

| Control | Where the reason renders |
|---|---|
| Button with a text label | one line of text beside or under it, wired with `aria-describedby` |
| Primary action, or a block on a whole flow | inline warning above the form or section, naming the unblock step |
| Menu item (overflow, row `⋯`) | the item's muted second line |
| Icon-only control | tooltip on hover AND on keyboard focus |
| Sidebar row, tab, section-menu row | never disabled — hidden (§1) or opening to a §4 state |

- Mechanics: `disabledReason` on `Button`, `IconButton` and menu items renders `aria-disabled="true"`
  (the control stays focusable; activation is a no-op) plus the reason. The native `disabled` attribute
  belongs only to the typed-name gate of a `ConfirmDialog`, whose reason is its "Type {name} to confirm"
  line ([standards/crud-surfaces.md](standards/crud-surfaces.md) §Delete flows); `loading` uses the same
  focusable `aria-disabled` lock ([standards/component-system.md](standards/component-system.md)).
- Copy: one sentence in one of three forms — "Available when {condition}", "Available for {constraint}",
  "Unavailable due to {constraint}". "Disabled", "Not allowed" and "You can't do this" are defects.

HARD RULE: every disabled control shows its reason as text the keyboard can reach; a tooltip alone is
allowed only on an icon-only control. A disabled control without a reason is a defect.

## 3. No empty pages — the removal cascade

Screen → entry → group removal is the nav-config filter
([standards/admin-shell.md](standards/admin-shell.md) §Nav config; Settings hub groups:
[standards/navigation-ia.md](standards/navigation-ia.md) §4). The same cascade continues into every page:

| Level | Removed when | What happens to the rest |
|---|---|---|
| Hub block — attention row, KPI tile, shortcut card | its target screen is not permitted | keeps its order and closes ranks — no gap, no lock tile, no "0" |
| Tab or section-menu row | its screen is not permitted | one screen left → no tab strip; the page shows that screen under the entry title |
| Page section (`SectionCard`) | all of its content is hidden | removed; a requestable section keeps its heading and a dense `no-permission` body with the request link |
| Header, card or row action | not permitted | no secondary is promoted into the primary slot; an empty overflow or `⋯` menu disappears |
| Table selection | 0 bulk actions permitted | no selection column, no bulk bar |
| Field or column | its view is not permitted | removed; view-only → read-only (§1) |

HARD RULE: filtering only removes — it never reorders, renames or regroups what remains; every role
meets the same relative order (WCAG 3.2.3 Consistent Navigation).

HARD RULE: no screen renders empty for a role. Holding a screen's nav-config `permission` guarantees ≥ 1
visible section, table or hub block; a role that would see nothing lacks the screen, so the screen also
leaves its hub card and ⌘K ([standards/widget-catalog.md](standards/widget-catalog.md) palette filter).

## 4. Blocked surfaces and copy

| Surface state | Render | Title (≤ 5 words, no period) | Primary action |
|---|---|---|---|
| Feature not configured; the user can configure it | `EmptyState variant="onboarding"` + setup steps | "Set up {feature}" | the first open step, by its label ([standards/hub-pages.md](standards/hub-pages.md) §First run) |
| Feature not configured; the user cannot | `onboarding` without steps, naming who configures it | "{Feature} is not set up" | none; optional secondary "Invite member to configure" |
| Plan tier too low; the user can upgrade | `EmptyState variant="no-permission"` with plan copy | "Available on {plan}" | "Upgrade plan" |

- Say why it is blocked, then what unblocks it, in ≤ 2 sentences; name who can unblock it ("Ask your
  Admin to connect payments"). A bare "You don't have access" or "Contact your administrator" is a defect.
- One primary action and at most one secondary text link; no new EmptyState variants
  ([standards/empty-states.md](standards/empty-states.md)).

<!-- IF:auth.enabled -->
## 5. Access contract

```ts
// src/lib/hooks/useAccess.ts — the ONE mapping from a capability to a §1 treatment
export type Access =
  | { mode: "enabled" }
  | { mode: "read-only" }
  | { mode: "disabled"; reason: string; request?: { label: string; to: string } }
  | { mode: "hidden" };
export interface AccessRule {
  action: Permission;                              // "{{RESOURCES}}.update"
  view?: Permission;                               // held without `action` → read-only, not hidden
  prerequisite?: { met: boolean; reason: string }; // unmet → disabled with this reason
}
export function useAccess(rule: AccessRule): Access; // reads useAuth().hasPermission + PERMISSIONS

// src/app/permissions.ts — one row per permission; `satisfies` fails the build on a missing row
export const PERMISSIONS = {
  "{{RESOURCES}}.update": { label: "edit {{RESOURCES}}", grantedBy: "{{STAFF_ROLE_A}}" },
} satisfies Record<Permission, { label: string; grantedBy: Role; requestTo?: string }>;

// src/app/nav.config.ts — derived from the filtered config, so it cannot point at a lost screen
export function landingFor(can: (p: Permission) => boolean): string | null; // null → 0 entries (§7)
```

- `useAccess` order: `action` missing → `read-only` when `view` is held, `disabled` with the request link
  when `requestTo` exists, else `hidden`; then an unmet prerequisite → `disabled`; else `enabled`.
- `<Can action>` (renders children only when `hasPermission(action)`) and `usePermission(p)` only show or
  hide — for controls whose miss is always hidden; anything that can be read-only or disabled calls
  `useAccess`. Screens ask for permissions, never roles: `hasRole()` stays in the auth layer
  ([standards/auth-and-security.md](standards/auth-and-security.md)).

HARD RULE: hiding is UX, never security — the API enforces every permission and answers 403; a hidden
button is not a protected action.

## 6. Denied deep links

Choose and record: a not-found screen, which confirms nothing and is the default ([standards/access-on-screen.md](standards/access-on-screen.md)), or `EmptyState variant="no-permission"` in place, never a redirect. The latter's content: title "No access
to {screen label}"; description "You need permission to {label} (`{id}`). Ask your {role label} to grant
it." from `PERMISSIONS`; one primary action — "Request access" when `requestTo` exists, else "Go to
{landing label}" → `landingFor(hasPermission)`. A `?panel=` deep link shows the same content inside the panel.

## 7. Landing per role

| Target | Resolves to |
|---|---|
| An entry's sidebar row | its hub — unless, for this role, the hub would hold only the shortcut card of one screen; then that screen ([standards/hub-pages.md](standards/hub-pages.md)) |
| `/` — also the post-login fallback of [standards/auth-and-security.md](standards/auth-and-security.md) | Home when the app has one; else `landingFor(hasPermission)`: the landing of the first entry left after filtering, in nav-config order — never a hard-coded feature route |
| The bare path of an entry without a hub (`/settings`) | its first screen left after filtering (none left: its first configured screen, which renders §6) — never a fixed child ([examples/admin-settings-hub.md](examples/admin-settings-hub.md)) |
| A role with 0 entries | `/` renders full-page `no-permission` naming who grants access — a provisioning defect |

These two resolutions are the only permission-driven navigations — both `replace`, both read from the
filtered nav config. Every other denied URL renders the §6 content in place.

## 8. Role-based defaults

Users rarely change a default, so each role starts on the view it works in. `roleDefaults` in
`features/<domain>/role-defaults.ts` (`satisfies Partial<Record<Role, { view?: string; range?: Range }>>`,
e.g. `"{{STAFF_ROLE_B}}": { view: "assigned-to-me", range: "7d" }`) is the only place a role picks one.

- Precedence, first present wins: URL state (`?view=` —
  [standards/data-table-standard.md](standards/data-table-standard.md) §4; `?range=` —
  [standards/dashboard-and-charts.md](standards/dashboard-and-charts.md)) → the user's own default saved
  view (`isDefault`) → `roleDefaults[role]` → the surface's built-in default.
- A role default is a starting point, never a restriction: it applies only when the URL carries no view
  state, shows as the active view name, and the unfiltered view stays one click away.

## 9. Review and test with the lowest role

"God-view" design — building and reviewing only as the most-privileged role — hides every trap above.
Review each screen first as the lowest role that can reach it, then as the highest.
`tests/role-matrix.test.tsx` runs every role fixture (MSW factories,
[development/testing.md](development/testing.md)) against every route with `handle.pageType`:

| Assertion | Catches |
|---|---|
| `landingFor` returns a route the role may open | 0-entry roles, landings on denied screens (§7) |
| a permitted route renders ≥ 1 section, table or hub block | empty pages (§3) |
| a denied route renders `no-permission` with the permission label | redirects, blank frames (§6) |
| every `aria-disabled` control has an `aria-describedby` reason | silent disabled controls (§2) |
| sidebar rows, tabs and hub blocks keep the full-access relative order | per-role reordering (§3) |

HARD RULE: a screen is done only when the role matrix passes for every role fixture — a screen checked
only as the most-privileged role is not reviewed.
<!-- /IF -->

## Anti-patterns

- `disabled` on a sidebar row, tab or section-menu row — hide it or open it to a §4 state.
- A lock icon, blurred preview or "Upgrade to see" teaser for a capability the user cannot obtain here.
- `<Tooltip` as the only reason on a text button; native `disabled` on a control that has a reason.
- Reason copy "Disabled", "Not allowed", "You can't do this" — name the unblock condition.
- An empty `SectionCard`, a "—" KPI slot for a hidden metric, a `⋯` menu with 0 items, a selection column
  with 0 bulk actions, a tab strip with one tab.
- `.sort(` on nav rows, tabs or hub blocks by role — filtering removes only.
<!-- IF:auth.enabled -->
- `disabled={!hasPermission(` — a permission miss is hidden, read-only or requestable (`useAccess`).
- `hasRole(` inside `features/`; `if (role ===` choosing a filter — `useAccess` / `roleDefaults`.
- `<Navigate` or `redirect(` in a permission guard — only `/` and a hub-less entry's bare path resolve (§7).
- `EmptyState variant="no-permission"` without the permission label and the granting role.
- `navigate("/dashboard")` after login — go to `/`, which resolves the landing (§7).
<!-- /IF -->

## Sources

Disabled, read-only, hidden — [Carbon disabled states](https://carbondesignsystem.com/patterns/disabled-states/) · [Cloudscape disabled and read-only states](https://cloudscape.design/patterns/general/disabled-and-read-only-states/).
Blocked surfaces — [Carbon empty states](https://carbondesignsystem.com/patterns/empty-states-pattern/) · [GitLab Pajamas empty states](https://design.gitlab.com/patterns/empty-states) · [Polaris empty state](https://shopify.dev/docs/api/app-home/latest/web-components/feedback-and-status-indicators/empty-state) · [Primer saving](https://primer.style/product/ui-patterns/saving/).
Roles and order — [Pencil & Paper navigation UX for SaaS](https://www.pencilandpaper.io/articles/ux-pattern-analysis-navigation) · [WCAG 2.2 SC 3.2.3 Consistent Navigation](https://www.w3.org/WAI/WCAG22/Understanding/consistent-navigation.html) · [NN/g the power of defaults](https://www.nngroup.com/articles/the-power-of-defaults/) · [NN/g customization vs personalization](https://www.nngroup.com/articles/customization-personalization/).

See also: [navigation-ia.md](standards/navigation-ia.md) · [hub-pages.md](standards/hub-pages.md) ·
[empty-states.md](standards/empty-states.md) · [admin-settings-hub.md](examples/admin-settings-hub.md) ·
[simplicity-checklist.md](standards/simplicity-checklist.md)
