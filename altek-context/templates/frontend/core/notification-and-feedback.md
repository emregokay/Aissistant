# Notification and feedback

One toast API, one routing table, one copy voice. Feedback is calm, specific, and
never duplicated.

## Single toast API

HARD RULE: the toast library (sonner) is never imported directly — every call goes
through the project wrapper.

```ts
import { toast } from "@/lib/utils/toast";

toast.success("Sponsor saved");
toast.error("Connection failed — try again");
toast.info("Sync started");
```

- `<Toaster>` renders exactly once, in the app shell. Theme-aware: bound to the
  active `[data-theme]` at runtime — hardcoded `theme` prop forbidden.
- Position and duration are fixed in the wrapper (bottom-right, 4s) — never per call.
- **Stacking limit 3:** `visibleToasts={3}`; older toasts collapse. If you need more
  than 3 at once, the flow is wrong — batch into one summary toast.

## Copy contract (subject + verb)

- Success = **subject + verb**: "Sponsor saved", "Article published". Generic
  "Success!" / "Operation completed" forbidden.
- Error = the problem + the next step when known: "Connection failed — try again".
  Raw API messages and stack traces never reach the user; append the `requestId` for
  support on 5xx/unexpected errors only — see [standards/errors-and-monitoring.md](standards/errors-and-monitoring.md).
- No exclamation inflation. Short, calm tone. Copy lives with the mutation, not in
  the wrapper.

## Channel routing

| Situation | Channel |
|---|---|
| Mutation success/failure | Toast ([standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md)) |
| Field validation error (422) | Inline field error via `setError` — never a toast |
| Page-wide state (readonly mode, maintenance, offline) | Banner — state, not event |
| Fetch error (list/panel) | `error-loading` empty state + retry — never a toast ([standards/errors-and-monitoring.md](standards/errors-and-monitoring.md)) |
| 401 | API client silent refresh + retry-once; on failure logout + ONE global toast |
| 403 | Global toast ("You don't have permission for this action.") |
| 5xx / network | Global toast ("Server error — please try again.") |

<!-- IF:frontend.profile=admin -->
- Exception — Editor and Settings pages (the page stays open): a successful save shows the inline
  "Saved · HH:MM" beside Save instead of a toast ([standards/page-anatomy.md](standards/page-anatomy.md)
  §Save contract). Drawer/Modal CRUD, list mutations and a save that leaves the page keep the toast.
<!-- /IF -->
<!-- IF:frontend.lead_capture -->
- Exception — a lead form: success replaces the form in place with a success panel and no toast
  ([standards/conversion-and-onboarding.md](standards/conversion-and-onboarding.md) §Lead capture and contact paths).
<!-- /IF -->

HARD RULE: one event = one notification. If the global API-client interceptor toasts
an error, the local mutation handler stays silent (and vice versa) — dedupe by
request, not by message text.

## Long operations and undo

- **Promise toast** for operations >3s: `toast.promise(mutation, { loading: "Exporting…",
  success: "Export ready", error: "Export failed — try again" })` — one toast that
  transitions, not three.
- **Undo toast (5s contract):** a recoverable action with no cascade and no audit meaning (archive, remove from
  a list) shows `toast("Sponsor archived", { action: "Undo", duration: 5000 })`. Perform optimistically, commit when the toast
  expires, roll back on Undo. Anything that cascades, is on record or is permanent gets a confirm instead, never an
  undo toast ([standards/widget-catalog.md](standards/widget-catalog.md) §12).

## Toasts over panels

- A press on a toast must not close the panel beneath: every overlay asks `isToastPress(event)` ([standards/anchored-layers.md](standards/anchored-layers.md)).
- The toast region is `pointer-events: none`, each toast `auto`: an empty region parked bottom-right blocked the Save button.
- On a phone, while a sheet is open, toasts go to the TOP. A fixed `id` rewrites a toast in place (batch progress 3/12 → 4/12).
- Hover OR focus pauses the countdown of every toast. Success and info 4 s, error 8 s; max 3, drop the oldest. Field validation never toasts.

## Notification rows

- A type chip keyed by the server's template key; an unmapped key reads the generic word, and the raw key never reaches the screen.
- The target resolves in order: the event's own link, then the subject reference for types whose screen the RECIPIENT can open, else none.
- Relative time with the absolute time as `title`. A notification that asks for work leaves the list for EVERY recipient when the work is done.
- The live-connection indicator speaks only after about 8 s away.

## Toast vs NotificationCenter

HARD RULE: toast = **ephemeral** (gone in 4s, no record). Anything the user may need
after it disappears — export ready, background job finished, mention received — goes
to `NotificationCenter` (persistent, badged). A toast may mirror the event, but the
NotificationCenter entry is the record. Never rely on a toast alone for delayed
results.

## Programmatic confirm

Destructive or irreversible actions use `await confirm({ title, description,
variant: "destructive" })` backed by `ConfirmDialog` — portal + focus trap mandatory
([standards/accessibility.md](standards/accessibility.md)). Browser `window.confirm` forbidden.

## Anti-patterns

- `import { toast } from "sonner"` anywhere outside the wrapper.
- "Success!" / "Error occurred" copy; exclamation marks on routine saves.
- Two toasts for one failed request (interceptor + local handler).
- Toasting fetch errors while the surface shows a blank area.
- Undo-toast on permanent deletes; `window.confirm` anywhere.

See also: [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) ·
[standards/errors-and-monitoring.md](standards/errors-and-monitoring.md) ·
[standards/empty-states.md](standards/empty-states.md) · [standards/i18n.md](standards/i18n.md)
