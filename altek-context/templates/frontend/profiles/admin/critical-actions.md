# Critical actions

"Are you sure?" tells the user nothing, and stacked confirmations train people to click through. Mistakes in a panel are not undone by a toast.

## The ladder

The first matching row wins. Risk levels come from the mirrored permission catalog, never from this table.

| Kind | Dialog | Sends |
|---|---|---|
| Destructive with cascade or on shared data (delete, revoke, quarantine, retire) | Typed name plus reason: the confirm stays disabled until the text matches exactly AND the trimmed reason reaches 10 characters | `reason` in the body |
| A write on a production target | The same dialog under the production band; a deploy types `<project>@<server>` | `reason` + proof |
| Auditable (post, reverse, balance adjustment, personal-data export, reject, role change) | Reason dialog: impact sentence, affected records, reason ≥ 10 characters | `reason` |
| Recoverable delete, no cascade | Confirm with an impact line; or a short typed WORD, not the title: a long title typed on a phone tests the thumb, not the intent | — |
| Plain delete with no audit meaning | Undo toast (5 s) where a reverse endpoint exists | — |

HARD RULE: one dialog is enough. No second "are you sure", and a step-up is identity, not a second question.

## The dialog

- An IMPACT sentence states facts and numbers: "128 lines in 3 locations will be posted", "3 services will restart on host X".
- A confirmation that shows a computed impact keeps Confirm disabled until the impact has loaded, and stays disabled if it failed.
- The reason is never optional when required, never pre-filled, never a canned select, and travels with the mutation. Do not collect a reason the endpoint cannot store.
- Reject needs a reason, since it lands in the audit log; approve does not, since the record is the reason.
- The confirm carries a verb and is never the default focus. The typed field gets focus one task after open.
- The sentence names the alternative when one exists: "the entitlement ended: set an end date instead of removing".
- Anything that outlives a request is a background job, never a dialog that spins for minutes.

## Record actions

The actions available on a record are a function of its status, declared once per area (`actionsFor(record)`) and rendered by BOTH the table row and the drawer or page footer: an action cannot exist in one place and be missing from the other. Each entry has key, label, icon, tone, `run`, a success message and, if it moves money or cannot be undone, a `confirm` whose body states what will actually happen, with a verb button ("Reject and refund").

- The matrix mirrors the backend's allowed-transition table. An unavailable action is absent.
- While one action runs, a `busyKey` (`<id>:<action>`) disables every other action of that record in rows and footer: a refund submitted twice is a duplicate refund. `finally` clears it.
- Destructive actions sit apart, far from Save. A row action stops propagation, so the row's own click does not open the drawer behind the confirmation.

## Corrections

- Corrections of posted records are a reversing entry, never a delete or an undo. A wrong write is corrected by a new write with its own reason.
- A draft never submitted is the only true delete.
- Reversed, cancelled and withdrawn records stay listed with a badge: excluded from default filters, not from history.

## A button names what it does

- A soft-delete that removes the row from lists is "Delete". "Deactivate" only changes status, and the record stays listed and restorable.
- A message that says "can be restored" ships with the restore action in the same release.
- A permanent change shows a live example and the consequence in numbers before saving: "next number 701 → 70001; numbers in between will never be used; cannot be undone".
- A toast never contains an action on a critical write. No "one-click undo" string anywhere; lint it.

## Status transitions

A record with a server-enforced lifecycle has ONE transition module per entity, mirrored from the backend, with unit tests over the full N×N grid.

- The control offers only legal targets. Terminal states render the status read-only with a reason line. Targets only the other party may set are never offered.
- Side effects the server infers (forced status, default expiry) are stated before submit, and the action is labelled by its effect: "Extend", not "Edit date".
- The confirm names the transition in words and marks final ones "cannot be undone".
- A free pipeline (CRM stages, any-to-any) is the explicit exception and relies on a status-history timeline.

An illegal action offered on screen came back as an error and read as an outage; a missing legal action silently blocked the work.

## Reviewing a proposed change

Queue, diff, decision. The queue is ordered pending-first, and an empty queue is a success state with no action. The diff groups changed, unchanged (collapsed) and unknown keys (surfaced, never hidden); arrays diff as sets; enum values go through label maps; colour is never the only signal. The dialog states how many fields will change, and decided rows render the outcome, not buttons. After a non-transactional approval, refetch both the request and the target.

## Runtime settings that change posture

Each key is its own audited write: a per-row form, a reason dialog stating the change and its consequence ("10 → 5"), in the danger tone when it LOOSENS a control, then step-up. A switch never applies on click: the click opens the dialog, and the knob moves only with the 200. A stale 409 closes the dialog, and a banner names the key.

## Anti-patterns

- A confirm whose only text is the action's name.
- A delete button with the default focus.
- `reason` pre-filled with "n/a".
- An undo toast on something that cascaded.

See also: [standards/crud-surfaces.md](standards/crud-surfaces.md) · [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) · [standards/trash-and-restore.md](standards/trash-and-restore.md) · [standards/personal-data-on-screen.md](standards/personal-data-on-screen.md)
