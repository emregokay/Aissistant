# MANIFEST — family travel-agency

Overlay rows for `product.family=travel-agency`. Format and rules: [../../README.md](../../README.md) §Family overlay.
`Package` says which generated tree takes the row: `any`, `frontend`, or `backend`. Docs land under `domain/`.

| Generated path | Source | Package | Condition |
|---|---|---|---|
| domain/product-family.md | FAMILY.md | any | always |
| domain/catalog-and-booking.md | catalog-and-booking.md | any | always |
| domain/operations.md | operations.md | any | always |
| domain/per-install-operations.md | per-install-operations.md | backend | always (delete when the product is sold as a shared service) |

Defaults this family suggests at the interview (a suggestion, every one is confirmed):

| Answer | Default |
|---|---|
| Project type | `fullstack`, frontend profiles `ui` and `admin` (two trees) |
| Rendering | storefront `next`, back office `spa` |
| Backend | `backend.framework=nestjs`, architecture `modular-monolith`, no `modules.multi_tenancy` |
| Lane | back office `altek-ui`; storefront `hand-built` |
| Design style | storefront from `catalog/looks.md`, photo-led; back office the kit's own language |
| Modules | `modules.payments`, `modules.queues`, `modules.jobs`, `modules.email`, `modules.uploads`, `frontend.lead_capture` |
| i18n | multi-language, localized public URLs |
| Auth | visitors by account or guest, staff with RBAC and admin surface |
