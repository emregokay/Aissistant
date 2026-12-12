# Product family: E-commerce

> Template note (delete on generation): instantiated as `domain/product-family.md` per
> `catalog/README.md`. Status **proven**: distilled from one live direct-to-consumer store and about 25 verified storefront defects. Rules state what the next store does; the live store's own code breaks many of them.

## Identity

A direct-to-consumer store: a customer storefront and a staff back office over one API. Revenue flows through a narrow path (listing, product, cart, checkout, payment return), and any defect on that path is lost money with no error on screen. The backend owns every business rule: price, stock, permissions, order transitions.

## When to pick this family

| Pick it | Pick something else |
|---|---|
| Physical goods with variants, stock and shipping, sold to the public | Dated, capacity-limited experiences: `travel-agency` |
| A public catalog with a cart | A public site whose goal is a lead form: `health-tourism`, `corporate-site`, `brand-showcase` |

## First decisions

| # | Question | Why it cannot wait |
|---|---|---|
| 1 | Server-rendered storefront? | Yes for a database-driven catalog: a client-rendered store serves crawlers the same empty root on every URL |
| 2 | Guest checkout? | Recommended: guest checkout with optional account after payment. Requiring an account costs orders, and a guard around it once orphaned guest carts |
| 3 | Which payment provider, hosted or embedded? | Hosted checkout keeps card data out; the order is created from the webhook |
| 4 | Size-critical goods? | No default variant for them: require an explicit choice. Fashion return risk outweighs one click |
| 5 | Bought theme? | Audit it before launch ([domain/storefront-flows.md](domain/storefront-flows.md) §Theme residue), and write the rules around it |

## Surfaces

| Surface | Users | Template and profile | Lane | Density |
|---|---|---|---|---|
| Storefront | Shoppers, phone-first | frontend, `ui`, `frontend.rendering=next` | `hand-built` | Airy; product-led |
| Back office | Staff | frontend, `admin` | `altek-ui`, or `hand-built` for a small team | Rows 44 to 52 px, ten rows on a laptop |
| API, worker | — | backend, `backend.framework=nestjs` | — | — |

Conditions to set: `modules.payments`, `integrations.webhooks_inbound`, `modules.email`, `modules.uploads`, `modules.jobs`.

## Core model

| Entity | Rule |
|---|---|
| Product, variant | One stored stock number per variant; flags are derived |
| Cart, line | A line is the pair (product, variant) in every lookup, write and React key |
| Pending checkout | Server-side, with a TTL; the order is created from it on payment confirmation |
| Order | A snapshot, never populate: buyer, address and every line (name, slug, size, unit price, tax, total, image URL) are copied in. Totals are never changed from catalog prices afterwards |
| Request | Customers write only `*Requested` states; staff decide |

Order state machine: Waiting → Processing → Shipped → Delivered; CancelRequested → Cancelled; RefundRequested → Refunded; Rejected. Each status has a paired timestamp. Customer cancel from Waiting and Processing; refund only from Delivered, with the window enforced where the request is made. Operator work queue = Waiting + CancelRequested + RefundRequested.

Approval order: provider refund first (money moves before the flag claims it), then append the refund, restock, status and timestamp, processed time. Order numbers are random and redrawn on a clash. Stock decrements through one helper that throws on insufficient stock (`UPDATE … WHERE quantity >= n`); restock through one idempotent helper.

## Screens

| Family | Screens | Page type |
|---|---|---|
| Discovery | Home (rails load independently, render nothing when empty), category index | Landing, listing |
| Browse | Listing with filters, sort, grid or list, paging; search on the same page | Listing, state in URL |
| Product | Gallery, variant picker, size guide, add to cart, reviews, related; quick view | Detail |
| Cart | Mini-cart drawer; cart page | Drawer opens on add |
| Checkout | Address and summary, hosted redirect, success, cancel | Result on return |
| Account | Orders with request actions, details, address book | Account |
| Operator | Dashboard, analytics, orders desk, products, categories, customers | [domain/store-operator.md](domain/store-operator.md) |

## UX rules of this family

Full rules: [domain/storefront-flows.md](domain/storefront-flows.md).

- Add to cart opens the mini-cart at once: the cart itself is the feedback.
- A cart total, stock count or order state is never optimistic.
- The page after payment survives the webhook race.
- Every trust, urgency or progress element has data behind it.

HARD RULE: the server re-derives every line from the database at payment. The client never sends a price, a tax or a total as authoritative.

## Integrations and compliance

| Topic | Consequence |
|---|---|
| Payment | Per `integrations/payments.md`; card data stays at the processor |
| Consumer law | Refund window; tax-inclusive price display; equal Reject on the cookie banner; the privacy page lists every storage key and third party |
| Accessibility duty | WCAG 2.2 AA; a real focus ring |
| Newsletter, analytics | Through the own backend or a listed processor only: a theme's form once posted e-mails to a template-inherited host |

## Budgets

Measured on the production build: initial JS 175 KB gz, initial CSS 60 KB gz, any route chunk 50 KB gz, render-blocking third-party requests ≤ 1, web-font families ≤ 2, font bytes on first paint ≤ 200 KB, product image bytes per 16-card listing ≤ 900 KB, LCP 2.5 s on 4G mobile, CLS 0.1, INP 200 ms. The payment SDK loads when checkout starts, not at module scope.

## Build order

1. Catalog, variants, stock with one helper.
2. Cart contract, then guest merge.
3. Hosted payment, webhook, order snapshot, success page, mail.
4. Account: orders, requests.
5. Operator desk with the action matrix.
6. Analytics, SEO depth, reviews.

## Anti-patterns

- `max={75}` on a free-shipping bar.
- A "Verified customer" label not tied to an order.
- A default size on a fashion product.
- A charge built from the browser's total.
- Sorting one page of results on the client.
