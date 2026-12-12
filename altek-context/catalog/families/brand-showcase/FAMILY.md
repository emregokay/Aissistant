# Product family: Brand showcase

> Template note (delete on generation): instantiated as `domain/product-family.md` per `catalog/README.md`. Status **proven**: one live single-language site of a luxury furniture maker with its panel and lead pipeline. Mail and captcha were not yet switched on in the live install, and the commerce flag has never been turned on. A second install, an event studio's portfolio, is built and verified locally on the same engine, not launched.

## Identity

One brand's public showcase and the panel that runs it. The site presents what the brand makes or does with the seriousness of a gallery and turns admiration into a request a person answers. A lead is the outcome; there is no checkout. The owner is not technical and edits almost everything without a deploy: what the brand shows, pages, legal texts. Whether it can sell later is a first decision; either way the interface carries no trace of commerce.

## When to pick this family

| Pick it | Pick something else |
|---|---|
| One brand, one install, a catalogue or portfolio on an art-directed site | Cart and payment on day one: `ecommerce` |
| The owner edits in a panel, staff work requests in a pipeline | No panel, no backend: `corporate-site` |
| The sale happens in a conversation | Market gates, health data, many languages: `health-tourism` |

A maker's priced catalogue and a studio's portfolio of finished work are one family: only the shown record differs. Selling the same product again is a separate install, a new palette and a new catalog.

## First decisions

| # | Question | Why it cannot wait |
|---|---|---|
| 1 | Does the site show a priced catalogue or a portfolio? | It decides the shown record, the site's screens and which rules below apply |
| 2 | Is there a client-approved design export? | It wins on look, the brief or the decision log on scope; a source map with one row per export file comes before the first port ([standards/design-source-map.md](standards/design-source-map.md)) |
| 3 | Will it sell online later? | If yes: variant-level price, SKU, lead time, sales mode and one flag in the first migration, and no cart component now. If no: none of it, and a cart needs a recorded decision |
| 4 | Are prices public? | A card says "from" and the page opens on the priced variant, or there is no price anywhere |
| 5 | Does the request form prefill from the record? | One builder and one reader change later; ask once, the client may refuse it |
| 6 | Who picks the palette? | If the client: seed, derivation and a contrast gate are a backend contract from the first migration ([standards/cms-driven-pages.md](standards/cms-driven-pages.md)). If the design: tokens in code, and a change is a recorded decision |
| 7 | Does a phone need its own section order and words? | Three nullable columns per section and a mode in the editor; it was added late on the live site |
| 8 | Intro, route curtain, smooth scroll, custom cursor? | Each is confirmed by name, with its tier of time and one off switch. The tempo was rejected twice on the live site |
| 9 | Site before API? | Who owns copy keys follows from it ([patterns/section-registry.md](patterns/section-registry.md)), and a site on mock fixtures must prove the swap ([standards/public-rendering.md](standards/public-rendering.md)) |
| 10 | Site and panel in which languages? | They may differ: an English site with a Turkish panel decides the lane |
| 11 | Who runs the panel? | A non-technical owner rewrites the words, the record editor and the shell |

## Surfaces

| Surface | Users | Template and profile | Lane | Density |
|---|---|---|---|---|
| Site | Visitors | frontend, `ui`, `frontend.rendering=next` | `hand-built` | Low, led by the record |
| Panel | Owner and two to five staff | frontend, `admin` | `altek-ui` when Turkish, else `hand-built` | Comfortable: rows 48 px, pictures first |
| API, worker | — | backend, `backend.framework=nestjs`, `backend.generic_crud` | — | — |

## Core model

Common: page section singleton per (page, key) · content lists · legal page with append-only revisions · UI-copy overrides · navigation item · settings groups · media with a usage registry · lead (reference, status with history, `version`, a snapshot of what was asked about, consent evidence with its revision, notes, anonymised flag). Optional on a lead: type, channel, assignee, attribution, attachments. Optional elsewhere: redirect, subscriber.

