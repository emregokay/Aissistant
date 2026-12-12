# Example: Landing Page (ui profile)

Reference implementation of the {{PROJECT_NAME}} public landing page. Normative rules live
in `standards/marketing-and-landing.md`, `standards/seo-meta-and-social.md`, and
`standards/analytics-and-consent.md` — this file shows how they compose, defining no new rules.

## Page anatomy

| # | Section | Contract it demonstrates |
|---|---|---|
| 0 | `<PageMeta>` + `<JsonLd>` | Home title (no template) · canonical · OG · Organization JSON-LD |
| 1 | Hero (60/40 offset) | Display clamp · ONE primary CTA · preloaded LCP image with dimensions |
| 2 | Social proof band | Real numbers, grayscale logo discipline |
| 3 | Bento feature grid | Scroll-reveal via `animation-timeline: view()`, once |
| 4 | Pricing | Highlight-one · no-layout-shift interval toggle |
| 5 | Footer | Link columns, no orphan CTAs |

## Route & SEO head

```tsx
// src/features/marketing/pages/LandingPage.tsx
import { PageMeta } from "@/lib/seo/meta";
import { JsonLd } from "@/lib/seo/json-ld";
import { env } from "@/lib/env";

const organizationLd = {
  "@context": "https://schema.org", "@type": "Organization",
  name: "{{PROJECT_NAME}}", url: env.SITE_URL, logo: `${env.SITE_URL}/logo.svg`,
  sameAs: SOCIAL_PROFILES, // official profile URLs — required for Organization
};

<PageMeta
  title="{{PROJECT_NAME}} — {{ONE_LINE_DESCRIPTION}}" // home title: template not applied
  description={HOME_DESCRIPTION}                      // 140–160 chars, unique
  path="/"
/>
<JsonLd data={organizationLd} />
```

Next variant: `<PageMeta>` becomes the route's `generateMetadata` export
(`standards/seo-meta-and-social.md` §Next variant); `<JsonLd>` stays; everything below is unchanged.

## Hero — 60/40 offset composition

```tsx
import { preload } from "react-dom";
import { Link } from "react-router";
import { Button } from "@/components/ui/button";
import { track } from "@/lib/analytics/track";

const HERO = { src: "/img/hero-1200.avif", width: 1200, height: 900 };
preload(HERO.src, { as: "image", fetchPriority: "high" }); // module scope — before first paint

function Hero() {
  return (
    <section className="mx-auto grid max-w-6xl items-center gap-12 px-6 py-24 lg:grid-cols-[3fr_2fr]">
      <div className="max-w-[52ch]">
        <h1 className="type-display text-balance">Every {{RESOURCE}}, priced right, in one place</h1>
        <p className="mt-5 max-w-[44ch] text-lg text-muted">{{ONE_LINE_DESCRIPTION}}</p>
        <div className="mt-8 flex items-center gap-3">
          <Button size="lg" asChild onClick={() => track("cta_clicked", { placement: "hero" })}>
            <Link to="/signup">Start free</Link>
          </Button>
          <Button size="lg" variant="ghost" asChild><Link to="/demo">Watch demo</Link></Button>
        </div>
      </div>
      <img
        src={HERO.src} width={HERO.width} height={HERO.height}
        alt="{{PROJECT_NAME}} dashboard showing a live {{RESOURCE}} list"
        fetchPriority="high" decoding="async"
        className="rounded-[var(--radius-xl)] shadow-[var(--shadow-3)] lg:translate-y-6 lg:-mr-10"
      />
    </section>
  );
}
```

```css
/* globals.css — display type utility (values per standards/design-tokens.md) */
.type-display {
  font-family: var(--type-display);
  font-size: clamp(2.25rem, 1.1rem + 4.2vw, 4.25rem);
  line-height: 1.05; letter-spacing: -0.02em;
}
```

Rules composed here (one primary per viewport, 60/40 offset, LCP image dimensions and
priority) live in `standards/marketing-and-landing.md` §Hero and §LCP rules.

## Bento feature grid — scroll reveal

