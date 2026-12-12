# Lead work surface

> Template note (delete on generation): emitted for every CRM. Status: proven on one coordinator's panel, on a phone, all day.

## List, board, peek, record

List and board are a view toggle, never tabs. Scope All or Mine is a segmented control.

**Board.** Columns are pipeline stages. "Lost" is a drop target from any stage; "Spam" lives only in the list. Every column is its own server query, so the header count is the real total. Page 20, "Load more" + 20 up to 100; polled 60 s. A move is drawn at once and PATCHed with `{ status, version }`, rolled back with a toast on error. Read-only roles get locked cards. A column header may carry a one-line stage hint: the next check or SLA.

**Peek.** Every lead link opens a 480 px drawer held in `?lead=<id>`, pushed so Back closes it, also on phones: status and assignee, chat, call and mail actions, filled fields only, "Go to details".

**Record.** A work column (status select with an optional note and an explicit save; assignee; internal notes; a history timeline from, to, actor, note) and an info column (person card with copy buttons, files, folded Source, CRM sync with retry, open by default on failure, Consent and erase). Both columns smart-sticky. The status picker follows the server status when it changes.

## Vocabulary

Channels: `FORM`, `WHATSAPP`, `PHONE`, `EMAIL`, `WALK_IN`, `REFERRAL`, `OTHER`. Sources: form type, contact event, manual. Sync status: `NOT_CONFIGURED`, `PENDING`, `SYNCED`, `FAILED`, visible per lead with a resend. Notes are append-only. The assignee must be an active user. PATCH requires `version`. Day filters use the tenant's calendar day.

## Channel ledger

Every chat, phone or e-mail click on a public site is logged with a short reference whose alphabet drops ambiguous characters (no 0, O, 1, I; read aloud on the phone) and a channel prefix; the reference travels inside the pre-filled chat message.

The panel lists clicks (channel, page, placement, campaign, device, time), searchable by reference in mono, and lets the coordinator create a lead from a click, copying page, campaign, ad-click ids and locale. A linked click shows the lead reference as a peek link. A second submission from the same phone within 2 minutes joins the existing lead. This ties an anonymous chat back to its campaign without asking the patient anything.

## CRM adapter, when the system is not the CRM

When a provider turns no foreign webhook into a lead, deliver through its REST API from the outbox: find an existing contact by phone digits, then e-mail; custom fields created on first use by name; a lead that already has an external id is never sent again; files never sent (count and panel link in the note). Full rules: `integrations/webhooks-outbound.md` in the backend's rulebook.

## Shortcuts

"Assign to me" when the user cannot list users · chat, `tel:` and `mailto:` as real anchors · the bell counts items awaiting first action and opens the list filtered to exactly those · copy buttons with labels.

See also: [standards/boards-queues-calendars.md](standards/boards-queues-calendars.md) · [standards/drawer-lifecycle.md](standards/drawer-lifecycle.md) · [standards/personal-data-on-screen.md](standards/personal-data-on-screen.md)
