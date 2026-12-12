# Product family: CRM

> Template note (delete on generation): instantiated as `domain/product-family.md` per
> `catalog/README.md`. Status **planned**: derived from market research and a draft plan, no shipped
> product behind it yet. A rule here that the first build disproves is corrected in the catalog.

## Identity

A vertical CRM: one core, two engines, vertical modules, modules opened per tenant. It is sold as
"the CRM for this trade", never as a configurable toolbox: a general CRM with settings is a worse
version of both things and cannot be sold to a trade by name.

The real competitor is the notebook and the messaging app. CRM projects fail on adoption, not on
missing features, and manual entry is the first cause. Every feature answers one question.

HARD RULE: a CRM feature is judged by "does it reduce the characters an agent types?" A feature that
adds typing needs a named reason in the plan, or it is cut.

## When to pick this family

| Pick it | Pick something else |
|---|---|
| Agents work leads through to a deal; contact discipline is the product | Back-office with payroll, stock and ledgers: `erp` |
| A trade has stock to match or quotes to coordinate | Selling directly to the public from a catalog: `ecommerce`, `travel-agency` |
| Franchise, multi-office or team structure | A marketing site with a lead form forwarded elsewhere: `health-tourism` |

## The two engines

N verticals are not N products. A new vertical answers one question, and the answer picks the engine.

| Engine | The heart | Verticals | Doc |
|---|---|---|---|
| **A: stock ↔ demand matching** | Inventory exists, the customer has criteria, matching is the product | real estate, car dealers, off-plan sales, machinery | [domain/matching-engine.md](domain/matching-engine.md) |
| **B: consult → quote → coordinate** | No inventory; expert evaluation, multi-line quote, logistics, follow-up | health tourism, study-abroad advising, tour operators, visa services | [domain/quote-engine.md](domain/quote-engine.md) |

A dental, hair and aesthetic clinic are one vertical with three catalogs, not three verticals: the workflow is
the same and the treatment catalog differs.

## First decisions

Settle before the first migration. Each changes the tenant model or the deployment.

| # | Question | Why it cannot wait |
|---|---|---|
| 1 | Where is the tenant boundary? One franchise tenant, or one tenant per office? | Billing and data isolation hang on it; independently owned offices point to separate tenants |
| 2 | Does a tenant hold special-category data (health)? | Yes means a separate installation and a separate database, not a shared tenant row |
| 3 | Which engine ships first? | Write BOTH engines' tables on paper before the core: abstraction from one example is a wrong abstraction |
| 4 | Is the first engine-B customer a provider or an intermediary? | Multi-provider tiered quotes are the intermediary's problem, not the clinic's |
| 5 | PWA or native for agents? | Adoption puts the phone first; decide before the first screen, not after |
| 6 | Copy the platform layer from an existing product, and from which version? | Copy at one known version; write down how security fixes travel after the fork |

## Surfaces

| Surface | Users | Template and profile | Lane | Density |
|---|---|---|---|---|
| Agent app | Agents, on the phone between viewings | frontend, `admin`, PWA-capable | `altek-ui` | Phone-first, 375 px is the design width |
| Office and manager panel | Team leads, office managers | same app, role-simplified | `altek-ui` | Desktop tables, leaderboards |
| Tenant administration | Tenant owner | same app, Settings entry | `altek-ui` | Standard |
| Intake forms | The public, through ads and links | frontend, `ui` or hosted form | `hand-built` | Light, one question per screen |
| API, worker | — | backend, `backend.framework=nestjs`, `modules.multi_tenancy`, `modules.queues` | — | — |

## Core model

Shared by both engines. Names are English in code, whatever the product locale.

| Entity | Rule |
|---|---|
| `Contact` | One person; roles are rows, because a person can be buyer and seller at once |
| `ContactAssignment` | Dated, with `isPrimary`; a handover keeps history, nothing is overwritten |
| `ContactLog` | Channel, time, note, outcome; `Contact.lastContactAt` is derived from it, never typed |
| `Pipeline`, `Stage` | Stage names are tenant data; stage probability is tenant data |
| `Task`, `Reminder` | Every dated fact can spawn one; a reminder knows what closes it |
| `ChannelConsent` | Per channel: status, source, date, registry reference. Ships in the first phase, not later ([domain/messaging-and-consent.md](domain/messaging-and-consent.md)) |
| `Commission`, `Target` | Commission is computed in code from tenant-owned rates |
| `Tenant`, `Subscription`, `ModuleInstallation` | Module opened per tenant; a tenant sees only what it bought |

## Data or code

