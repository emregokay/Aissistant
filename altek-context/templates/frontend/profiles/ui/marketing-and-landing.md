# Marketing & Landing Pages — UI Profile

Landing surfaces for {{PROJECT_NAME}} must read as art-directed, not template-filled —
[standards/design-craft.md](standards/design-craft.md) is normative here. Every visual
value comes from tokens ([standards/design-tokens.md](standards/design-tokens.md)).

## Hero

- Default composition: 60/40 asymmetric split with the visual offset (bleeding off-edge
  or overlapping the next section) — a centered 50/50 hero is the fallback, never the
  default (per design-craft).
- Headline: `--type-display`, `font-size: clamp(2.5rem, 6vw, 4.5rem)`, line-height
  1.05–1.1, ≤12 words, `text-wrap: balance`.
- Subhead: `--type-body`, ≤2 lines at desktop, measure 45–65ch.
- Hero visual: real product UI in a browser/device frame, or an abstract token-driven
  gradient — never generic stock photography.

HARD RULE: one primary `Button` per viewport. The secondary action is a ghost button or
text link — two filled primaries side by side is forbidden, and this rule holds for
every section, not just the hero.

```tsx
// features/marketing/components/Hero.tsx — LCP element rules inline
<img
  src="/hero-product.avif"
  alt="Dashboard showing weekly revenue"
  width={1080}
  height={720}
  fetchPriority="high"
  decoding="async"
  className="max-w-full rounded-[var(--radius-lg)] shadow-[var(--shadow-2)]"
/>
```

## First-screen budget

Hero and proof strip share exactly one viewport: a `min-h-dvh` flex column, the hero flexes, the strip is pinned to the bottom. Adding anything to the hero means removing something; the section is not done if the first screen exceeds `100dvh` at 1440×900, 768×1024 or 375×812. A giant wordmark band is in flow and cut at the baseline, which keeps CLS at zero.

Test the first screen at 1366×768 and 1366×657 too: four hero lines ran into their eyebrow on a short laptop, in the approved design as well. Display type on `vw` is also capped by height, `min(10.5vw, (100svh − <chrome>) / <lines × leading>)`, and the hero's height is a minimum. A sticky stage pins only when the screen is ≥ 32rem tall and its card fits under `100svh − 12rem`, else it flows. A spec keeps the eyebrow ≥ 24 px above the headline at 11 viewports.

## Section rhythm

Judge rhythm by the SUM of two adjacent paddings: 120 px each reads as about 240 px; below about 110 px the next heading crowds the viewport when a visitor lands from the nav, above about 128 px the sections read as disconnected panels.

| Property | Rule |
|---|---|
| Vertical padding | 96–128px desktop (`py-24`–`py-32`), 64px mobile — consistent per page, not per section |
| Surface alternation | Alternate `--surface-1` / `--surface-2`; never 3+ adjacent sections on the same surface |
| Rhythm break | Every 3rd–4th section breaks the pattern: full-bleed color band, oversized quote, or the bento grid |
| Headings | One `h2` per section, ≤8 words; optional kicker label (11px, uppercase, tracked, `--color-primary`) above it |
| Width | Text sections max 720px measure; visual sections may go full-bleed |

Type scaled in `vw` outgrows columns that do not scale with it. Give the word the full grid and put its neighbour on the next row, or size it from its column (`min(var(--token), 39cqw)` on an `@container` holder). An e2e spec measures each `h1` line box against all other text at 768, 820, 1024, 1180, 1280, 1366 and 1440 px: a 15vw word once ran through its intro at 5 widths, the approved design included.

## Bento feature grid

- 12-column grid, `gap-4`; mixed spans are mandatory — uniform cards are a card grid,
  not a bento. Default recipe for 6 features: one 2×2 anchor tile, two 2×1 wide tiles,
  three 1×1 tiles. Mobile: single column, anchor tile first.
- Every tile: mini-visual (UI fragment, ghost chart, or animated lucide icon — token
  colors only) + title (≤4 words) + one benefit sentence.
- Hover: `translateY(-2px)` + shadow step `--shadow-1 → --shadow-2`, 150ms `--ease-out`,
  transform/opacity only.
- Tiles are `--surface-2` on `--surface-1` (or inverse), radius `--radius-lg`.

## Social proof band

- Logo row: 5–7 logos, single row, desaturated at rest (`filter: grayscale(1)`,
  `opacity: 0.55`), full color on hover/focus; equal optical height ~28px.
- Testimonial card contract: quote ≤2 sentences, 40px avatar, name, role + company —
  all four fields required, no anonymous quotes. Max 3 cards visible; no
  auto-advancing carousels — user-driven scroll/arrows only.
