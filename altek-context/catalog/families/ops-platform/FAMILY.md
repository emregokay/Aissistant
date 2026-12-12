# Product family: Ops platform

> Template note (delete on generation): instantiated as `domain/product-family.md` per
> `catalog/README.md`. Status **in-build**: a company control plane, read paths live against real data, writes still gated.

## Identity

A control plane for one company's estate: servers, projects, environments, measurements and alerts, scheduled jobs, deployment records, audit, company records, knowledge and work. Every server it touches is a live system: a bug here does not break a demo, it breaks a customer's product. The code is held to stricter rules than an ordinary internal tool, and the panel shows MEASURED state, not records.

## When to pick this family

| Pick it | Pick something else |
|---|---|
| The screens show what a machine measured, and an action can reach production | Business records people edit all day: `erp` |
| Operators and developers, a handful of people | Customer-facing anything |

## First decisions

| # | Question | Why it cannot wait |
|---|---|---|
| 1 | Which targets may the platform never touch? | A code constant, refused by every path, before the first agent |
| 2 | Pull or push to hosts? | Pull: the backend never produces argv and has no free-text command surface. A local tool for one operator may push over SSH: [domain/ssh-reach.md](domain/ssh-reach.md) |
| 3 | What is CRITICAL, and who holds hardware keys? | Step-up levels and the four-eyes rule shape every write screen |
| 4 | Private network only? | No PWA and no service worker: a stale cache of a console lies about server state |
| 5 | What needs a founder's sign-off to run against real hosts? | Each round is approved until the policy says otherwise |

## Surfaces

| Surface | Users | Template and profile | Lane | Density |
|---|---|---|---|---|
| Panel | Administrator, operator, developer, viewer | frontend, `admin` | `altek-ui` | Dense, dark default, quiet data surfaces |
| Wall | A monitor left on all day | same app, `bare` route | `altek-ui` | Read from across a room |
| API, worker, agent gateway, AI worker | — | backend, `backend.framework=nestjs`, `backend.multi_process` | — | — |
| Host agent | — | `agent`, in a repository of its own; the read path only | — | — |
| Desktop operator tool | One operator, instead of a web panel | no template yet; context written by hand | — | Dense |

Conditions to set: `auth.scoped_roles`, `auth.step_up_levels`, `modules.realtime=sse`, `modules.data_classification`, `modules.secrets_ref`, `modules.jobs`, `frontend.time_zone=business`, `frontend.boards`, `frontend.document_editor`, `modules.ops.registry`, `.monitor`, `.vantage`, `.agent`, `.scripts`, `.deploy`, `integrations.gitlab`, `integrations.hetzner`, `integrations.healthchecks`.

## Core model

| Area | Entities |
|---|---|
| Estate | Host (state, agent, forbidden flag, serves-production flag), project, environment, service, port, DNS record, firewall rule, network path, certificate |
| Measurement | Reading by layer, alert, threshold |
| Change | Signed script catalog, pipeline spec, deployment record, scheduled job, run |
| Evidence | Hash-chained audit, security event, sensitive-access row, API access row |
| Company | People, access matrix, devices, parties, contracts, subscriptions, renewals, database inventory |
| Knowledge and work | Note (versions, class), decision (append-only), work item, board, sprint |

Host state: pending → active ⇄ quarantined → retired. Job run: pending → running → succeeded, failed, cancelled, timed_out.

## Screens

| Family | Screens | Page types |
|---|---|---|
| Home | Attention card, KPI tiles, section cards with a live line, activity | Hub |
| Servers | Overview, host list, agents, scripts, wall; host Record with its measurement ladder | Hub, List, Record, Report (bare) |
| Projects, inventory | Projects with a renewals calendar; environments, services, ports, certificates, DNS, firewall, paths | List, Report, Record |
| Change | Deployments (read-only records), scheduled jobs and runs | List, Record |
| Audit | Ledger, security events, sensitive access, API trail, chain report | List (cursor), Report |
| Knowledge, work | Notes and decisions, board and items | List, Record, Editor |
| Settings | Access, company records, system (outbox, locks, integrations, thresholds), account | List, Settings, Wizard |

Full rules for measurement, the wall and dangerous surfaces: [domain/measured-state.md](domain/measured-state.md).
The backend's half, one doc per part: [domain/registry.md](domain/registry.md) · [domain/monitoring-and-outcomes.md](domain/monitoring-and-outcomes.md) · [domain/external-vantage.md](domain/external-vantage.md) · [domain/agent-protocol.md](domain/agent-protocol.md) · [domain/scripts-and-command-policy.md](domain/scripts-and-command-policy.md) · [domain/deployments.md](domain/deployments.md).

## UX rules of this family

- **Unknown is grey.** Every number carries its age. Failure is never success. Error, empty and not measured are three different things.
- **A permanent band over production.** Not a badge, never dismissible.
- **A closed lock is a banner**, with read-only controls, never greyed buttons.
- **No undo toast.** Typed confirmation, a trash with audited restore, reversal by an opposite write.
- **No optimistic write** touches a host, a lock, a secret or a role.
- **A palette whose actions open wizards and never run.** No free-text command box anywhere; a test holds it.
- **The first impression is measured:** the first table row above the fold on every list.

HARD RULE: a forbidden target appears as a row with a neutral "Forbidden" badge, is offered in no picker, shows no measurement, never looks "down", and reaching it from any path is refused with a CRITICAL security event.

## Integrations and compliance

| Topic | Consequence |
|---|---|
| Source control, cloud provider | Read-only clients whose verb set is `{GET}`: [integrations/gitlab.md](integrations/gitlab.md), [integrations/hetzner-cloud.md](integrations/hetzner-cloud.md) |
| Dead-man pings | The verifier of the verifier, on another host: [integrations/healthchecks.md](integrations/healthchecks.md) |
| Independent vantage | TLS, DNS, provider facts measured from outside; its layers are never `failed`, only `not_measured` with a reason |
| Evidence | Tamper-evident chains with an external verifier; "unmeasured is never compliant" |

## Build order

1. Identity, step-up, audit, the fences. No host contact yet.
2. Registry, read-only: inventory on screens.
3. Measurement with a learning window: record without delivering for 7 days per host.
4. Records of change, read-only.
5. Writes, one gated class at a time.
6. Knowledge, work, AI last.

Deployment and the agent go last; every earlier slice must work with no server touched.

## Anti-patterns

- A green tile for zero.
- A chart drawing a failed reading as 0.
- A host's own claim merged with the outside measurement into one number.
- A "Run command" text box.
- A service worker on a console.
