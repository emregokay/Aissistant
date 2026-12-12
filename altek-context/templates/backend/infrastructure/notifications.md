# Notifications

> Template note (delete on generation): generate this doc when `modules.notifications` is true.

Channels live in their own docs ([infrastructure/email.md](infrastructure/email.md), `infrastructure/push.md`). This one is the inbox and who gets told.

"Who gets told" bugs are silent. A wrong audience mails the wrong desk for weeks; a dispatcher nobody wired writes rows that never leave.

## Audience

HARD RULE: the event TYPE is the routing key for audience: one type per audience. A shared "expiring" type would mail vehicle inspections to HR.

Tests prove: every catalog row has at least one consumer, every event a consumer handles has a notification template, and severity values writers use pass the list filter.

## Inbox

A row per recipient from a template keyed by event type. Delivery rows need a dispatcher AND a backlog alert: rows were once written for weeks while nothing was sent.

A delivery row says what happened. `SENT` means the provider accepted. An unconfigured, mocked or recipient-less channel writes `SKIPPED` with a reason and no attempt: adapters returning `true` in log-only mode once showed `SENT` for messages nobody received, a mandatory loss notice included. The boot log lists each channel's configured state, and in production a mandatory type whose channels would all be `SKIPPED` alerts at boot.

A rule that drops a delivery too close to its subject applies to reminder and marketing classes. A transactional notice lapses only past the subject's moment: a 60-minute rule once silently dropped short-notice cancel and move notices on every channel. Test: a cancel inside the lead window is delivered.

## Closing

A notification that asked for work CLOSES for every recipient when the work is done.

| Kind | Closes when |
|---|---|
| Asks for work | The rule reads the business table's state positively: the record exists and is concluded. Never by age, never by type alone |
| Informational | On read |

- A sweep catches events nobody published.
- The sweep touches only open rows: a partial index on tenant, type and entity reference where unresolved.
- A new type that asks for work must be added to the settle rules, or it stays unread forever. A wiring test asserts every such type has a rule.

## Relay

The relay marks rows with `updateMany`: a row purged between read and mark yields zero rows and a counter, not a `P2025` that aborts the whole pass. The consumer key is (event, consumer).

## Payload

A push or mail body says what happened and where to go, with no personal data the channel does not need. A bell count comes from a query, never a counter column.

## Anti-patterns

- A hard-coded recipient in a consumer.
- A bell full of finished tasks.
- Closing by age.
- A delivery table with no one reading it.

See also: [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) · [development/fence-tests.md](development/fence-tests.md)