- A metric line ("12,000 teams ship with {{PROJECT_NAME}}") outranks a logo wall when
  real numbers exist. Never invent numbers or logos — placeholder content is labeled.

## Pricing table

- Highlight-one rule: exactly ONE plan carries `data-featured` — elevated card
  (`--shadow-2`, primary border, "Most popular" badge) and the only filled primary CTA;
  other plans get ghost buttons.
- Default: 3 plans; monthly/annual toggle with "save N%" `Badge`; price in
  `--type-display` with currency and period in small text.
- Feature comparison is a real `<table>`: `<th scope="col">` per plan,
  `<th scope="row">` per feature; check/dash icons carry `<span className="sr-only">`
  "Included"/"Not included" — a bare icon is not a value.
- Per-cell tooltips only via keyboard-reachable triggers, never title attributes.

## Scroll reveal

Below-the-fold sections reveal once on entry via CSS `animation-timeline: view()`. Values (opacity
floor, translate), implementation, feature-detect guard and reduced-motion behavior live ONLY in
[standards/motion-system.md](standards/motion-system.md) §4.

- The hero NEVER scroll-reveals — it is the LCP and renders visible immediately.
- Reveal is progressive enhancement: initial reveal state is applied inside the same
  `@supports (animation-timeline: view())` guard, so unsupported browsers see static
  content, never a blank page.
- One reveal pattern per page; stagger inside a section ≤3 groups. No parallax on
  text; no scroll-hijacking anywhere. Cursor, smooth-scroll, preloader and page-curtain
  effects exist only when the user confirmed them, within the limits of
  [standards/performance-budgets.md](standards/performance-budgets.md) §Interaction effects.

## LCP rules

| Rule | Detail |
|---|---|
| Preload the hero image | `<link rel="preload" as="image" href="/hero-product.avif">` in the root `index.html` |
| Explicit dimensions | `width` + `height` attributes always — CLS ≤0.1 ([standards/performance-budgets.md](standards/performance-budgets.md)) |
| Format | AVIF with WebP fallback via `<picture>`; hero ≤120KB |
| Priority | `fetchPriority="high"` on the LCP image; every below-fold image `loading="lazy"` |
| Text-LCP | Display font loads `font-display: swap` with a size-adjusted fallback — headline never waits for the webfont |
| Video hero | Requires a poster image (the poster is the LCP); autoplay muted only, with a pause control |

HARD RULE: on first load, never lazy-load, animate in, or scroll-reveal the LCP element.

### Next variant

Next.js App Router: replace the manual preload with `next/image` `priority`, rendered from a client component
([standards/public-rendering.md](standards/public-rendering.md) §First load); metadata
per [standards/seo-meta-and-social.md](standards/seo-meta-and-social.md) moves into the
route's `metadata` export.

## Copy voice

- Benefit-led headlines: lead with the outcome ("Ship invoices in minutes"), not the
  feature ("Invoice management module").
- Sentence case everywhere — headings, buttons, nav, badges. Title Case is forbidden.
- Numbers beat adjectives: "Deploy in 90 seconds", never "Blazingly fast".
- Primary CTA label = verb + object ("Start free trial", "Book a demo"). "Submit",
  "Click here", and "Learn more" are forbidden on primary CTAs ("Learn more" is
  acceptable as a secondary link).
- No exclamation marks in headlines; jargon only when the audience is technical.

## Honesty

No fake scarcity or urgency, no exit-intent popup, no chat widget that opens itself, no content gated behind an e-mail address. No Lorem, TBD or "Coming soon": a section whose copy is not ready does not ship. Every number is verifiable and carries its period and baseline, otherwise use a qualitative claim. Keep a banned-phrase list per site, in every locale. A promotional claim needs a rule in the backend behind it.

## Anti-patterns

- Centered 50/50 hero as the default composition.
- Two filled primary buttons in one viewport.
- Stock photos of handshakes/laptops; fabricated logos or metrics.
- Auto-advancing testimonial carousel.
- Uniform-span "bento" grid (that is a card grid — name it honestly).
- Scroll-reveal CSS restated locally instead of linked from motion-system.
- Hex colors, raw px shadows, or `!important` in marketing sections — tokens only.

See also: [standards/design-craft.md](standards/design-craft.md) ·
[standards/motion-system.md](standards/motion-system.md) ·
[standards/performance-budgets.md](standards/performance-budgets.md) ·
[standards/seo-meta-and-social.md](standards/seo-meta-and-social.md) ·
[standards/app-shell-ui.md](standards/app-shell-ui.md) ·
[standards/conversion-and-onboarding.md](standards/conversion-and-onboarding.md) ·
[examples/ui-landing-page.md](examples/ui-landing-page.md)