The shown record is one of:

| Kind | Record |
|---|---|
| Catalogue | Category · option such as a finish (slug, permanent code, swatch) · product (editorial copy, edition, badges, default option and size, sales mode, VAT rate, SEO) · size · variant, one cell per size × option · image (role cover, hover or gallery; per option, null = every option; alt). Rules: [domain/showcase-catalog.md](domain/showcase-catalog.md) |
| Portfolio | Service (copy, points, images) · project (facts, story, cover, gallery, credits, trash) |

Both are draft or published, with the slug locked at first publish and publish preconditions ([patterns/state-machines.md](patterns/state-machines.md)).

Lead pipeline, free-form with a history row each: New → Contacted → one working step → Won or Lost, plus an exit that holds spam.

## Screens

| Family | Screens | Page type |
|---|---|---|
| Site: home | CMS-ordered sections | Landing |
| Site: index | Index with filters in the URL; a detail page: a product with its configurator, or a project and a service chapter | Listing, detail |
| Site: proof, rest | Own pages or landing chapters: about, process, numbers; legal pages, branded 404 | Content |
| Site: conversion | A request form of one or more steps; FAQ and map on click when asked for | Form |
| Panel: overview | Waiting requests, four tiles, flow chart, recent requests | Report |
| Panel: requests | List and board as a view switch, peek, record; manual request and subscribers when present | List, Record |
| Panel: shown records | Picture grid or list, tabbed editor with readiness and a live card; categories and options when present | List, Editor |
| Panel: site content | One card per section with a preview, child lists, legal, UI copy; menus and redirects when present | Editor |
| Panel: media, settings | Library; brand, contact, SEO, notifications, palette when the client picks it; users, roles, audit | List, Settings |

## UX rules of this family

- **One action where the decision is made:** on a page with pickers, a filled request link directly under the last picker, a chat link as the quiet second, a phone bar once the picker block has scrolled away; on a chapter, one invitation at its end.
- **Where prices are public, the clicked price is the landed price:** cards say "from", the page opens on that variant.
- **Everything commercial is data:** price, lead time, scarcity, delivery text. A missing value removes its element.
- **The owner sees what the visitor sees:** section cards preview their text, the record editor shows the live card and "ready to publish?", a save says the site updates within seconds.
- **The owner's words:** "colour or finish", "page address", "showcase label", never variant, slug or role. Where options exist, a colour shows its swatch, never a "no image" icon.

HARD RULE: while commerce is off or absent, it is not rendered: no masked element, no route, no chunk, and a test asserts the absent words in the HTML.

## Integrations and compliance

Everything regulatory is (unverified) until confirmed against the official text. Personal-data law: consent text revision and time stored per lead; erasure anonymises and keeps statistics · bot protection: honeypot, fill time, invisible captcha, per-IP budgets · site revalidation by tag through the outbox · mail through the outbox · indexing is one switch. When present: commercial e-mail with double opt-in, off until counsel answers; attachments private and streamed by an audited route; map on click; analytics only after consent.

## Build order

1. Source map of the design, tokens, tiers of motion, measured.
2. API: contract, content model, shown record, media, settings, mock seed. Or a site on mock fixtures first, when the API seeds from them and the swap is proven.
3. Site: shell and home; index and detail; about, contact, request flow.
4. Panel, in the owner's words.
5. Separate measured audits of the site and the panel ([development/site-audit-sweep.md](development/site-audit-sweep.md)); the fixes pinned by tests.
6. Launch cleanup: real contact details, photos and legal texts, test requests removed, then the indexing switch.

## Anti-patterns

- A cart or quantity word masked with CSS.
- A price or lead time typed in copy or JSX.
- A CSS filter standing in for per-option photography.
- A "create it first" wall in the record editor; a hand-written form per section.
- An intro with a counter, or a route curtain that holds the navigation.
