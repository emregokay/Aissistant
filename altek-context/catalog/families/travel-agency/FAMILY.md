# Product family: Travel agency

> Template note (delete on generation): instantiated as `domain/product-family.md` per
> `catalog/README.md`. Status **planned**: derived from one agency's discovery and proposal, with a first build
> (`altek-agency`) in progress and not yet shipped. Its corrections are recorded here; its payments and flight data have not met a real provider.

## Identity

A sales and operations system for a tour agency: a multi-language storefront that sells tours,
activities and packages, a panel that runs bookings, and the operational side that decides whether the agency
can use it every day: departure calendars, mandatory paperwork, vehicle and guide assignment, a screen for the
guide in the field.

Storefront plus booking is the promise; **operations is what they actually use daily.** A product that stops
at the storefront gets replaced by the spreadsheet it never reached.

## When to pick this family

| Pick it | Pick something else |
|---|---|
| Dated, capacity-limited experiences sold to the public | Physical goods with stock and shipping: `ecommerce` |
| A guide, a vehicle or a third-party operator delivers the sale | Quote-driven deals with no public price: `crm`, engine B |
| Group offers exist beside instant booking | Health travel: it needs a separate license and a separate data regime; `health-tourism`, never the same storefront |

## First decisions

| # | Question | Why it cannot wait |
|---|---|---|
| 1 | One install per agency, or shared? | Default per-install, no multi-tenancy: isolation is free and is a sales point. It has a price: [domain/per-install-operations.md](domain/per-install-operations.md) |
| 2 | One brand or two? | A premium no-shopping brand and a discounted shopping-stop brand cannot share a storefront: same panel, separate domains and vitrines |
| 3 | Who owns activities? | Third-party operators mean quota sync and a commission model, which is a separate work item |
| 4 | Which payment modes? | Support full payment, deposit, and card-guaranteed pay-on-arrival; the agency chooses. Confirm pre-authorization with the provider before promising it |
| 5 | How many products at launch? | Open with few and grow: about 6 themes × 1 to 2 products. Most of a long wish list is catalog content, not software |
| 6 | Guest app in the first version? | No. A one-time visitor on weak roaming will not install an app for a six-hour stop. Mobile earns first for the guide, as mobile web |

## Surfaces

| Surface | Users | Template and profile | Lane | Density |
|---|---|---|---|---|
| Storefront | Visitors, often on a phone with weak connection | frontend, `ui`, `frontend.rendering=next` | `hand-built` | Airy, photo-led, performance-budgeted |
| Back office | Agency staff | frontend, `admin` | `altek-ui` | Dense tables, resource calendars |
| Guide field screen | Guides, drivers | mobile web inside the back office, role-simplified | `altek-ui` | One column, large targets, works through flaky network |
| API, worker | — | backend, `backend.framework=nestjs`, no multi-tenancy | — | — |

Reuse when one exists: a multi-language site + admin + API + worker of the same shape (`health-tourism`) gives
identity, roles, localization, CMS, media, leads and outbox; agency-specific work starts at the catalog.

## Core model

Full detail: [domain/catalog-and-booking.md](domain/catalog-and-booking.md) and [domain/operations.md](domain/operations.md).

| Entity | Rule |
|---|---|
| `Product` | Kinds with different behaviour: `TOUR`, `ACTIVITY`, `TRANSFER`, `STAY`, `PACKAGE`. Calling everything a tour is the largest modeling mistake. A meal or a ticket is an option choice on a product, and may link to one; the first build needed no `COMPONENT` kind |
| `ProductAxis` | Many-axis tags (theme, duration, departure type, shopping mode, intensity, group), never one category tree |
| `Departure` | A date, a time, capacity; constrained by vehicle and guide |
| `Booking` | State machine; never hard-deleted |
| `Visit` | How this visitor is here: a ship's call, a flight, a stay. Only a ship has a window. It lives on the visitor's device and travels as words in the URL and the body; it is never a person |
| `Restriction` | Allow or deny by ship, line, port, date, arrival mode, minutes in port, with a reason shown to the visitor |
| `Resource`, `Assignment` | Vehicle, guide, driver; clash-checked |
| `DocumentRun` | A generated paperwork set with its deadline |

## Screens

