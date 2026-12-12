# Product family: Health tourism

> Template note (delete on generation): instantiated as `domain/product-family.md` per
> `catalog/README.md`. Status **proven**: one live multilingual clinic site with its CMS panel and lead pipeline.

## Identity

A patient-acquisition product: a multilingual public site, a CMS and lead panel, an API. A lead is a consultation form or a tracked message. Coordinators work on phones. Trust is the product: the visitor believes the words before the offer, so the page shows real doctors, real results, real numbers, and never a price.

## When to pick this family

| Pick it | Pick something else |
|---|---|
| One clinic or group attracting foreign and domestic patients | Coordinating quotes across several providers: `crm`, engine B |
| Content, leads and attribution are the system | Booking dated experiences: `travel-agency` |

A dental, hair and aesthetic clinic are one family with different catalogs. Selling the same product to a second clinic is a token re-skin and a new catalog, with a separate install and database: health data does not share a tenant.

## First decisions

| # | Question | Why it cannot wait |
|---|---|---|
| 1 | Domestic market as well as international? | Advertising rules differ: an `audience` flag on rows and one rule file from the first migration |
| 2 | Which CRM receives leads? | Signed webhook through the outbox, or a provider adapter; status lives in the CRM |
| 3 | Which languages, any RTL? | Translation-first editor, RTL inputs, localized URLs, font pairs |
| 4 | Does a patient upload documents? | Private storage, magic bytes, EXIF stripped where the image can be re-encoded: its own regime |
| 5 | Has the client approved a design? | Then it wins: record departures in a deviations table, and agents do not "modernise" approved sections |

## Surfaces

| Surface | Users | Template and profile | Lane | Density |
|---|---|---|---|---|
| Patient site | Visitors, often an older audience, on phones from ads | frontend, `ui`, `frontend.rendering=next` | `hand-built` | Airy, photo-led |
| Panel | Coordinators, editors | frontend, `admin` | `altek-ui` | Dense; coordinators on phones at 280 to 390 px |
| API, worker | — | backend, `backend.framework=nestjs`, `backend.generic_crud` | — | — |

## Core model

Lead (reference, channel, source, status, assignee, `version`, consent evidence, separate marketing opt-in, attribution, attachments, notes, status history, CRM state, anonymised flag) · contact click (reference with a channel prefix) · feedback · about twenty translatable content types through a generic resource pattern · home sections · settings groups · languages · UI-message overrides · media (focal point, alt per locale, usages).

Lead pipeline, free-form with a history row each: New → Contacted → Records received → Doctor assessment → Treatment plan → Quotation → Follow-up → Booked → Arrived → Completed, plus Lost and Spam exits.

## Screens

| Family | Screens | Page type |
|---|---|---|
| Site: home | CMS-ordered sections | Landing |
| Site: catalog | Treatments and doctors, index and detail; never a price | Listing, detail |
| Site: proof | Reviews, before and after, clinic, journey | Content |
| Site: conversion | Contact, FAQ, thank-you (noindex) | Form |
| Panel: overview | Period in the URL, KPIs, charts, recent leads (permission) | Report |
| Panel: leads | List and board as a view toggle, peek, record | List, Record |
| Panel: channel clicks | Clicks with click-to-lead conversion | List |
| Panel: content | One generic list and editor per type | List, Editor |
| Panel: home sections, media, settings, languages, UI messages | | Settings, List, Editor |
| Panel: team and system | Users, account, audit, outbox, jobs | List |

## UX rules of this family

- **Trust before the ask.** Reassurance (what happens next, the coordinator's card with photo and languages) sits directly above the form, and the form sits high in the section order.
- **Every page is one step from conversion**, and every dead end offers a human channel.
- **Prices are never published:** the block parser drops a price block from every public read, and no `offers` markup exists.
- **Reviews are typed by hand, never imported,** and shown in the language written. A patient photo needs written consent.
- **Before and after** is a real slider ([standards/marketing-widgets.md](standards/marketing-widgets.md)).
- **A coordinator's phone is a target device:** no horizontal overflow at 280 to 390 px.

HARD RULE: code never tests a literal locale for market rules. One helper (`isDomestic(locale)`, `shownTo(audience, locale)`) gates what may render, every public read filters by `audience`, and a page not shown to the market answers 404 with `alternates` listing only languages that show it.

## Integrations and compliance

Everything regulatory is (unverified) until confirmed against the official text.

| Topic | Consequence |
|---|---|
| Domestic advertising rules | No before and after, no travel offer, no "free", "guarantee" or "100 %" wording, one allowed review source; copy rules live as data and seed |
| Personal data law, special-category health data | Consent text version and time stored; separate unticked marketing opt-in; erasure anonymises in one transaction and keeps statistics and evidence; every file view audited |
| Patient uploads | At most 6 files of 10 MB; JPEG, PNG, WebP, HEIC, HEIF, PDF by magic bytes; images re-encoded to drop EXIF and GPS, except a HEIC or HEIF that cannot be decoded, which stays private as uploaded; a token valid 24 h; unattached files purged hourly; the lead carries tokens only |
| CRM | Signed outbound webhook, or a provider adapter; only new leads are pushed |
| Bot protection | Honeypot, fill time, invisible captcha, per-IP limit |
| Analytics | Consent Mode v2 default denied |
| Site revalidation | Tagged cache expired by the outbox |

Staff mail carries reference, first name, country, treatment, locale and source only. A CSV export is ≤ 10,000 rows, formula-guarded and audited. Dashboards run in the clinic's business-day timezone.

## Build order

1. Content model, generic resources, media, languages.
2. Site: home sections, catalog, SEO machinery, consent.
3. Lead form, channels, attribution, CRM delivery.
4. Lead pipeline panel, then domestic-market gates.
5. Launch checklist: native-speaker copy, alt text in every language, robots switch.

## Anti-patterns

- A price field in the config "just in case".
- A country or locale check spread across components.
- A bare `wa.me` link.
- Patient data in a toast or a staff mail.
- An imported review.
