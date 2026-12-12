# A small panel

Two live panels shipped a fraction of what the template's admin docs present as the standard, and stayed healthy by deleting. This doc says what a small panel, ten entries or fewer and a handful of operators, may leave out.

## Negative scope

[PROJECT_MAP.md](PROJECT_MAP.md) carries "Not used, do not add without a recorded decision": second component library, direct Radix or Recharts, animation library, global store, i18n library, error SDK, test runner, each with its reason. `widget-catalog` documents the widgets its screens use plus a "Deliberately not built" list.

| Default for a small panel | Instead of |
|---|---|
| Session as a query: `['session']`, logout clears the cache, any 401 sets it to null | A store slice |
| Polling (60 s, 15 s on system screens) | A realtime channel |
| Baseline table ([standards/table-behaviours.md](standards/table-behaviours.md)) | Saved views, pinning, bulk, density |
| Sidebar row opens the first permitted section | A hub per entry: a hub exists only when the entry has a queue or KPIs |
| Lean quality tier ([development/browser-proof.md](development/browser-proof.md)) | The full test pyramid |

## Shortcuts a small team repeats all day

- Palette (⌘K / Ctrl+K and the navbar search button): Screens with keywords, Records from 2 characters, Actions that open a create form.
- ⌘S saves the record editor.
- "Assign to me" when the user cannot list users.
- Chat, `tel:` and `mailto:` actions as real anchors on every person record.
- The bell shows the count of items awaiting first action and opens the list filtered to exactly those.
- "View on site" links from rows, the editor and the sidebar, with the origin read from ONE build-time variable that makes a production build fail when missing.
- Copy buttons with labels for phone and URL.

## Staff accounts

- Admin-created accounts get a temporary password, delivered out of band: the dialog says so.
- First sign-in is a gate: the API refuses everything but password change, the shell routes to a change-password page.
- User status is derived and named in operator words: Active, Locked while `lockedUntil` is in the future, Password pending, Inactive.
- The role picker offers the top role only to the top role. Nobody can change their own role or deactivate themselves: fields locked with a reason.
- An Account page shows profile, theme, password change, and the signed-in user's permissions as human-readable badges.
- A bootstrap script creates first accounts: the password typed in the operator's terminal, never echoed or in argv.

## Client brand

A panel may carry the kit's own colours with the client's identity only in the product mark: a sanctioned, recorded choice. Otherwise the brand is seed-derived and measured.

## Admin inside a public app

When the console is a route group in the public app:

- The root router maps path globs to the two context trees.
- Admin tokens are `--adm-*` on `[data-admin-root]`, never `:root`; public routes must render identically.
- Three `no-restricted-imports` rules keep the code apart; admin session keys are namespaced; the host's global layout is path-gated off the admin prefix.

## Go-live

Seeded admin password changed, personal accounts created · a walk-through with the people who will use it daily · alt text for every media item in every language · site copy reviewed by native speakers · audit log and outbox watched for the first weeks · admin hostname HTTPS-only with IP restriction or VPN where possible, `noindex`, no source maps · contrast re-measured after any brand override.

## When it stops being small

Past about twenty screens or a second team, add what was deferred, one recorded decision at a time.

See also: [standards/simplicity-checklist.md](standards/simplicity-checklist.md) · [standards/hub-pages.md](standards/hub-pages.md) · [development/browser-proof.md](development/browser-proof.md)
