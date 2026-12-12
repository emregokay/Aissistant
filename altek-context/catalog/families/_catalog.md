# Product families

What kind of product is being built. Kit-side, never emitted. Rules: [../README.md](../README.md). Interview Q1b reads this table; a family's own `MANIFEST.md` holds its suggested defaults.

| Family | Is | Status | Surfaces | Lane | Look | Engine or spine |
|---|---|---|---|---|---|---|
| `erp` | One codebase, switchable modules, approvals, ledgers, many companies | in-build | Panel, field screens, API, worker | `altek-ui` | `quiet-enterprise` | Module manifest, approval chain, period close |
| `ops-platform` | A company control plane over live servers | in-build | Panel, wall, API, worker, agent | `altek-ui` | `control-room` | Measured state, step-up, append-only evidence |
| `ecommerce` | Direct-to-consumer store | proven | Storefront, back office, API | storefront `hand-built`, back office `altek-ui` or `hand-built` | `near-mono-retail`, `warm-console` | Cart, order state machine, hosted payment |
| `health-tourism` | Multilingual clinic site, CMS, lead pipeline | proven | Site, panel, API, worker | site `hand-built`, panel `altek-ui` | `magazine-hospitality`, `quiet-enterprise` | Generic resources, lead intake, market gates |
| `crm` | Vertical CRM on two engines | planned | Agent app, manager panel, intake forms, API, worker | `altek-ui` | `quiet-enterprise` | Engine A matching, engine B quote |
| `travel-agency` | Tours, booking, operations, per-install | planned | Storefront, back office, guide field screen, API | storefront `hand-built`, back office `altek-ui` | `magazine-hospitality`, `quiet-enterprise` | Four product kinds, departure windows, resources |
| `recruiting` | Two-sided marketplace with a moderator | in-build | Public, two panels, console, API | `hand-built` | `civic-dense` | Per-party masking, moderation |
| `corporate-site` | A company's marketing site | proven | Site | `hand-built` | `editorial-precision` | Validated content, one read boundary |
| `session-studio` | Prepaid sessions with a named provider, counted only when the client confirms | in-build | Client app, provider app, staff panel, API, worker | panel `altek-ui` | none yet | Credit ledger, availability to slots, confirmation evidence |
| `brand-showcase` | One brand's art-directed site, CMS panel and lead pipeline | proven | Site, panel, API, worker | site `hand-built`, panel `altek-ui` when Turkish | `dark-gallery`, panel `quiet-enterprise` | Generic resources, section registry, lead intake |

`none` is a valid answer: the base template alone.

## Choosing

| Signal | Family |
|---|---|
| Departments, payroll, stock, ledgers, approvals | `erp` |
| The screens show what a machine measured | `ops-platform` |
| Cart and shipping | `ecommerce` |
| Dated experiences with capacity | `travel-agency` |
| Agents, leads, deals, one trade | `crm` |
| A clinic's site with leads | `health-tourism` |
| Two parties who must not see each other's data | `recruiting` |
| A brochure with a contact path | `corporate-site` |
| Prepaid sessions, a provider's availability, a client who confirms | `session-studio` |
| A client who edits the site and works requests in a panel | `brand-showcase` |

A variant is not a family: a dental and a hair clinic are one family with two catalogs; a new CRM trade asks "engine A or B?" before anything else.

## Shared pieces

Families share more than their names suggest. Reuse before rewriting; repos are in `catalog.json` as `referenceRepos`.

| Piece | Lives in | Serves |
|---|---|---|
| Multilingual site + panel + API + worker | `health-tourism` | `travel-agency`, CRM intake, `brand-showcase` (single language) |
| Platform layer: tenancy, identity, permissions, organisation, audit | `erp` | `crm`, `ops-platform` |
| Lead intake and attribution | backend `patterns/public-lead-intake.md` | `health-tourism`, `crm`, `travel-agency`, `brand-showcase` |
| Approval chain | backend `patterns/approval-chain.md` | `erp`, `crm`, `ops-platform` grants |
| Payments | backend `integrations/payments.md` | `ecommerce`, `travel-agency` |
| Provider reads and dead-man pings | backend `integrations/gitlab.md`, `integrations/hetzner-cloud.md`, `integrations/healthchecks.md` | `ops-platform`; the pings fit any product with scheduled jobs |
| Per-install operations | `travel-agency/per-install-operations.md` | Any product sold per customer |

## Slots

Named so nobody invents a second word for them, no spec yet: fleet and rental, property management, content platforms, consumer mobile, trading. Each gets a folder when its first project is harvested and has shipped screens.
