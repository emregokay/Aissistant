# Admin UX Conventions

Cross-cutting display rules every admin surface follows. One convention = one
implementation — pages never re-derive these locally.

## Timestamps

Time zone, relative against absolute, and how records and audit screens talk: [standards/records-and-language.md](standards/records-and-language.md).

- `< 24h` old → relative ("3h ago"); older → absolute short date. Always wrap in a
  tooltip showing the full absolute value with timezone.
- HARD RULE: one formatter — `formatTimestamp()` in `src/lib/utils/datetime.ts`,
  `Intl`-based and locale-aware ([standards/i18n.md](standards/i18n.md)). No inline
  `toLocaleDateString`/`dayjs` calls in pages.
- Tables sort on the raw ISO value, never on the formatted string.

## ID display

- Long IDs render truncated (first 8 chars + `…`) in `--type-mono`, with a copy
  `IconButton` beside them. Copy swaps the icon to a check for 1.5s and fires the
  toast wrapper ("ID copied") — [standards/notification-and-feedback.md](standards/notification-and-feedback.md).
- Never truncate inside the copied value; the button always copies the full ID.

## Status Badge tone mapping

HARD RULE: `Badge` tone comes from a status→tone map in `src/lib/theme/status.ts` —
never an ad-hoc color per page. Tones are semantic tokens
([standards/design-tokens.md](standards/design-tokens.md)):

| Tone | Status classes (map your domain onto these) |
|---|---|
| `success` | active, completed, paid, published |
| `warning` | pending, expiring, awaiting review |
| `danger` | failed, suspended, overdue, rejected |
| `info` | processing, in progress, scheduled |
| `neutral` | draft, archived, inactive |

```ts
export const statusTone = { active: "success", pending: "warning" } as const
  satisfies Record<{{RESOURCE_CLASS}}Status, BadgeTone>; // exhaustive — compiler catches new statuses
```

## Audit trail

Render as rows of **who / when / what**: actor (avatar + name) · `formatTimestamp`
value · one-line change summary. A row expands to a field-level diff table —
`field | old → new`, old value struck through in `neutral`, new in default text.
Never dump raw JSON payloads to the screen.

<!-- IF:auth.enabled -->
## Session-timeout warning

- 2 minutes before token expiry, open a `Modal` with a live countdown and two
  actions: **Stay signed in** (calls the refresh endpoint —
  [standards/auth-and-security.md](standards/auth-and-security.md)) and **Sign out**.
- On expiry with no response: sign out and redirect to login with a return URL.
- The countdown announces at 2min and 30s via the global `aria-live` announcer —
  never per-second.

## Impersonation banner

When staff impersonates a user, a full-width banner (warning tokens) pins above the
Topbar: "Viewing as {name}" + an **Exit impersonation** button. It is never
dismissible while the session is active, and the shell offsets by its height so
nothing is covered.
<!-- /IF -->

## Danger zone

Destructive settings live in a single "Danger zone" section, last on the page,
visually separated: `--color-danger` border token, muted heading, one row per action
with a plain-language consequence sentence. Each action opens `ConfirmDialog` with
type-to-confirm — the user types the {{RESOURCE}} name exactly; the confirm button
stays disabled until it matches. Details: [standards/crud-surfaces.md](standards/crud-surfaces.md).

## Table of record

Conventions for every primary list ([standards/data-table-standard.md](standards/data-table-standard.md)
owns the component contract):

- Row click opens the detail surface; the row is a real link (new-tab friendly).
- Row actions: 1 to 3 visible text actions, the rest in a labelled overflow; never a row of icon buttons ([standards/table-behaviours.md](standards/table-behaviours.md)).
- Max 7 visible columns by default; the rest ship hidden behind column visibility.
- The first column identifies the record (name/title + secondary line), never a raw ID.

## Anti-patterns

- `new Date().toLocaleString()` scattered in components — one formatter only.
- `<Badge color="green">` or status colors picked per page — use the tone map.
- Copy button that copies the truncated string.
- Delete flows without type-to-confirm on irreversible actions.
- Audit entries showing "record updated" with no field diff.

See also: [standards/data-table-standard.md](standards/data-table-standard.md) ·
[standards/crud-surfaces.md](standards/crud-surfaces.md) ·
[standards/notification-and-feedback.md](standards/notification-and-feedback.md) ·
[standards/admin-shell.md](standards/admin-shell.md) ·
[standards/i18n.md](standards/i18n.md)
