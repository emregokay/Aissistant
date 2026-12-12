# Cloud provider reads (Hetzner Cloud API)

> Template note (delete on generation): emitted when `integrations.hetzner` is true. No project has shipped this client yet: the API facts were checked against the provider's OpenAPI document on 2026-11-04, and the client rules are a design written for the first one.

The jobs role reads the Hetzner Cloud project from outside every host: what a compromised host cannot lie about. Three resources: servers, firewalls, snapshots. The backend never writes to the provider: no server create, no firewall change, no snapshot, no reboot. Those stay a person's actions in the console, and the panel shows the difference, not a button.

HARD RULE: the client's verb set is `{GET}`, and a fence test asserts it.

## Auth & config keys

| Key | Layer | Note |
|---|---|---|
| `HETZNER_TOKEN_REF` | `.env`, the role that runs jobs | names the token: a credential reference or a `0400` key file ([security/data-classification.md](security/data-classification.md)); resolved inside the client, never logged |
| `integrations.hetzner.enabled` | runtime config | kill switch, default `true`; a change is audited |
| expected values | the inventory | what the provider is compared against: the inventory is the expectation, the provider is the measurement |

The token is created with permission `Read`, which performs GET only; `Read & Write` also performs DELETE, PUT and POST. The API has no route that reports a token's permission (checked 2026-11-04), so a write token cannot be refused automatically: the person registering it states the permission, the reference records who said so, and the verb fence above holds whatever the token could do.

## Client location

`src/infra/hetzner/hetzner.client.ts` (`#infra/hetzner`), on the [outbound client](integrations/outbound-client.md). Base URL `https://api.hetzner.cloud/v1`; header `Authorization: Bearer`. Pagination follows `meta.pagination.next_page` with `per_page=50`, the maximum (the default is 25); `null` ends the walk. The `Link` header is deprecated and removed on 2027-04-01: never read it.

| Method | Endpoint | Normalised fields |
|---|---|---|
| `listServers()` | `/servers` | `id`, `name`, `status`, `public_net`, `private_net[].network`, `image`, `created`, `labels` |
| `listFirewalls()` | `/firewalls` | `id`, `name`, `rules[]` (`direction`, `protocol`, `port`, `source_ips`, `destination_ips`), `applied_to[]` |
| `listSnapshots()` | `/images?type=snapshot` | `id`, `description`, `created`, `created_from.id`, `image_size`, `status` |

- `status` of a server is `running`, `off`, or anything else (`initializing`, `starting`, `stopping`, `deleting`, `migrating`, `rebuilding`, `unknown`), kept as it came.
- `applied_to[]` holds `server` entries and `label_selector` entries whose `applied_to_resources` name the servers. Read both, or a firewall attached by label looks absent.
- A snapshot counts only with `status = available`. One with no `created_from` belongs to no host, and is shown, not guessed.

Each list is cached for 300 s through the cache facade, namespace `integrations:hetzner` (part: the resource), so two jobs in the same window share one read. Only the role that runs jobs calls the provider.

## What the readings feed

| Reading | Rule |
|---|---|
| Server status and presence | A server the inventory lists and the provider does not, or the reverse, is a `warn` finding. With an enrolling agent, an attempt from a host the provider does not list is CRITICAL |
| Private network membership | A host reachable only through a private network must be listed in that network |
| Firewall rules applied to the host | Expected: the declared rules of that host. The answer is stored as observed rows; any extra, missing or widened rule is `crit`, and unreadable is `unknown`. The difference is stored rule by rule, never as a boolean |
| Newest snapshot age per server | `warn` older than 7 days, `crit` older than 30, `unknown` with no snapshot or no reading. A snapshot is not a database backup; that row is measured apart ([operations/backups.md](operations/backups.md)) |

<!-- IF:modules.ops.registry -->
A forbidden target appears in the provider's answers like any other server. The client drops it by the code constant before anything is stored: no reading, no finding, no job (`domain/registry.md` §Forbidden targets versus quarantine).

<!-- /IF -->
## Rate limits & budget

The provider allows 3 600 requests per hour per project, not per token (checked 2026-11-04); the client caps itself at 100 per hour through the rate-limit service with key `integration.hetzner`. Over the limit it answers `429` with `RateLimit-Limit`, `RateLimit-Remaining` and `RateLimit-Reset`, a UNIX time: wait until that time, count one breaker failure and return `timeout`. The planned cadence stays under 10 % of the cap, with a second page or two included.

## Sync / background jobs

| Job | Cron | Calls |
|---|---|---|
| `hetzner.snapshot-age` | every 6 h | `listServers`, `listSnapshots`: one measurement per server, `value: null` on failure |
| `hetzner.compare` | hourly | `listServers`, `listFirewalls`: the membership check and the firewall difference |

The role that serves HTTP reads the stored measurements, never the provider.

## Failure modes

| Condition | Effect |
|---|---|
| API unreachable, breaker open | measurements `unknown` with the outcome; the rows say "not measured" with the last `measuredAt`; one miss opens nothing |
| `401`, `403` | `auth_error`, a security event `INTEGRATION_AUTH_FAILED`, the reference surfaces for rotation |
| Answer shape changed | `bad_output`: the schema parse of the response fails; re-recording the fixture catches it before a release |
| Kill switch off | `forbidden`; the rows say "not measured: provider integration disabled" |

## Admin endpoints

`GET {{API_BASE}}{{ADMIN_PREFIX}}/integrations` answers per the status row of [integrations/outbound-client.md](integrations/outbound-client.md). The screens that own a reading show it with its age.

## Anti-patterns

- Any `POST`, `PUT` or `DELETE` to `api.hetzner.cloud`, including "just a snapshot".
- Treating `running` as healthy: it is one layer of the outside view, not a health verdict.
- Comparing the provider against what a host claims, instead of against the inventory.
- Reading only the `server` entries of `applied_to`.
- Waiting on `Retry-After`, which this API does not name; following the `Link` header.

See also: [integrations/README.md](integrations/README.md) · [integrations/outbound-client.md](integrations/outbound-client.md) · [operations/backups.md](operations/backups.md) · [security/secrets-management.md](security/secrets-management.md)
