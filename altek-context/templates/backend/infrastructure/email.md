# Transactional e-mail

> Template note (delete on generation): emitted only when `modules.email` is true — see
> this template's `MANIFEST.md`.

Outbound mail goes through ONE `MailService` (`src/infra/mail/mail.service.ts`, nodemailer
over SMTP). Development points at a local catcher (Mailpit in `compose.dev.yml`); production
at the provider's SMTP endpoint or API.

HARD RULE: `mail.send` is called only from outbox handlers or job handlers — a request
never waits on SMTP. A new e-mail = a new outbox topic (or payload variant) + handler
([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)).

## Configuration (env — names only)

| Key | Default | Meaning |
|---|---|---|
| `MAIL_HOST` | empty | empty → mail disabled: `send` logs `MAIL_NOT_CONFIGURED` and returns; the outbox message counts as delivered |
| `MAIL_PORT` | `587` | catcher in dev (Mailpit SMTP `1025`) |
| `MAIL_SECURE` | `false` | implicit TLS (`true` for port 465); `false` = STARTTLS |
| `MAIL_USER`, `MAIL_PASSWORD` | empty | SMTP auth, sent only when `MAIL_USER` is set |
| `MAIL_FROM` | empty | the sender's bare address (`no-reply@example.com`): the env schema refuses `Name <address>`, and `MailService` sets the display name `{{PROJECT_NAME}}` |

- The transporter is created lazily once per process; there is no second transporter anywhere.
- Before go-live the sending domain carries SPF, DKIM and DMARC records — verify, do not assume.
- Major providers are retiring SMTP basic authentication (app passwords included). Record the
  provider's cut-off date here and plan the move to OAuth (XOAUTH2 or the provider's API) before it.

## Catalog — one row per e-mail

| Topic | Trigger | Recipients | Content | Deliberately NOT included |
|---|---|---|---|---|
| `mail.<name>` | which service writes the outbox row, under which condition | from settings or the record, re-read at delivery | subject line, template helper, locale source | personal fields that stay behind the login |

Rules every row states explicitly: recipients come from settings or the data, never from
request input; a disabled flag or an empty recipient list is a logged no-op; throttles
("one acknowledgement per address per 24 h") name their window and their key.

## Templates

`src/infra/mail/templates/<name>.ts` exports `{ subject, html, text }` builders.

- Every interpolated value goes through `escapeHtml`; the text alternative is always built.
- Inline styles only; the brand logo travels as a `cid:` attachment (new senders' remote
  images are blocked by several clients), with the remote URL as fallback.
- Locale comes from the record (`locale` column), falling back to `{{PRIMARY_LOCALE}}`.

HARD RULE: personal data beyond the catalog row never enters a subject or body; no
password, no long-lived token — a single-use link at most.

## Delivery semantics

- A failure throws; retry, backoff, `DEAD_LETTER` and operator requeue follow [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md).
- At-least-once: a crash after SMTP accepted the message but before `PUBLISHED` resends it. State
  per row whether that is acceptable; for one-time codes it is not — those get an idempotent
  delivery key.
- `MAIL_SENT` is logged with the subject and the recipient COUNT, never addresses.
- Bounces and complaints: provider webhook or none — this doc says which.

## Development

The catcher receives everything: SMTP `127.0.0.1:1025`, UI `http://localhost:8025`
(`.env.example` sets `MAIL_HOST`/`MAIL_PORT` accordingly). `npm run mail:preview -- --out=<dir>`
renders every template with sample data; `--to=<address>` sends through the configured SMTP.

## Adding an e-mail

1. Outbox payload with ids only; the handler re-reads data and settings at delivery, and mints any one-time token there.
2. Template builder under `src/infra/mail/templates/`, escaping every value.
3. Handler registered for the topic; recipients resolved from settings or the record.
4. Catalog row here and in the job or topic catalog.
5. Preview rendered and checked in a dark-mode client before the PR.

## Anti-patterns

- `await mail.send(…)` in a service or controller.
- Recipient addresses in logs; a second SMTP transporter; HTML assembled by string
  concatenation without escaping.
- Sending mail from a migration, seed or maintenance script.

See also: [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) ·
[standards/configuration-and-env.md](standards/configuration-and-env.md) ·
[environments/dev.md](environments/dev.md) ·
[security/secrets-management.md](security/secrets-management.md)
