# Access on screen

Nothing leaked server-side, yet the product gave a plain employee the impression of an HR role. Permission mistakes show up as menus, cards and first-person headings.

## Own against others

A permission can be held for ONE's OWN record or over ANY record. An employee's own-leave grant satisfied a bare-key check, so the whole HR panel appeared in the menu; after the menu was fixed, the same trap came back one layer down in a dashboard block.

HARD RULE: every nav group, route, dashboard block and card that shows OTHER people's records is gated on the any-records form (`canForOthers(key)`), never on the bare key. Declare it once per nav GROUP with a required `aboutOthers: boolean`, no default: a per-item flag is forgotten on the fifty-first item.

- The route guard derives from the same field, so a typed URL cannot outrank the menu.
- Test: a fixture holding only own-record grants sees no group, route or block about others, and a hand-typed URL renders the same screen as an unknown path.
- Personal-workspace areas stay visible when an administrator's rail is narrowed.

## First-person screens

A query behind a first-person surface ("My requests", Home) passes the caller's own subject id as a REQUIRED positional argument; `null` disables the query. Never rely on the server to narrow by the caller's grant: it narrows only for own-record grants. "My leave requests" listed the whole company for managers, under a first-person heading.

## Routes derive from the menu

The route table is DERIVED from the nav config: one route per menu row, gated by the same rule the row is filtered by.

- Detail and wizard routes are declared `under:` a menu row and inherit its gate; an orphan throws at module load.
- A route reached by notification recipients who lack the row's key declares its own `gate:`.
- A section row over separately gated tabs uses the UNION of keys, and each tab carries its own; a test keeps the lists equal. A row gated on its first tab locked admins out of their own jobs tab.
- Every menu item needs a permission: one ungated item hands out a whole panel.

## Modules

An entry is ABSENT until its module is enabled: no greyed row, no "coming soon", no link to a 404. Two gates, both open: the BUILD flag, which flips in the task that adds the routes, and the server's `modules` list in the session. When either is closed: no sidebar row, no section, no hub card, no palette item, no request, and the address answers not-found. A key holder on a module switched off for this installation gets "this screen is off in this installation".

A sidebar entry whose sections are all closed to the caller is not drawn.

## Money and sensitive fields

Decide visibility BEFORE building, as a table of role × screen × field. "Unit heads must not see their unit's spend" meant removing two screens, one budget section, one key, menu rows, API clients and amounts in notification text.

1. A field carrying money (amount, price, budget, cost, balance) has its own read permission. A general read key that silently carries money is a finding.
2. A role that must not see spend gets no screen for it, not an empty one: remove the page, menu row, card, and the amount in notification text.
3. Reading a list does not imply exporting it.
4. A masked value is a visible placeholder and is absent from the payload ([standards/personal-data-on-screen.md](standards/personal-data-on-screen.md)).
5. The same number is not repeated in two blocks.
6. Verify the matrix with real role accounts in the browser.

A test lists, per key, who holds it; a new money-bearing key fails until the matrix is updated.

## Denied routes

Default: a missing permission renders the same not-found screen as an unknown URL, which confirms nothing. Alternative for internal panels where the person should ask: a no-access screen naming the permission. Record the choice in [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md). A deep link without permission never mounts the form.

## Palette and titles

Palette results, quick actions and tab titles name a screen only if that person's menu holds its row, parent gate included, and fail CLOSED when the menu set is missing. A test resolves every quick action's route to a gated route. The palette once offered a screen the not-found page hides.

## Anti-patterns

- `can(key)` on a block about other people.
- A dashboard card showing a company-wide count to a self-scoped holder.
- `row.permission ?? true`.
- A menu row leading where another row already leads.

See also: [standards/role-simplification.md](standards/role-simplification.md) · [standards/admin-shell.md](standards/admin-shell.md) · [standards/navigation-ia.md](standards/navigation-ia.md)
