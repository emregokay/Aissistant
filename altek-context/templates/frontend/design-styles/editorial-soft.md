# Style Pack: Editorial Soft

## Identity

- Era: print magazine crossed with a five-star hotel; a premium service site of the 2020s.
- Feel: calm, confident, exclusive; serif headlines carry the page, photographs are warm.
- Communicates: trust before persuasion: the visitor believes the words before the offer.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| `ui` profile: clinics, hospitality, premium services, travel storefronts | Data-dense admin, dashboard-heavy products |
| Photography is the proof, and the brand wants warmth without template softness | No real photography exists: stock images expose this pack at once |
| An approved design asks for rounded image cards and pill buttons over flat print | The brand wants ink-on-paper severity: use `editorial-big-type` |

HARD RULE: refuse this pack for data-dense admin. Pair an admin tree with `enterprise-clean`.

## Palette strategy

White and pale-tinted grounds alternate with flat deep sections. One brand colour for buttons, lines, numbers and small labels, never a large flat block. A second warm hue is a whisper: stars and small graphics only, never text, never a fill. Deep sections use their own muted text token, and every accent on a deep ground has its own lighter member.

## Token recipe

```css
/* src/styles/style-pack.css — Editorial Soft */
:root {
  --surface-1: #ffffff;
  --surface-2: oklch(0.97 0.012 250);                 /* pale alternate section */
  --surface-3: oklch(0.94 0.014 250);
  --surface-overlay: #ffffff;
  --shadow-1: none;  --shadow-2: none;                /* cards separate by hairline and space */
  --shadow-3: 0 12px 32px -12px oklch(0.25 0.05 260 / 0.25); /* fixed bars and overlays, instead of blur */
  --blur-surface: 0px;
  --border-w: 1px;  --border-color: oklch(0.91 0.012 250);
  --radius-sm: 8px; --radius-md: 12px; --radius-lg: 22px; --radius-xl: 22px;
  --texture: none;
  --type-display: "Playfair Display", Georgia, serif;
  --type-body: "Inter", ui-sans-serif, system-ui;
  --type-mono: ui-monospace, monospace;
  --motion-character: 1;
  --sp-accent: {{BRAND_COLOR}};
  --sp-deep: oklch(0.24 0.05 260);                    /* deep sections */
  --sp-on-deep: oklch(0.95 0.01 250);
  --sp-whisper: oklch(0.70 0.17 50);                  /* stars and graphics only */
  --sp-sheet-radius: 36px;
}
```

A light-to-deep boundary is a rounded sheet edge (36 px, 48 px from `md`) drawn from the neighbour's tone, never a straight cut or a gradient smear.

## Typography direction

| Pairing | Display | Body | Character |
|---|---|---|---|
| Classic magazine (default) | Playfair Display | Inter | High-contrast serif over a neutral sans |
| Warm literary | Fraunces | Inter | Softer optics, friendlier |
| Quiet luxury | Cormorant Garamond | Inter | Thin and elegant; only at large sizes |

Display `clamp(3.25rem, 7vw, 6rem)`, leading 0.98. Paragraphs are always the sans; the serif at small sizes is limited to titles, quotes and numbers, with `lining-nums tabular-nums`. An eyebrow is a 32 px hairline plus an uppercase label.

## Motion character

`--motion-character: 1`, soft and quick. One easing, three short durations. Reveals rise 18 px; images are uncovered by a clip-path wipe; the hero adds a slow Ken Burns. Springs only for pointer or scroll-following chrome. Continuous motion stays on the compositor ([standards/reveal-and-motion.md](standards/reveal-and-motion.md)).

## Component treatments

| Component | Treatment |
|---|---|
| Button | Pill; filled brand or 1 px brand outline; a fill sweeps in from the start edge |
| Card | Image-led, never boxed: 22 px image, micro-label, serif title, an accent hairline; boxed exceptions are named |
| Input | Underline field on the deep form panel: floating label, a focus line drawn in the reading direction |
| Overlay | Solid surface with the soft tinted shadow; a deep full-screen mobile menu |
| Nav | Transparent over the hero, then a near-solid bar with a hairline once scrolled; no blur |

## Quiet variant (data surfaces)

Legal and long pages: a 760 px reading column, 1.05 rem body at 1.8 leading, no hero image. Fact sheets use hairline rows only: no zebra, no vertical rules.

## A11y & performance warnings

- Brand on a deep ground usually fails: measure, and use the lighter member. The focus ring switches on deep and brand grounds.
- Opacity-reduced text fails on deep panels: use the full token. Text over photography sits above a scrim.
- The whisper hue fails as text: graphics only.
- Oversized serif headlines shift layout unless faces load through the framework's font loader.
- No `backdrop-filter` on fixed bars; no film-grain overlay: both were dropped for scroll performance.

## Anti-patterns

- Brand as a section background.
- `box-shadow` on a card.
- A third display face, or the serif for running text.
- Bouncy entrances, parallax on text.
- A straight cut between a light and a deep section.

## Suitability

- Profile fit: `ui` premium service, hospitality, travel storefront: yes. `admin`: refuse.
- Pairs with: warm photography, an `enterprise-clean` admin in a separate tree.
- Never mix: `neubrutalism`, `retro-y2k`, `maximalism`.

See also: `standards/design-tokens.md`, `standards/design-craft.md`, `standards/reveal-and-motion.md`, `standards/accessibility.md`, `standards/performance-budgets.md`
