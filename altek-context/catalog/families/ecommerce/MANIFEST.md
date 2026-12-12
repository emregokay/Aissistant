# MANIFEST — family ecommerce

Overlay rows for `product.family=ecommerce`. Format and rules: [../../README.md](../../README.md) §Family overlay.

| Generated path | Source | Package | Condition |
|---|---|---|---|
| domain/product-family.md | FAMILY.md | any | always |
| domain/storefront-flows.md | storefront-flows.md | frontend | frontend.profile=ui |
| domain/store-operator.md | store-operator.md | frontend | frontend.profile=admin |

Defaults this family suggests at the interview (a suggestion, every one is confirmed):

| Answer | Default |
|---|---|
| Project type | `fullstack`, frontend profiles `ui` and `admin` (two trees) |
| Rendering | storefront `next`, back office `spa` |
| Backend | `backend.framework=nestjs`, architecture `layered-monolith` |
| Lane | storefront `hand-built`; back office `altek-ui` when the store's locale is Turkish, else `hand-built` |
| Look | storefront `near-mono-retail`; back office `warm-console` or `quiet-enterprise` |
| Keys | `modules.payments`, `integrations.webhooks_inbound`, `modules.email`, `modules.uploads`, `modules.jobs`, `auth.rbac`, `auth.admin_surface` |
