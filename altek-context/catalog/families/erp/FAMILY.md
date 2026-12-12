# Product family: ERP

> Template note (delete on generation): instantiated as `domain/product-family.md` per
> `catalog/README.md`. Status **in-build**: one large product, first customer in the pharma sector, panel and backend in daily use. Reference repo in `catalog/catalog.json`.

## Identity

One codebase, many customers: a shared approval and permission core, switchable business modules, an employee self-service layer and department work surfaces, all in one shell. A customer's sector never reaches a core table. The first customer is an example, not a template.

## When to pick this family

| Pick it | Pick something else |
|---|---|
| A company runs its people, stock, fleet, finance or sales on it, across departments | One trade's sales pipeline: `crm` |
| Immutable ledgers, approvals and period close matter | The company's own servers and deploys: `ops-platform` |
| Several companies under one customer | A single-purpose back office of a public site: `ecommerce`, `health-tourism` admin |

## First decisions

| # | Question | Why it cannot wait |
|---|---|---|
| 1 | Shared service or dedicated install, or both? | Both take the same code path with one tenant row; it decides which platform screens exist |
| 2 | `tenant_id` = the paying customer, `legal_entity_id` = a company inside it. Agreed? | They never substitute for each other; uniqueness and numbering are per company ([domain/erp-model.md](domain/erp-model.md)) |
| 3 | Which modules are in the customer's package? | The menu and the gate read `rows ∩ package` |
| 4 | Who sees money? | A role × screen × field table, decided before the first screen ([domain/erp-model.md](domain/erp-model.md) §Money) |
| 5 | Which sector, and what lives only in it? | A sector layer behind its own module key; no sector field in a core table; no abstraction before the second customer |

## Surfaces

| Surface | Users | Template and profile | Lane | Density |
|---|---|---|---|---|
| Panel: one shell, one rail filtered per role | Everyone, from employee to owner | frontend, `admin` | `altek-ui` | Dense but calm; a department's own rail is 5 to 6 rows |
| Field screens | Gate, delivery, stock count, drivers | same app | `altek-ui` | One-handed, offline queue |
| API, worker | — | backend, `backend.framework=nestjs`, `modular-monolith` | — | — |

Conditions to set: `backend.module_manifest`, `backend.approvals`, `backend.ledgers`, `auth.scoped_roles`, `auth.step_up_levels`, `modules.multi_tenancy`, `modules.notifications`, `frontend.scope_selector`, `frontend.field_screens`, `frontend.document_editor`, `frontend.boards`.

## Core model

Full list: [domain/erp-model.md](domain/erp-model.md).

| Area | Spine |
|---|---|
| Organisation | Tenant → legal entity → org-unit tree → position → employment, effective-dated. A person is not an employee |
| People | Leave policy, balance, ledger, request; personnel documents with expiry; assets; training; exit settlement |
| Stock | Product, lot, serial, warehouse, immutable movement ledger, documents (post, reverse), counts, reservations |
| Finance | Expense claim, payable, payment batch, GL, posting period, bank statement, budget, fixed asset, incoming invoice |
| Cross-cutting | Approval flow and instance, notification, file with scan status, hash-chained audit, sensitive-access log, legal hold, custom fields |

## Screens

| Family | Screens | Page types |
|---|---|---|
| Home | One persona-ordered page of gated blocks; self-service tiles | Hub |
| Approvals | Inbox (cards or table), decision drawer with history | List + peek |
| People | Employees list → person card with tabs per concern; hires, exits, org chart, documents, assets, training | List, Record, Wizard, Editor |
| Leave | Self-service requests, calendar, ledger; HR monitoring, balances, policies, holidays | List, Report |
| Inventory | Stock on hand, products and lots, movements (post, reverse), counts, reorder points, serial lookup | List, Record, Wizard, Result |
| Fleet | Overview, vehicles and card, assignments, maintenance and damage, fines, costs | Report, List, Record, Wizard |
| Operations | Gate visits, transport jobs, driver trips with delivery proof | Field screens |
| Finance | Summary, ledger (cursor), expenses, approvals, payables, GL, bank, budgets, assets | Report, List, Wizard |
| Administration | Organisation, access (users, roles, matrix), system (modules, data model, jobs, exports), audit | List + drawer, Settings |
| Platform (shared installs) | Tenants, plans, subscriptions | List, Result |

## UX rules of this family

- **One card per record, with tabs per concern.** Tabs are absent when the viewer lacks the key. The first tab is a summary whose cards open the matching tab.
- **One Home, never a department dashboard.** A persona changes order and density, not what exists.
- **Reversals, never edits.** A correction is a reversing entry through a reason dialog, and both entries stay listed and linked. "Undo" is never offered on a posted movement. A draft never submitted is the only true delete.
- **As-of on every derived number.** Without it a balance cannot be reconciled with a report printed an hour later.
- **A quantity renders with its unit in the same cell.** Reserved and available are separate columns.
- **Scope in the topbar and URL.** A company change invalidates and re-enters skeletons.
- **No optimistic patch** for balances, quantities, durations or approval status: optimistic updates are limited to preferences.
- **Filter groups over statuses.** Nine statuses become four groups in the filter; the row badge still shows the exact one.
- **A superseded value shows its validity range.** A closed period renders the surface read-only with one sentence.

HARD RULE: a sector capability lives in a sector layer behind its own module key; a core table never gets a sector-only column.

## Integrations and compliance

| Topic | Consequence |
|---|---|
| Personal data law, special-category data | Health documents behind an explicit FK; diagnosis never stored; reads logged and the screen says so |
| Sector regulation | Serialization lookups, value-transfer rules: sector layer |
| E-invoice, bank files, accounting exchange | Connectors with reconciliation findings, never a silent overwrite |
| Office-document editing | A WOPI host, kept apart behind its own CSP notes |
| Four-eyes and separation of duties | Approval chain; the requester drops out of a step |

## Build order

1. Tenancy, identity, scoped roles, audit, jobs, outbox.
2. Module manifest, approval engine, notifications, files.
3. People and self-service: they bring every employee in and prove the shell.
4. One operational module end to end, with its field screen.
5. Ledgers with period close before any finance screen.
6. Analytics last: thresholds and comparison need real data.

## Anti-patterns

- A dashboard per department.
- A first-person heading over company-wide rows.
- "Step 2 of 3" on an approval.
- `pharma_code varchar` on a core table.
- A general read key silently carrying money.
- A customer's name in code.
