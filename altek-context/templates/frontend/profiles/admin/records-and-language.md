# Records and language

How a record reads and how the panel talks. The owner reads these screens and is not a developer: raw action keys, ids and an upper-cased field label made rows unreadable.

## Record chrome

- A Record shows the state badge beside the `h1` and the primary on the right; more than two secondaries go in ONE "More actions" menu.
- The identifying facts sit in a surface right under the header: a card with a definition list, mirrored by the skeleton. A Record whose text is the page uses a byline instead.
- An action that affects one section sits in that section's card. A section header's action wraps UNDER its title below 768 px: beside the title it squeezes the title to single words at 375.
- One card per record with tabs per concern; tabs absent when the viewer lacks the key; the first tab is a summary whose cards open the matching tab.
- A deleted row is listed flagged "Deleted" with no link: its read answers 404.

## Identity

- People see the record number (request no, plate, document no) in tables, titles, toasts and exports. A raw UUID never shows where a number exists.
- Enum, status and lookup values render their label; where the code is operationally meaningful, show `label (CODE)`. A raw enum on screen is a bug, and a missing label fails lint instead of falling back to the code.
- A card or drawer title is the person's name, the e-mail underneath.

## Traceability

- Every derived number shows what it is "as of".
- A record produced by another record links back in its header: leave → approval and ledger entries. A mutation with side effects in another module says so in its success surface and links there. A "processed" toast with no path to what it created is a dead end for whoever explains the number tomorrow.
- Exports and printables carry a header block: entity, scope, filters, generated-at with timezone, requesting user.
- A closed period renders the surface read-only with one sentence naming the period and who can reopen it.
- A superseded value shows its validity range.

## Audit and log screens speak in sentences

ONE translation file per screen family maps action, entity, result, reason and field keys to sentences.

- An unknown value is shown AS IS, never guessed.
- Ids never show raw: a name when known, else a muted short id.
- A record link is drawn only after checking the viewer can open that screen.
- Changed fields render as a before/after list with sentence-case labels, never CSS-uppercased. Masked tokens read "(masked)"; no raw JSON.
- The date filter offers presets (Today, Yesterday, Last 7 days, Last 30 days) in the URL.
- Technical detail (check key, record id, digests) sits in a collapsed block.
- A new audit action, outbox topic or job name gets its human label in the same change. A test scans the source for every audit action and entity type written and fails on a missing label; no fallback humanises a code. An audit viewer once named 66 actions and 38 entity types by humanised code.
- Visible sentences carry no rule id, roadmap phase or provider word; the state-scan words spec fails on those tokens ([development/state-scan.md](development/state-scan.md)).

## System screens for operators

| Screen | Columns |
|---|---|
| Audit | Actor or "System", specific action phrase, entity label, summary, changed fields. Read-only |
| Outbox | Job (human label + mono topic), status (pending and processing info, sent success, failed shown as "will retry" warning, dead danger), attempts n/max, last error clamped to 2 lines, age. "Retry" only for failed or dead rows; poll 15 s |
| Jobs | Label, result, started (relative + absolute title), duration, note |

Operators found delivery failures here in the first weeks of live use.

## Time

- Relative labels are for instants only: a date-only value is always absolute. Lists show relative with the absolute value in `title`; detail headers show absolute.
- Every instant on an admin screen is formatted in ONE configured business zone (an IANA name set in the single formatter), so "02:30" and a scheduled run agree on every operator's machine. The viewer-zone formatter is fenced by `no-restricted-imports`. A spec reads every date in two zones at one pinned instant and fails on a differing word. A public-facing or personal app may choose `viewer`.

## IA smells

- A tab stacking more than 3 unrelated blocks is a hidden menu.
- One noun for two things: a screen "Departments" and a unit type "Department".
- One process spread over three sections.
- A tab's name repeated as a heading inside it.
- A second tab row inside a section: an inner switch is a segmented control of 2 to 5 options.

External links land on the relevant block; long stacks get "On this tab" jump links. Link a feature to the setting that configures it: "Not connected: Settings › X".

## Settings rows

A key-value settings tab whose rows save themselves draws each Save only when that row differs: six pale primaries hide the real one. Field width follows the value. Everywhere else, one Save per page ([standards/page-anatomy.md](standards/page-anatomy.md)).

## Failed sign-out

A failed sign-out is not a sign-out: keep the person on the page and say so. A standing condition with a deadline is a non-dismissible strip above the navbar, louder in the last 3 days: a dismissible expiry banner is closed on day one and never seen on the last day.

## Anti-patterns

- `status.toUpperCase()` as a label.
- "Record updated" with no field diff.
- A toast that says "processed".
- UUIDs in a table.

See also: [standards/admin-ux-conventions.md](standards/admin-ux-conventions.md) · [standards/page-anatomy.md](standards/page-anatomy.md) · [standards/i18n.md](standards/i18n.md)
