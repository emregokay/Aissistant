# Versioned writes and drafts

A refetch or a "server wins" reset silently destroys a long draft. Last write wins is not a conflict strategy.

HARD RULE: a draft is never replaced by incoming data. Every update of a row that carries `version` sends the version the screen loaded, and a 409 `STALE_VERSION` has a recovery the user chooses: never a silent retry, never a blind overwrite.

## Binding an editor

An editor binds to its record once and keeps `{ baseline, version }` in its own state; both advance only from its own save response or an explicit "load latest".

- A background, focus or list refetch never replaces the draft or the version.
- Edit overlays mount per record with `key={id}`, never `id:version`.
- A full-page editor's record query is fetched on every open (`gcTime: 0`), `staleTime: Infinity`, no focus or reconnect refetch.
- The form mounts only from a loaded record ([standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md)).

## Recovery per surface

| Surface | On 409 |
|---|---|
| Full-page editor | Warning banner: "Load the latest" (field-level diff against my input, or drops the draft after confirming) and "Overwrite with mine" (re-reads the current version, re-sends the draft) |
| Explicit-submit form | Banner inside the surface: "Get the new version" with a field-level diff, and "Copy my changes" |
| Settings card | Banner + "Reload" |
| Drawer or inline field | Error toast; the draft stays |
| Board move | Roll the card back + toast |

A write that raises the version but returns no record (204, e.g. a password reset) makes the open editor re-read the record: unchanged fields adopt the new version; changed by someone else with no local edits, take theirs; with local edits, keep the old version so the next save answers 409.

An all-or-nothing change (reorder, a set of rows) is ONE request carrying every key, never a loop of PATCHes.

Manual check: open the record in two tabs, save in one, save in the other. Banner appears, draft intact.

## Autosave

"Saved" is derived from the instant a write RETURNED, never from the debounce timer; with no instant it says nothing.

| State | Render |
|---|---|
| Pending | One owner: the mutation |
| Failed | Inline and permanent, with a Retry that stays until it succeeds. Never a toast: it expires before a keyboard user reaches Retry |
| Offline | No retry; states what is waiting on this device |
| Version mismatch | REFUSES the write and hands the decision back: keep mine, take theirs, compare |

A page that changes under an open editor updates the status, not the text. What will not survive the round trip is counted before the save and does not block; what cannot be written at all does.

## Responses and optimism

- `setQueryData` with a mutation response only when the response is the same DTO as the cached entry; otherwise invalidate the detail and list prefixes and refetch.
- Optimistic only where the client can compute the exact result and no version or validation rule can reject it: flag toggles, a label, a reorder with snapshot and rollback. A transition whose outcome the server derives (forced status, timestamps, defaults, side effects) shows pending UI and renders the refetched row.
- A success toast names the state the server RETURNED, never the value the client sent.
- A toast never claims a counterpart was notified unless that code exists.

## Idempotency

A retry sends the same idempotency key for the same body. The caller owns the key in a `useRef` and renews it only after success. A write endpoint that demands a key answers 409 from a form that lacks one, in the browser only.

## Unsaved guard

Blocks PATH changes, not `?lang` or other query changes, except a query parameter that replaces the whole form (a settings hub's `?group=`), which is ORed into the same condition. Stands down while saving and for the editor's own navigation after create or delete. Adds `beforeunload` while dirty. ONE shared question everywhere: title "Changes not saved", sentence "If you leave, your changes are lost.", buttons "Keep editing" and "Discard changes"; no screen writes its own wording.

Register ONE `useBlocker` per screen: React Router consults only the last one registered, so a second silently switches the first off. Settings with two blockers dropped dirty edits with no dialog on all 10 groups. Test: a dirty form plus a rail click, Back and the palette each open the question.

## Anti-patterns

- `reset(serverValues)` on an autosave conflict.
- `refetchOnWindowFocus` over an open editor.
- A loop of PATCHes for a reorder.
- `Saved` driven by a timer.

See also: [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) · [standards/forms-and-validation.md](standards/forms-and-validation.md) · [standards/api-client.md](standards/api-client.md)
