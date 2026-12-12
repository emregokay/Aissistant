# SEO, Meta & Social Sharing

Applies to every public route of the `ui` profile (landing, pricing, blog, docs);
authenticated routes are `noindex` and out of scope. One module owns all meta output:
`src/lib/seo/meta.tsx`. Absolute URLs come from `env.SITE_URL` (`src/lib/env.ts`).

## Titles, descriptions, canonical

| Field | Rule |
|---|---|
| Title template | `%s · {{PROJECT_NAME}}` — page part first, brand last |
| Homepage title | `{{PROJECT_NAME}} — {{ONE_LINE_DESCRIPTION}}` (template not applied) |
| Title length | ≤60 chars total; unique per route |
| Description | 140–160 chars, active voice, one benefit + one concrete noun; unique per route |
| Canonical | Absolute `https://`, lowercase path, no trailing slash, no query params (`?page=` on paginated lists is the only exception) |

HARD RULE: every indexable route renders exactly one `<PageMeta>` with title, description, and canonical.

```tsx
// src/lib/seo/meta.tsx — the ONLY meta emitter (React 19 hoists these into <head>)
export interface PageMetaProps {
  title: string;        // page part only; template appends " · {{PROJECT_NAME}}"
  description: string;  // 140–160 chars
  path: string;         // canonical path, e.g. "/pricing"
  ogType?: "website" | "product" | "article";
  image?: string;       // absolute URL, 1200×630; default `${env.SITE_URL}/og/default.png`
  noindex?: boolean;    // authed/utility pages
}
export function PageMeta(props: PageMetaProps) { /* title, description, canonical, og:*, twitter:* — nothing else emits meta */ }
```

## OG / Twitter card contract

Image: **1200×630** (1.91:1), ≤300KB, absolute URL, 80px text-safe margin. Always emit
`og:title/description/url/site_name/image` (+ `:width`/`:height`) and `twitter:card:
"summary_large_image"`. One card template per page type:

| Page type | `og:type` | Image template |
|---|---|---|
| Home / generic | `website` | Static brand card (logo + tagline) |
| Product / pricing | `product` | Generated: product name + price ribbon on brand surface |
| Article / blog post | `article` | Generated: title + author + date, ≤2 lines of title |

## Share images

Every share and JSON-LD image goes through one helper returning a 1200×630 JPEG: some chat previews do not show WebP, and their thumbnail is the square middle of the image. Photos are cut around their focal point. The route is allowed in robots.txt.

## JSON-LD

States only what the page shows: FAQPage once per question set; no rating, price or `offers` unless the page shows them; empty lists emit nothing.

One helper emits all structured data (max two `JsonLd` blocks per page) — inline `application/ld+json` strings outside it are forbidden.

```tsx
// src/lib/seo/json-ld.tsx — the ONLY JSON-LD emitter
export function JsonLd({ data }: { data: Record<string, unknown> }) {
  return <script type="application/ld+json"
    dangerouslySetInnerHTML={{ __html: JSON.stringify(data) }} />;
}
```

| Page type | Schema | Required fields |
|---|---|---|
| Home | `Organization` | `name`, `url`, `logo`, `sameAs` (social profiles) |
| Product / pricing | `Product` | `name`, `description`, `image`, `offers { price, priceCurrency }` |
| Article / blog post | `Article` | `headline`, `datePublished`, `dateModified`, `author`, `image` |

## Sitemap & robots

robots.txt is closed until an admin switch marks the site indexable, and keeps its last good copy if the API fails: an outage once cached `Disallow: /` for an hour. When open, repeat the rules in a group naming the answer-engine search crawlers, so a later rule on `*` cannot shut them out. Paginated lists are self-canonical; a page past the last is a 404. Check with view-source: title, canonical, hreflang and JSON-LD present without JavaScript.


- `scripts/generate-sitemap.ts` runs during `build`: reads the public-route manifest
  (`src/app/routes.public.ts` — the list the prerenderer also uses) and emits
  `dist/sitemap.xml` with `lastmod`. Excludes `noindex`, authed, and redirect routes.
- `public/robots.txt`: allow all + `Sitemap:` line. Block non-production deploys with
  an `X-Robots-Tag: noindex` host header — never a committed Disallow-all robots.txt.

## SPA caveat & prerender (default)

HARD RULE: social scrapers (Facebook, X, LinkedIn, Slack, WhatsApp) do not execute
JavaScript — every public route must carry its meta in the served HTML.

Default (Vite SPA): a prerender step in `vite build` renders each route in
`src/app/routes.public.ts` to static HTML with `<PageMeta>` and `JsonLd` output baked
in; hydration takes over on load. Adding a public route = adding it to that manifest,
which keeps sitemap and prerender in sync.

### Next variant (App Router)

Meta moves to the `generateMetadata` export per route; `app/sitemap.ts` and
`app/robots.ts` replace the build script; `opengraph-image.tsx` generates the
1200×630 card per route. SSR removes the prerender caveat; every other rule in this
doc applies unchanged.

<!-- IF:i18n.multi -->
## hreflang (i18n Mode B)

Only with the i18n-library mode from [standards/i18n.md](standards/i18n.md):

- Locale lives in the path prefix (`/en/pricing`); `<PageMeta>` emits one absolute
  `<link rel="alternate" hreflang="…">` per active locale plus `x-default`.
- The set is reciprocal — every locale variant lists all variants, itself included.
- Canonical is same-locale, never cross-locale; `x-default` → the `{{PRIMARY_LOCALE}}` variant.
<!-- /IF -->

## Share-preview testing checklist

- [ ] `curl -A "facebookexternalhit/1.1" <url>` — og tags present in raw HTML, no JS needed
- [ ] Facebook Sharing Debugger, X Card Validator, LinkedIn Post Inspector render title + image
- [ ] `og:image` absolute, 1200×630, ≤300KB, readable at thumbnail size; re-scrape after any og change
- [ ] Title ≤60 chars and unique; description 140–160 chars
- [ ] Paste the URL in Slack/WhatsApp — the unfurl shows the intended card
- [ ] Rich Results Test passes; a `?utm_source=…` URL canonicalizes to the clean URL

## Anti-patterns

- Meta set in `useEffect` or after data load — invisible to scrapers.
- Relative `og:image` URL — renders blank in every scraper.
- Same title or description reused across routes; keyword-stuffed prose.
- Inline `application/ld+json` strings outside the `JsonLd` helper.
- Canonical carrying query params, uppercase, or a trailing slash.
- Committed Disallow-all `robots.txt` for staging.

See also: [standards/marketing-and-landing.md](standards/marketing-and-landing.md) ·
[standards/i18n.md](standards/i18n.md) · [standards/analytics-and-consent.md](standards/analytics-and-consent.md) ·
[standards/routing-and-navigation.md](standards/routing-and-navigation.md) · [standards/performance-budgets.md](standards/performance-budgets.md)
