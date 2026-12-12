# MANIFEST — family crm

Overlay rows for `product.family=crm`. Format and rules: [../../README.md](../../README.md) §Family overlay.
`Package` says which generated tree takes the row: `any`, `frontend`, or `backend`. Docs land under `domain/`.

| Generated path | Source | Package | Condition |
|---|---|---|---|
| domain/product-family.md | FAMILY.md | any | always |
| domain/matching-engine.md | matching-engine.md | any | always (delete when the product uses engine B only) |
| domain/quote-engine.md | quote-engine.md | any | always (delete when the product uses engine A only) |
| domain/messaging-and-consent.md | messaging-and-consent.md | any | always |
| domain/lead-work-surface.md | lead-work-surface.md | frontend | always |

Defaults this family suggests at the interview (a suggestion, every one is confirmed):

| Answer | Default |
|---|---|
| Project type | `fullstack`, frontend profile `admin` |
| Backend | `backend.framework=nestjs`, architecture `modular-monolith` |
| Lane | `altek-ui` |
| Design style | the kit's own language with the customer's brand seed |
| Modules | `modules.multi_tenancy`, `modules.queues`, `modules.jobs`, `modules.email`, `modules.push`, `modules.uploads`, `modules.search`, `modules.notifications`, `modules.realtime=sse`, `modules.data_classification`, `modules.secrets_ref`, `modules.consent`; `backend.multi_process`, `backend.module_manifest`, `backend.runtime_db_config`, `backend.external_clients`; `integrations.webhooks_inbound` |
| Screens | `frontend.boards`, `frontend.field_screens`, `frontend.time_zone=business` |
| i18n | `i18n.multi` false: one interface locale; message templates in several languages are data ([messaging-and-consent.md](messaging-and-consent.md)) |
| Auth | `web+mobile`, `auth.transport=dual`, RBAC, `auth.scoped_roles`, admin surface; `auth.session_model=jwt` when the platform layer is copied from a sibling on JWT |
| CI | `ops.ci=gitlab` |

## INDEX glosses

- `domain/product-family.md`: what this product is: engines, surfaces, core model, screens, UX rules, compliance, build order
- `domain/matching-engine.md`: engine A, stock to demand: listings, requirements, scoring, what never gets sent
- `domain/quote-engine.md`: engine B, consult to quote: cases, versioned quotes, tiered offers, logistics
- `domain/messaging-and-consent.md`: channels, per-channel consent, templates in several languages, cost before a bulk send
- `domain/lead-work-surface.md`: the agent's lead screen: one tap to log, phone first

## Routing rows

| Task | Read first | Package |
|---|---|---|
| Any CRM feature | `domain/product-family.md`, then the engine doc it touches | backend |
| Listings, requirements, matches | `domain/matching-engine.md`, `architecture/multi-tenancy.md` | backend |
| Cases, quotes, logistics | `domain/quote-engine.md`, `patterns/state-machines.md` | backend |
| Campaign, message, consent | `domain/messaging-and-consent.md`, `security/consent-gates.md`, `integrations/outbound-client.md` | backend |
| Module on or off per tenant, custom fields | `architecture/module-manifest.md`, `architecture/extensibility.md` | backend |
| Any CRM screen | `domain/product-family.md`, `domain/lead-work-surface.md`, `standards/page-types.md` | frontend |
| Matching or quote screens | `domain/matching-engine.md`, `domain/quote-engine.md` | frontend |
| Campaign, message, consent screens | `domain/messaging-and-consent.md`, `standards/critical-actions.md` | frontend |
