# MANIFEST — family session-studio

Overlay rows for `product.family=session-studio`. Format and rules: [../../README.md](../../README.md) §Family overlay.

| Generated path | Source | Package | Condition |
|---|---|---|---|
| domain/product-family.md | FAMILY.md | any | always |
| domain/credit-ledger.md | credit-ledger.md | backend | always |
| domain/session-lifecycle.md | session-lifecycle.md | backend | always |
| domain/progress-records.md | progress-records.md | backend | always |

Defaults this family suggests at the interview (a suggestion, every one is confirmed):

| Answer | Default |
|---|---|
| Project type | `fullstack`, frontend profile `admin`; apps per `templates/mobile/` |
| Backend | `backend.framework=nestjs`, no tenancy, no realtime |
| Lane | `altek-ui` when the product is Turkish |
| Look | None yet: the one direction has not shipped |
| Keys | `auth.rbac`, `auth.admin_surface`, `auth.transport=dual`, `backend.external_clients`, `backend.ledgers`, `backend.money_minor_units`, `modules.consent`, `modules.data_classification`, `modules.notifications`, `modules.jobs`, `modules.uploads`, `modules.email`, `modules.payments` |
