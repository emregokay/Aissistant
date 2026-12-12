# Approval inbox

> Template note (delete on generation): generate this doc when `backend.approvals` is true or the panel shows decisions.

The first card showed the requester instead of the request, "waiting" counted from request start, the drawer had no history, two kinds printed raw keys, and a skipped step made "2/2" reveal a hidden step.

The inbox is a work surface: a person clears it many times a day, so a row carries enough to decide.

## A row

| Part | Content |
|---|---|
| Subject | Type icon and the first three facts of the request |
| Requester | Name with unit and title |
| Live context | Balance before → after, who else is away the same days |
| History | The previous step's decision |
| Waiting since | Counted from the TASK's creation, not the request's start |

The summary is a typed contract per subject type (headline plus a details union), produced by one batched summarizer per type: one call per type per page, no N+1. A field the viewer may not see arrives as `{ masked: true }` and renders the masked placeholder. Unknown subject types get a described fallback, never a raw code; an "open record" link must resolve.

## Honest chain

HARD RULE: never print step numbers, "x/y" or "N-step flow". The engine opens fewer steps than the flow defines (no approver, signature already given), so counters lie. Print the step NAME and the WAITING person, and never promise a next approver.

A holder who cannot receive tasks is never named as holder: the row says "no approver, reroute", with a reroute action behind its own key.

## Deciding

- After a decision close the drawer and toast BEFORE refetching: refetching first left `?record=` on a task the fresh list no longer held.
- A task decided elsewhere flips to read-only with the decider's name, never silently removed while being read.
- Reject needs a reason; approve does not ([standards/critical-actions.md](standards/critical-actions.md)).
- The record's own drawer shows the decision buttons to the person whose task it is.
- An approver may read the record through the approval even when the list screen is closed to them: a server rule, with the route gated on the approval key.

## Counts

Badge, bell panel, Home and page count the same queue with one query key and one gate. "Overdue" counts the whole queue, not the page. Approvals and notifications are separate icons: a task is not a notice.

## Notifications

A notification that asked for a decision closes for every recipient when the decision is made. A list row that stays "unread" after the work is done trains people to ignore the bell.

## Empty

An empty inbox is a success state with no action.

## Anti-patterns

- "Step 2 of 3".
- A card with no facts, forcing a click per decision.
- "Waiting 12 days" counted from the original request.
- A row that vanishes while the person is reading it.

See also: [standards/critical-actions.md](standards/critical-actions.md) · [standards/notification-and-feedback.md](standards/notification-and-feedback.md) · [standards/crud-surfaces.md](standards/crud-surfaces.md)
