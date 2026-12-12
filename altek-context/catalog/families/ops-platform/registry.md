# Registry: hosts, projects, environments, the network inventory

> Template note (delete on generation): backend tree only. Emitted when `modules.ops.registry` is true; every other `modules.ops.*` part keys on it.

The inventory every other part keys on: a server row is the target of a job, a service row owns a health contract, a port row is what a listening socket is compared against. The registry records intent and never reaches a host. What a host really does is measured ([domain/monitoring-and-outcomes.md](domain/monitoring-and-outcomes.md)), and talking to a host is the agent's job ([domain/agent-protocol.md](domain/agent-protocol.md)).

## Data model

Every row carries `id` (uuid v7), `version`, timestamps, `source_ref` and `source_date` (the seed's document and its date; null for a row made on screen), and a `data_class` that is stamped, never input: `INTERNAL`, or `CONFIDENTIAL` on `firewall_rules` and `network_paths`, pinned by a CHECK. Every table but `servers` is soft-deleted; no process role holds DELETE on any of them.

| Table | Key columns | Notes |
|---|---|---|
| `servers` | `alias` (unique, the identity, never changes), `roles[]`, addresses, `serves_production`, `forbidden`, `state`, `state_reason`, the agent's pin and last poll, the mirrored write flag | one row per host, retired by state and never deleted; address columns are `CONFIDENTIAL`, in the detail read only, and never in a doc, fixture or log line |
| `projects` | `key`, `number`, the repository path, `health_contract_shape` | `key` is the estate-wide project key |
| `environments` | `project_id`, `kind` = `dev` \| `demo` \| `stage` \| `prod`, `server_id` | a customer product's production may live on the customer's own host |
| `services` | `environment_id`, `role` = `api` \| `frontend` \| `worker` \| `cron` \| `extra`, `health_contract_shape`, `deploy_source` = `pull` \| `bare-push` \| `bundle`, `egress_dependencies[]`, `process_user` | only `pull` can ever be deployed from the platform ([domain/deployments.md](domain/deployments.md)) |
| `port_allocations` | `server_id`, `service_id`, `port`, `bind`, `legacy`, `legacy_reason` | no role column: the role is the service's |
| `domain_certificates` | `fqdn`, `role`, `environment_id`, `service_id`, `issuer`, `expires_at`, `last_checked_at`, `external` | scheme below |
| `dns_records` | `name`, `type`, `value`, `ttl`, `expected_server_id`, `synced_at`, `drift` | a zone-synced row is read-only: 422 `SYNCED_ROW`; the platform never writes DNS |
| `firewall_rules` | `server_id`, `layer`, `direction`, `proto`, `port`, `src_cidr`, `dst_cidr`, `source` = `declared` \| `observed` | an observed row is read-only: 422 `OBSERVED_ROW` |
| `network_paths` | `src_server_id`, `src_cidr`, `dst_server_id`, `dst_port`, `proto`, `purpose`, `approved_by`, `expires_at` | the access matrix, below |

## Servers and their state

`PENDING` (requested) → `ACTIVE` (approved) ⇄ `QUARANTINED`, and `RETIRED` is terminal. A row is created or imported `PENDING` with a null pin. Transitions are hand-written service methods, never generic CRUD; any other transition is 422 `INVALID_STATE_TRANSITION` ([patterns/state-machines.md](patterns/state-machines.md)). Each needs a reason of at least 10 characters and writes its audit row and security event in the same transaction.

| From | To | Effect |
|---|---|---|
| — | `PENDING` | no pin; no agent request is accepted |
| `PENDING` | `ACTIVE` | enrollment approval writes the pin ([domain/agent-protocol.md](domain/agent-protocol.md)); a forbidden alias is refused |
| `PENDING` or `ACTIVE` | `QUARANTINED` | next poll 403, queued jobs cancelled, the host reads `unknown`. `PENDING` is included because a suspect host must be kept from enrolling |
| `QUARANTINED` | back | to where its pin puts it: `ACTIVE` with a pin, `PENDING` without. A changed fingerprint takes re-enrollment, never reactivation |
| any | `RETIRED` | pin cleared; ports, services and paths kept as history; its address is free again; no way back |

## Forbidden targets versus quarantine

`#constants/forbidden-hosts` exports `FORBIDDEN_HOSTS`: aliases only. No address of a real host lives in a committed file; addresses reach the database through the local seed alone, and from there every other host is refused them.

HARD RULE: `isForbiddenHost()` is consulted before any contact with a host, by the job queue, the measurement planner, the outside view and the script dry-run, also for a forbidden host named inside a value. A hit is 403 `FORBIDDEN_HOST` plus a CRITICAL `FORBIDDEN_HOST_ATTEMPT` event in its own transaction, never a silent skip.

- The `forbidden` column mirrors the constant three ways: a CHECK (`forbidden` equals the alias list, and a forbidden row stays `PENDING` with no pin), a boot check in both directions whose mismatch refuses the boot, a unit test pinning the two lists.
- A forbidden row is frozen for the API: every PATCH and transition is refused as above. Only the operator's seed may correct its inventory columns, never its state.
- A job that plans targets excludes forbidden rows and counts them. A plan's exclusion is not a contact attempt, so it raises no event every five minutes.

| | Quarantine | Forbidden |
|---|---|---|
| What | One DB write on `servers.state` | A code constant |
| Scope | One host's agent path | Every path, the outside view included |
| Ended by | An operator | A dated decision plus a reviewed change |

## Schemes: validated by recomputation

An estate keeps its own numbering. What is fixed is that a derived identifier is recomputed and compared, never typed and trusted.

- **Ports.** A pattern such as `<env><project><role>`, one digit for the environment, two for the project number, one for the role, with `extra` services on their own slots. Workers and crons that never listen still get a number, so unit and log names follow one pattern. The validator names the expected port on a mismatch, unless `legacy = true` with a reason of at least 10 characters (a listener older than the scheme, shown with a badge). Uniqueness among alive rows: `(server_id, port)`.
- **Domains.** One name per environment, project and role, such as `<project>[-api|-panel][.<env>].<company domain>`, production without the environment label. One wildcard per environment means adding a project touches no DNS. `external` takes any name outside the company's domain. A DNS row that points at the wrong host is `drift = true`.

HARD RULE: `port_allocations.bind` is `127.0.0.1`. The reverse proxy is the only process listening on a non-loopback address.

## The access matrix

Where a private network has no segmentation, every host reaches every other host's private address and the per-host firewall is the only partition. `network_paths` is the declared truth of who may reach what.

HARD RULE: `network_paths.src_cidr` is one host (`/32`, `/128`), and one of its source server's own addresses when one is named; any wider prefix is `VALIDATION_ERROR`, and so is a declared firewall source that is a private block.

- Every path names a purpose, the person who wrote it and an optional `expires_at`; an expired path shows `warn` until removed.
- The control-plane host never appears as a source toward a database port: the backend has no path to any product database.

## Import from a local seed

One script reads ONE local JSON seed and upserts by natural key: servers by alias (new rows `PENDING`), projects by number, then environments, services, ports, certificates, DNS records, firewall rules and paths.

- `forbidden` and `state` come from the code, never from the file.
- It prints counts (created, updated, unchanged), never a value, and it is idempotent. `--dry-run` rolls back.
- The committed example holds documentation values only (RFC 5737, `example.com`) and is the import test's input.
- After the import the registry is the source and the seed is history.

## Routes

Routes are resource-first: `/servers`, `/projects`, and the catalog-like tables under `/registry/<key>`. Keys are `registry.<resource>.read` and `.write`, plus `registry.server.quarantine` (HIGH) for quarantine, reactivation and retirement ([security/rbac.md](security/rbac.md)).

- Plain catalog tables use the shared list contract ([standards/list-query-contract.md](standards/list-query-contract.md)), as generic resources where the project has them ([patterns/resource-pattern.md](patterns/resource-pattern.md)). Hand-written: state transitions, the forbidden assertion, network paths, the DNS sync, the import.
- Server read models the panel calls are `GET` routes with no write path of their own: an overview, a host's services, its paths. Data another module owns is served by that module's controller; the registry imports neither the monitor nor the agent.
- A list filter that needs another module, such as `GET /servers?severity=`, becomes an id set inside the query, never a post-filter, so the page counts hold.
- Every write enqueues `registry.changed { entity, entityId, change }` on the outbox; its fan-out is an invalidation hint, never data ([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md), [infrastructure/realtime.md](infrastructure/realtime.md)).

## Anti-patterns

- `forbidden` read from the column alone: the constant is the authority.
- A `src_cidr` wider than one host; a `bind` on the wildcard address; an address in a doc, a fixture or a log line.
- Deleting a server row: retire it, because history must survive.
- A health or state field on `servers` filled by the registry itself: measurement belongs to the monitor.
- A host's real address in the committed seed example.

See also: [domain/measured-state.md](domain/measured-state.md) · [domain/agent-protocol.md](domain/agent-protocol.md) · [domain/external-vantage.md](domain/external-vantage.md) · [security/internal-controls.md](security/internal-controls.md)