| Screen family | Page type | Notes |
|---|---|---|
| Today | Hub | Departures today, unassigned resources, papers due, no-shows pending |
| Bookings | List | Who bought what, filtered by date and product; the customer card is one click away |
| Booking | Record | State, payment, passengers, documents, cancellation as the Danger zone |
| Products | List (cards + table) | Kinds visible; publish state per locale |
| Product | Editor | Hour-by-hour program, included and excluded, meeting point, components, prices |
| Departures calendar | List (calendar view) | Occupancy by day; capacity conflict visible |
| Resource planner | List (timeline view) | Vehicles and guides on a day; clash blocks the save with the reason |
| Port schedule | List + bulk import | Manual entry and spreadsheet import first; a reader of the port's public page stays off until the port agrees |
| Paperwork | List | Generate as one action; due date and last-generated visible |
| Guide today | Hub (phone) | Today's tour, manifest, check-in |
| Reports | Report | Sales, occupancy, channel, guide, margin |

## UX rules of this family

- **Three doors, one catalog.** A departure-window door (pick the ship or date, see what fits), a mood door (large theme
  cards for the undecided), a list door (axis filters for those who know). All three show the same products; mood is a
  presentation of the theme axis, not a separate data field.
- **What fits comes first.** Same-day visitors see products that fit the time left at the top. One that cannot return in time
  sinks to the end with its reason and cannot be booked: a guest who followed a shared link must learn why, not meet a blank.
- **The price moves live.** On a tour page, choosing components and shopping mode updates the total at once, with the
  per-person math visible.
- **Fit the worst network.** Passengers on ship internet or roaming decide on a phone: the listing and the booking path
  stay under the performance budget, and a booking resumes after a dropped connection.
- **Be honest about stops.** A shopping-stop product states its duration and "no purchase required". Time spent at stops is
  validated in the panel against the agency's own limit (a warning at about 30 % of the tour).

HARD RULE: a storefront never sells a departure whose return breaks its window: the window rule (return ≤ all-aboard − 1.5 h
by default, a tenant setting) is enforced on the server at booking, not only by hiding cards.

Learned in the first build, each now a fence test:

- A ship in one port cannot book a tour that starts in another; a cancelled call has no window and sells nothing.
- A ship fixes the day of a tour only. A transfer or a stay can be the night before.
- A provider's late success never revives a cancelled booking: the seats stay free and the money goes back by itself. On a confirmed booking it adds to what is paid, and whatever is above what the booking asked for today goes back by itself.
<!-- IF:modules.payments -->
- A refund is a row no button can pay twice: one sender, a failed row holds its place, an unanswered one waits for a person ([domain/catalog-and-booking.md](domain/catalog-and-booking.md) §Refund row).
<!-- /IF -->
- The second tour of a port day is judged at its own start, never at the ship's earliest.
- A private offer's day needs its own departure, keyed by the offer, or the day plan, the assignments and the manifest cannot see it.
- Closing a whole day is its own record: a closed departure row names one start, and a ship's start is computed.
- Editing the passenger list keeps a row already marked at the pier and a passport already on file; reading a passport is an audited POST, because a GET leaves no audit row.

## Integrations and compliance

| Topic | Consequence |
|---|---|
| Licensed agency and vehicle cards | Track document validity (agency license, guide badge, vehicle cards) with expiry alerts |
| Payment | 3D Secure; refund and cancel paths; pre-authorization only after the provider confirms it in writing |
| Reviews | Never scrape other businesses' reviews and never post fake ones: advertising-board fines and permanent platform bans. Legal path: post-tour QR or message asking for a real review |
| Third-party schedules | No official API is common. Start with manual entry plus import and a rule engine; a scraper is a maintenance debt with a breakage alarm |
| Search | schema.org `TouristTrip` and `Offer`, hreflang, sitemap, local business profile, clean structured data for AI search. Ranking is bought with content and ads, never promised |

## Build order

1. Reuse the identity, localization, CMS and outbox layer.
2. Catalog with four kinds and many axes; storefront; capacity; booking; payment; voucher and mails.
3. Operations: departure windows, paperwork, resource assignment, guide screen.
4. Sales boosters: mood door, member price and coupons, same-day double activity, custom tour request.
5. Package configurator; shopping-stop pricing, only after the brand decision.
6. Growth: affiliates, review funnel, management reports.
7. AI, each as its own decision: embedded AI is a software module with token cost; AI-done service is a retainer.

## Anti-patterns

- A category tree for a catalog that needs many axes.
- A component (a meal, a ticket, a workshop) sold as a tour page.
- Fourteen "features" in a proposal when ten are catalog records.
- A guest app in version one; a guide with no field screen.
- Bundling a health-tourism line into the same storefront.
- Promising a search ranking; scraping reviews.
- Absorbing third-party variable costs (payment commission, messaging, voice minutes, LLM use) into a flat fee without saying so.
