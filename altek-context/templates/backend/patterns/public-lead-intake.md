# Public lead intake

> Template note (delete on generation): generate this doc when `frontend.lead_capture` is true.

Every lead site rebuilds this, and order matters: traps before the paid check, the check before the write.

## Order of work

| # | Step | Rule |
|---|---|---|
| 1 | Bot trap | Honeypot filled, or fill time missing or < 2 500 ms → answer 201 with a fake reference, store nothing, log the reason |
| 2 | Bot verification | Token verified server-side, after the trap and before any write. Off when the secret is empty; vendor unreachable → 503 in production, pass elsewhere; boot refuses the vendor's test secret in production; vendor error codes never reach the client; token single-use, never logged |
| 3 | Phone | Parsed with full-metadata libphonenumber, stored E.164 |
| 4 | Uploads | Only when an admin switch allows |
| 5 | Duplicate window | Same phone within 2 minutes joins the existing lead (attach files, add a note), and returns that reference and the submitter's own first name |
| 6 | Write | One transaction: lead, consent evidence (literal `true`, policy version, timestamp), attribution, IP hash, status history, outbox rows |

## Attribution

Store verbatim: `utm_*`, `gclid`, `fbclid`, `msclkid`, referrer, landing page, page URL, visitor id (8 to 64 url-safe characters), device. Strings ≤ 255, URLs ≤ 1024.

Click events (chat, phone, mail) record the same attribution with a channel-prefixed reference.

## References

Use the alphabet `23456789ABCDEFGHJKLMNPQRSTUVWXYZ`, because it is read aloud on the phone. Redraw on a unique clash, at most 3 tries.

## Choices with a default

| Choice | Default | Alternative that shipped |
|---|---|---|
| Reference | The alphabet above | A gap-free yearly counter, which reveals volume: only when the brief accepts that |
| Duplicate window | Same phone within 2 minutes | E-mail plus type, where phone is optional |

## Consent

Marketing consent is its own unticked opt-in: default false, and false without an address. Consent evidence is stored with the policy version it was given under.

## Budgets

| Action | Budget |
|---|---|
| Submit | 6 per 600 s per IP hash |
| Upload | 20 per 600 s |
| Click event | 60 per 60 s |

Strip U+0000 from every incoming string. Logs carry the reference, never the person; request logs carry the path without the query string.

## Sensitive files

When intake accepts personal documents: private storage, type by magic bytes, images re-encoded to drop EXIF and GPS, an upload token valid 24 h, unattached files purged hourly, per-lead file cap.

A HEIC cannot be re-encoded by prebuilt `sharp`: [infrastructure/file-storage.md](infrastructure/file-storage.md).

## Erasure

Erasure anonymises in one transaction and keeps the row for statistics and the consent evidence: name → placeholder, contact fields, message, IP hash, visitor id and referrer → null, notes and attachments deleted, marketing consent false.

A figure or list that asks someone to ACT leaves erased records out: open pipeline columns, list, board, bell, "awaiting reply", export. A figure that says what ARRIVED or how a request ended keeps them. List and export take an additive `includeAnonymized`, default false, with one rule per read in the repository: 250 erased rows once held the bell and the first column at 100, and nobody can ever answer them.

## Staff surfaces

Lists show counts to everyone but names only to roles holding the read key. Exports are capped, formula-guarded ([security/http-security.md](security/http-security.md)), audited. Staff mail carries reference, first name, country, topic, locale and source only.

## Anti-patterns

- Verifying the bot token before the honeypot: it spends money on bots.
- Telling a bot it failed.
- A pre-ticked marketing box.
- An attribution rewrite on the second touch.

See also: [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) · [security/rate-limit.md](security/rate-limit.md) · [integrations/README.md](integrations/README.md)