Decide per item, or every new customer is a deploy.

| Data (tenant edits it) | Code (a release changes it) |
|---|---|
| Stage names and probabilities, custom fields, forms, message templates, service catalog, alert thresholds, commission rates | Matching engine, quote model, commission calculation, permission gates, regulation gates |

## Screens

| Screen family | Page type | Notes |
|---|---|---|
| Today (the agent's home) | Hub | Attention queue first: overdue contacts, new matches, today's tasks. One tap to log a contact |
| Contacts | List | Search by phone or name first; filters second |
| Contact | Record | Timeline as the body; roles, consent and assignment history as sections |
| Pipeline | List (board view) | Kit `KanbanBoard` on `altek-ui`; a card moves after the server answers, by mouse, keyboard and finger |
| Deal | Record | Next step as the primary action; commission section visible only to its roles |
| Listings, Requirements, Matches | List, Record, Editor | Engine A only |
| Case, Quote | Record with version list | Engine B only; a quote is never edited in place |
| Campaigns | List, then Wizard | Audience, then consent count, then cost, then send |
| Commission, targets, leaderboard | Report | Weighted figures labeled as weighted |
| Settings: stages, fields, templates, thresholds, SLA | Settings | A new tenant opens seeded, never empty |

## UX rules of this family

- **Voice is a door, not a toy.** Capture by voice note or shortcut produces a **draft** an agent approves.
- **One tap logs a contact.** From a contact row: call, message, log. Log asks for the outcome only, the
  channel and time are known.
- **Works with two people on one account.** An assistant and an agent work at once; no single-session lock,
  no last-write-wins on a contact (`version` and 409).
- **Opens seeded.** Stages, templates and thresholds exist on day one. An empty first screen is a lost tenant.
- **Staleness is visible.** An inactive contact or a stale listing surfaces in the owner's attention queue; the
  stage is never the only signal.
- **Weighted, not promised.** A potential-revenue figure reads "weighted pipeline" and shows each stage's
  probability. Presented as "what you will earn", it backfires the first time a deal dies.
- **Scoring stays off for new tenants.** Under about 500 closed deals, lead scoring is noise, and one wrong score in
  the first week ends trust. AI first reduces typing: voice to draft, call to summary.

HARD RULE: captured or AI-produced input never writes straight to a record. It produces a draft an
agent confirms: a misheard price entering a listing silently is unacceptable.

HARD RULE: inactivity alerts use a per-segment SLA owned by the tenant, never one number. Defaults: hot buyer 3 days,
open offer 1 day, cold 30 days; the second miss goes to the manager as well.

## Integrations and compliance

Everything marked (unverified) comes from secondary sources; confirm against the official text before coding it.

| Topic | Product consequence |
|---|---|
| Commercial message registry (Turkey: İYS) | Consent table in phase 1; an old customer list is not consent (unverified: integrator-only writes since 2025-03-31) |
| Personal data law (Turkey: KVKK), special-category health data | Separate install for health tenants; local hosting is a sales argument; foreign CRM tools carry the transfer risk (unverified: no adequacy decision as of July 2026) |
| Health promotion rules | Engine B on a health tenant blocks home-country and home-language targeting at gate level, not by a setting (unverified: regulation of 2025-11-12) |
| Messaging provider pricing | Per-message pricing; marketing has no volume discount. Cost is shown before a bulk send (unverified: rates per country) |
| Ad lead forms | Meta Lead Ads `leadgen` webhook creates a contact automatically; portal integrations are a separate phase and contract, never scraping |

Vendor statistics ("replies in 5 minutes convert 21×") have no primary source. Never put them in copy or a pitch.
Measure real response time, conversion and no-show on our own tenants; that data is an asset nobody else has.

## Build order

1. Platform layer and tenancy; both engines' tables on paper.
2. Contact, assignment, contact log, consent: a usable core CRM.
3. Engine of the first vertical.
4. Follow-up discipline: inactivity alerts, dated reminders.
5. Money: deals, commission, weighted pipeline.
6. Channels: messaging, ad leads, voice intake.
7. The multi-office layer: leaderboards, consolidation. This is the differentiator, not matching: matching and
   message blasts are table stakes in the local market.

Out of the first version: accounting, a public listing site, portal integrations, a generic customization engine.

## Anti-patterns

- A settings-driven "universal CRM" with no vertical code.
- A consent table scheduled for later; a campaign screen with no cost line.
- Lead scoring on a tenant with fifty closed deals.
- Sending every new listing to every buyer.
- A quote as a PDF attachment in a chat, with no version record.
- A vendor's conversion number on a slide.
