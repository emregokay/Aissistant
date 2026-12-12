# Site revalidation

> Template note (delete on generation): generate this doc when `integrations.site_revalidation` is true.

A server-rendered or statically cached site reads from this API.

A write tells the site what to expire. Going through the outbox gives retry and coalescing; calling the site's route from a service gives neither.

## Flow

1. A write enqueues `site.revalidate { tags }` in its transaction: deduplicated, empty lists skipped.
2. Each dispatcher tick (2 s) sends ONE request per site with the union of due tags.
3. The URL setting is comma-separated for several sites. Any failure retries for all: expiring twice is harmless.

## Request

Header `x-revalidate-secret`: its own secret, never the session or CRM secret. Body: tags only, never entity data. Timeout 10 s.

## Safety net

The site also expires every cached read after 3 600 s, so a lost revalidation heals by itself.

A release that adds a field or a copy key to a public read deploys in the order backend, migrate, site, and posts every affected tag once the backend is up: the site's data cache outlives its rebuild, and until the tag expires the new key reads as empty.

## Tags

Tag names change in both packages in one change. A new public read chooses its tag, and every write path that changes its data revalidates it. A test lists public reads against the tags written.

## Anti-patterns

- `fetch(siteUrl)` in a service method.
- A tag per record on a site with a thousand records, when a resource tag would do.
- Sharing the secret with another integration.

See also: [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) · [integrations/README.md](integrations/README.md)
