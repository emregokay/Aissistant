# MANIFEST — family erp

Overlay rows for `product.family=erp`. Format and rules: [../../README.md](../../README.md) §Family overlay.

| Generated path | Source | Package | Condition |
|---|---|---|---|
| domain/product-family.md | FAMILY.md | any | always |
| domain/erp-model.md | erp-model.md | any | always |

Defaults this family suggests at the interview (a suggestion, every one is confirmed):

| Answer | Default |
|---|---|
| Project type | `fullstack`, frontend profile `admin` |
| Backend | `backend.framework=nestjs`, architecture `modular-monolith` |
| Lane | `altek-ui` |
| Look | `quiet-enterprise` |
| Keys | `backend.module_manifest`, `backend.approvals`, `backend.ledgers`, `auth.scoped_roles`, `auth.step_up_levels`, `modules.multi_tenancy`, `modules.notifications`, `modules.jobs`, `modules.queues`, `modules.uploads`, `modules.email`, `modules.push`, `modules.realtime=sse`, `frontend.scope_selector`, `frontend.field_screens`, `frontend.time_zone=business` |
