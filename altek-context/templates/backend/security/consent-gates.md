# Consent gates

> Template note (delete on generation): generate this doc when `modules.consent` is true.

A person's consent per purpose decides what the system may read, process or send.

A consent that only a form records protects nobody. The gate makes it true, and where the gate stands decides what a refusal reveals.

## The record

One row per purpose and text version. A withdrawal sets `withdrawnAt`; a new grant is a new row; the latest row of a purpose decides. A row on a superseded required text version fails the gate. There is no boolean on the person.

## The gate

HARD RULE: the consent gate is the first call of the service method that reads or writes the data it protects, before any repository call touches that table. Controllers and mappers never check consent.

Order on a read:

| # | Step | Refusal |
|---|---|---|
| 1 | Permission | 403 |
| 2 | Reach | 404, so a 403 never confirms a person exists |
| 3 | Consent | 403 `CONSENT_REQUIRED`, `details.consent` = the purpose, listed in `DETAILS_EXPOSED_IN_PROD` |
| 4 | Data | |
| 5 | Sensitive-read row | A read refused at consent writes no row |

- A withdrawal closes every gate of that purpose at once, for everyone who could read the data.
- Declining one purpose never refuses another service.

## Tests

Every gated path runs the matrix: no consent, withdrawn, old text version. A single happy-path check proves none of them.

## Anti-patterns

- A consent check in a controller, a mapper or a query filter.
- Consent checked before reach.
- A `consentGiven` column.
- A read log row for a read that was refused.

See also: [backend/services.md](backend/services.md) · [standards/error-handling.md](standards/error-handling.md) · [security/http-security.md](security/http-security.md)