```tsx
<section aria-labelledby="features-h" className="mx-auto max-w-6xl px-6 py-20">
  <h2 id="features-h" className="type-display text-3xl">Built for the whole bazaar</h2>
  <div className="bento scroll-reveal mt-10">
    {FEATURES.map((f) => (
      <Card key={f.id} className="p-6">
        <f.icon size={18} aria-hidden className="text-primary" />
        <h3 className="mt-3 font-medium">{f.title}</h3>
        <p className="mt-1 text-sm text-muted">{f.body}</p>
      </Card>
    ))}
  </div>
</section>
```

```css
/* globals.css — landing bento (one 2x2 anchor cell, rest fill) */
.bento { display: grid; grid-template-columns: repeat(6, 1fr); gap: 1rem; }
.bento > :nth-child(1) { grid-column: span 4; grid-row: span 2; }
.bento > :nth-child(n + 2) { grid-column: span 2; }
```

Reveal = the `.scroll-reveal` utility from `standards/motion-system.md` §4 (values, feature
guard and reduced motion live there), applied once to the grid: one reveal group, not one per card.

## Social proof band

```tsx
<section aria-label="Customers" className="border-y border-[var(--border-color)] py-10">
  <p className="text-center text-sm text-muted">Trusted by 2,400+ merchant teams</p>
  <ul className="mt-6 flex flex-wrap items-center justify-center gap-x-12 gap-y-6">
    {LOGOS.map((l) => (
      <li key={l.name}><img src={l.src} alt={l.name} height={24} width={l.width}
        className="opacity-60 grayscale transition-[opacity,filter] hover:opacity-100 hover:grayscale-0" /></li>
    ))}
  </ul>
</section>
```

Static row — no auto-scrolling marquee ("which logos" is answered standing still).
Numbers are real or omitted, never "thousands of happy users".

## Pricing — highlight one

```tsx
const TIERS = [
  { id: "starter", price: { month: 9, year: 90 } },
  { id: "growth", price: { month: 29, year: 290 }, featured: true },
  { id: "scale", price: { month: 79, year: 790 } },
] as const;

{TIERS.map((t) => (
  <Card key={t.id} data-featured={t.featured || undefined}
    className="p-6 data-featured:border-primary data-featured:shadow-[var(--shadow-2)]">
    {t.featured && <Badge>Most popular</Badge>}
    <p className="mt-4 text-4xl font-semibold tabular-nums">${t.price[interval]}</p>
    <Button className="mt-6 w-full" variant={t.featured ? "primary" : "ghost"}
      onClick={() => track("plan_selected", { plan: t.id, interval })}>Choose {t.id}</Button>
  </Card>
))}
```

Highlight-one: `standards/marketing-and-landing.md` §Pricing table. The monthly/yearly
toggle swaps numbers only — `tabular-nums` + fixed card height, zero layout shift.
Footer: 3–4 link columns + legal row; no competing CTA blocks.

## Consent-gated analytics events

```ts
// src/lib/analytics/track.ts — EventMap additions (entry first, then the call)
export interface EventMap {
  // …existing entries
  cta_clicked: { placement: "hero" | "pricing" };
  pricing_interval_changed: { interval: "month" | "year" };
  plan_selected: { plan: string; interval: "month" | "year" };
}
```

| Event | Fires | Payload |
|---|---|---|
| `cta_clicked` | primary CTA click | `{ placement }` |
| `pricing_interval_changed` | toggle change | `{ interval }` |
| `plan_selected` | plan CTA click | `{ plan, interval }` |

Page views come from the router's `page_viewed`; no per-page view event, no referrer payload.
Entry point, consent gate and vendor isolation: `standards/analytics-and-consent.md`.

## Style-pack diff — same page, two skins

The proof of the style layer: restyling this page from Minimalism to Dark Aurora touches
ONE file — `src/styles/style-pack.css` — filling the slot set from
`standards/design-tokens.md`. Zero TSX changes, zero class changes.

