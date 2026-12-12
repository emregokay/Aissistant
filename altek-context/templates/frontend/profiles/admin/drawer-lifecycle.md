# Drawer lifecycle

A role editor opened on an unreadable role showed an empty form with Save enabled: typing a name sent an empty permission list and would have wiped every permission. Ten drawers on reload drew an empty edit form and saved it as a NEW record.

## Mounting

HARD RULE: an edit form mounts only from a loaded record.

| State | Render |
|---|---|
| Pending | Skeleton |
| Failed, or id not present | Error plus Retry, or "record not found", and NO Save button |
| A drawer waiting on its list | "Loading", never "not found" |
| Loaded | The form |

- Create and edit never share a `record ? update : create` branch that can fall through to create.
- An update that would replace a collection (permission list, members) with an empty one is refused by the API unless an explicit clear flag is sent.
- A deep link without permission shows no-permission, and the form never mounts.

## Opening

- Reset the save error on every open: a previous record's "could not save" strip showed on the next record on 11 screens.
- A drawer that stays mounted for its exit animation keys its form session by record AND an open counter, so each open reads the cache as it is then and each save sends the version the last save returned. Without it, the second save of one section answered a false 409, and putting the old text back answered "nothing to save". Test two saves in a row, and edit → save → undo → save.
- Focus the first unlocked field. A unique-field 409 lands on that field.
- A quick action that opens a form navigates with `?panel=new`; one hook reads it ONCE, opens the form only if the create button's own condition allows, and strips it with `replace`.
- A Modal opened over a Drawer can lose a field's `autoFocus` to the drawer's trap: focus one frame later.

## Closing

- A drawer renders from the LAST open record while its exit animation plays: the id leaves the URL at once, and a generic title must not flash during the exit.
- `void onSaved()`: never await the list refresh before closing or re-enabling the button. Dialogs waited for 3+ list refetches before closing.
- Every exit of a create overlay (Cancel, Escape, scrim, success) resets the form AND the mutation.
- A drawer refuses to close while pending ([standards/anchored-layers.md](standards/anchored-layers.md)).

## Discard guard

Opt-in, and required past three fields or any long text. When values differ from those it opened with, every way out (Cancel, ×, Esc, outside press, route change) asks the one shared question in [standards/versioned-writes.md](standards/versioned-writes.md).

## Peek before record

Every record link opens a 480 px drawer held in `?<resource>=<id>` (pushed, so Back closes it, also on phones) with status, owner, the main actions, filled fields only, and "Go to details". The full record is a page. A modified or middle click keeps the link's own behaviour.

A peek read is not a "view" in an audit sense unless the server says it is.

## Quick create

Enter saves and closes. Cmd/Ctrl+Enter saves and STAYS: title emptied and focused, shared fields kept. A person entering ten rows does not reopen a drawer ten times.

## Anti-patterns

- A form seeded with `undefined` while its query loads.
- A Save button under a read error.
- `await queryClient.invalidateQueries()` before `onClose()`.
- Four wordings of "discard changes?".

See also: [standards/crud-surfaces.md](standards/crud-surfaces.md) · [standards/versioned-writes.md](standards/versioned-writes.md) · [standards/write-safety.md](standards/write-safety.md)
