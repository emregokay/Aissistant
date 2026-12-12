# Storefront flows

> Template note (delete on generation): emitted for the storefront package of an e-commerce product. Every rule below is a defect that shipped on a revenue path.

## Cart

- All cart reads and writes go through one cart module; components never call the cart API.
- After every cart write re-read the cart from the server: no optimistic cart, no local patch, no success toast before the promise resolves. The server owns line price, stock check and totals.
- `isInCart(product, variant)` takes both arguments: a one-argument call compared against `undefined` and never matched.
- Adding a variant already in the cart increments it instead of silently no-oping.
- The cart payload carries title, size and cover image per line: one request per line is a defect.
- Document what the header badge counts: lines or units.

## Guest cart

A guest shops with a server-side cart identified by a random token minted at first load, stored in the browser and sent by the HTTP client's interceptor, never set at a call site.

- Sign-in and registration merge the guest cart on the server and return the surviving token, which the client must persist.
- The token is removed only inside the logout function.
- A route guard only redirects: it never calls logout or touches identity. One rotated the token and orphaned the cart of every guest who clicked Checkout.
- The checkout → sign-in → checkout resume stores ONE destination, awaits the cart merge and uses no `setTimeout` chain: timers landed shoppers on an empty checkout.

## Variant and quantity

- Select a variant by its id, never by its size label.
- A variant is buyable only when `quantity > 0 && active`; the same predicate gates the size chip and the Add button.
- Selection state has one owner, the page: a picker that auto-selects privately makes the highlighted chip disagree with the variant added.
- Every quantity stepper receives `max` = the selected variant's stock on every surface, cart page included. It clamps minus, plus and typed input.
- A product with no gallery image must not crash the page.

## Listing

- All listing state (category, search, filters, sort, page) lives in the URL: shareable, refresh-safe, Back works.
- The clicked price is the landed price: a "from" price is the cheapest active variant, and the product page opens on it. A test compares card and page for every seed product: on one catalogue 12 of 12 products opened higher than their card.
- Removing one filter deletes that one key. Any filter or sort change resets the page to 1 in the same dispatch: page 3 of a new result set rendered an empty grid.
- Sort and paging are server-side across the whole result set.
- Render only filters the API implements. A removable chip that filters nothing is a lie.
- The grid switch clamps columns by width and restores the shopper's choice on resize up.

## Checkout

- Every field the checkout renders is sent, or removed: a flat line was collected and discarded after payment, and a disabled country input shipped every order with no country.
- Address fields are free text or data-driven lists: ten hard-coded cities made checkout impossible for everyone else.
- Submit sequence: `preventDefault`, terms gate (focus the checkbox), required fields in order, format checks, an empty-cart guard WITH a message, build payload, create the payment session. An invalid field is named and scrolled to. The pending state covers the whole request, and every early exit resets it.
- One `<form>` per submit action.
- The summary shows server-returned subtotal, tax, shipping and total. A client split such as `tax = subtotal × 0.2` is a labelled assumption.
- A signed-in checkout prefills from the address book.

## The page after payment

The order may not exist yet: read it by payment-session id with a bounded poll (every 1.5 s for up to 20 s, unverified numbers), show "confirming your payment", then a real message saying how to find the order. Never a permanent spinner.

It renders only real data: the shopper's own name, the shipping address once, dates in the store's locale, no shipped or delivered milestones computed as order date + N days. An estimate matches the promise on the product page and is labelled an estimate. The endpoint that reads an order by session id checks ownership.

## Account

One module maps the backend's exact status literals to label, tone, customer meaning and allowed actions: list, detail and operator panel read it. Actions are gated by server-computed flags: `isRefundAvailable` is true only for Delivered inside the window, and the client never re-derives the window. After a request re-fetch with the same call that filled the list. Orders are addressed by a guid; the order number is display only.

## Truthful signals

A trust, urgency or progress element exists only with data behind it.

- A free-shipping bar is computed from the subtotal and a server-provided threshold.
- Shipping, returns and delivery promises come from one source and match what the backend enforces.
- No "Verified customer" unless the review is tied to an order; no average computed from one page of reviews; no hard-coded "In stock"; no invented dates.
- A related-products rail receives the product it relates to.

## Theme residue

Clear before launch: the theme's brand name and demo copy in shipped JSX, demo image hosts, a second copy of the CSS framework or icon font, unused vendor CSS and JS, dependencies with zero imports, commented-out previous revisions. Audit every endpoint the theme inherited.

## Catalog SEO

Each product and category page has its own title, description, canonical, share image (the product photo) and `Product` JSON-LD. The sitemap is generated from the catalog. One canonical host everywhere. Exactly one `h1` naming what the page shows. Every product image `alt` is the product name. Robots disallows checkout and account routes.

## Definition of done

With no automated tests, a change to cart, checkout or payment is verified against a written scenario, and the change records which steps ran: private window and token on first paint → variant and clamp → add: badge, size, price → reload: cart survives → guest checkout → register from there, guest cart intact (empty is a release blocker) → empty required field: named and scrolled to → processor's test card → success shows the real order → account lists it, cart empty → order detail shows that order. First automated tests, in revenue-risk order: pair matching, default-variant pick, the 401 interceptor, the required-field gate.

See also: [standards/analytics-and-consent.md](standards/analytics-and-consent.md) · [standards/images-and-media.md](standards/images-and-media.md) · [standards/seo-meta-and-social.md](standards/seo-meta-and-social.md)