```css
/* src/styles/style-pack.css — Minimalism */
:root {
  --surface-1: oklch(0.99 0 0); --surface-2: oklch(0.97 0 0); --surface-3: oklch(0.94 0 0);
  --surface-overlay: oklch(0.99 0 0 / 0.98);
  --shadow-1: none; --shadow-2: 0 1px 2px oklch(0 0 0 / 0.06); --shadow-3: 0 4px 16px oklch(0 0 0 / 0.08);
  --blur-surface: 0px; --border-w: 1px; --border-color: oklch(0.9 0 0);
  --radius-sm: 4px; --radius-md: 6px; --radius-lg: 10px; --radius-xl: 16px;
  --texture: none; --motion-character: 0.9;
  --type-display: "Inter Tight", system-ui, sans-serif;
  --type-body: "Inter", system-ui, sans-serif; --type-mono: "JetBrains Mono", monospace;
}
[data-theme="dark"] {
  --surface-1: oklch(0.18 0 0); --surface-2: oklch(0.21 0 0); --surface-3: oklch(0.25 0 0);
  --border-color: oklch(0.32 0 0);
}
```

```css
/* src/styles/style-pack.css — Dark Aurora (dark-primary) */
:root, [data-theme="dark"] {
  --surface-1: oklch(0.16 0.02 265); --surface-2: oklch(0.2 0.03 265); --surface-3: oklch(0.24 0.04 265);
  --surface-overlay: oklch(0.18 0.03 265 / 0.92);
  --shadow-1: 0 1px 2px oklch(0 0 0 / 0.4); --shadow-2: 0 4px 12px oklch(0 0 0 / 0.45);
  --shadow-3: 0 8px 32px oklch(0.55 0.2 300 / 0.25); /* violet glow */
  --blur-surface: 12px; --border-w: 1px; --border-color: oklch(1 0 0 / 0.1);
  --radius-sm: 6px; --radius-md: 10px; --radius-lg: 16px; --radius-xl: 24px;
  --texture:
    radial-gradient(60% 45% at 15% 0%, oklch(0.45 0.18 300 / 0.22), transparent 70%),
    radial-gradient(50% 40% at 85% 10%, oklch(0.6 0.15 200 / 0.16), transparent 70%);
  --type-display: "Space Grotesk", system-ui, sans-serif;
  --type-body: "Inter", system-ui, sans-serif; --type-mono: "IBM Plex Mono", monospace;
  --motion-character: 1.0;
  --sp-aurora-glow: oklch(0.55 0.2 300 / 0.35); /* style-specific extra, namespaced */
}
```

| What changes | What stays identical |
|---|---|
| Hero backdrop (`--texture` aurora vs none) | Every TSX file and class name |
| Card elevation (glow vs hairline) | Grid structure, 60/40 ratio, bento spans |
| Radii (24px vs 16px xl), display face | Analytics events, SEO block, a11y tree |
| Motion feel (`--motion-character` 1.0 vs 0.9) | The one-primary-CTA and highlight-one rules |

Verification: `git diff --stat` shows 1 file; `grep -rn "aurora\|minimalism" src/features src/components`
returns 0 — components never branch on style name. Full walkthrough: `examples/style-pack-swap.md`.

## Why this reads human-designed

Ties to `standards/design-craft.md`:

- **Intentional asymmetry** — 60/40 hero with an offset image; bento anchored by one 2×2 cell. Symmetric layouts are the #1 AI tell.
- **One focal point per screen** — one primary CTA in the hero, one featured plan. Hierarchy is a decision.
- **Type contrast, not type noise** — one clamped display face against 16px body; large scale jumps, no timid intermediates.
- **Restraint in decoration** — one texture layer or none; logos grayscale until hovered, so color still means "interactive or brand".
- **Motion answers a question** — reveal says "this entered", ≤24px, entry-range only. Nothing loops or floats idly.
- **Honest content** — real customer count, real prices with `tabular-nums`, dimensions on every image. No lorem, no fake stars.

See also: `standards/marketing-and-landing.md` · `standards/seo-meta-and-social.md` ·
`standards/analytics-and-consent.md` · `standards/design-craft.md` ·
`standards/design-tokens.md` · `standards/motion-system.md` · `examples/style-pack-swap.md`
