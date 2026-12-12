# Feed ingestion

> Template note (delete on generation): generate this doc when `backend.domain_pipeline` is true and the pipeline reads outside sources on a schedule.

News, listings, partner files.

Feeds fail one at a time, repeat themselves and arrive newest first.

## Shape

- One adapter per source kind returns normalized entries and never writes. Everything downstream is source-blind.
- One entry point inserts, links and publishes. No job or adapter writes or publishes on its own.

## Rules

| Concern | Rule |
|---|---|
| Isolation | Sources run under `Promise.allSettled`, entries under try/catch: one failing feed never blocks another or the job |
| Fetch | `AbortSignal.timeout(15_000)`, a User-Agent, at most 50 items |
| Dedupe | Inside the batch first, since some feeds repeat a guid in one response; then on unique `(sourceId, externalMessageId)`. A duplicate is not published or notified |
| Order | Process oldest first |
| Last fetch | Stamp the source's last-fetch time before fetching, so a hanging source is not retried in a tight loop |
| Links | Entity links are rows with `origin`, `relevance` 0 to 100 and `isPrimary`, and one path updates them with the entry |
| Downstream | New rows trigger the next analysis directly; a poll over the whole table does not |

The same story from two feeds is still two rows and two paid analyses. Decide per project whether that matters before adding a cross-source key.

## Anti-patterns

- An adapter importing the database.
- A batch aborted by one malformed entry.
- A demo row reaching the pipeline ([operations/scripts.md](operations/scripts.md) §Safety rules).

See also: [integrations/outbound-client.md](integrations/outbound-client.md) · [jobs/scheduler.md](jobs/scheduler.md)
