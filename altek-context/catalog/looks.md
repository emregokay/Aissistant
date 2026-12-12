# Looks — proven visual directions

Kit-side only, never emitted. A style pack (`templates/*/design-styles/`) says what a style is in general; a **look** records a
direction that shipped: the base pack plus the decisions that made it recognisable. Pick a look at interview Q3 as the
starting answer, then fill in this project's brand seed. Generation still instantiates exactly one style pack, and the look's
decisions go into the generated `standards/design-language.md`. Values below come from shipped products, anonymized; brand
seeds are the customer's own and are never copied.

| Look | Base pack | Theme | Fits | Density | Lane | Feel |
|---|---|---|---|---|---|---|
| [control-room](#control-room) | kit language + one `dark-aurora` zone | dark default, both | `ops-platform`, developer tools, monitoring | high, quiet | `altek-ui` | Premium, calm, technical |
| [quiet-enterprise](#quiet-enterprise) | `enterprise-clean` | light default, both | `erp`, `crm`, most panels | high | `altek-ui` | Reliable, fast, respectful of a working day |
| [warm-console](#warm-console) | hand-built, `enterprise-clean` discipline | light only | small panels, store admin | medium-high | `hand-built` | Designed, not templated |
| [near-mono-retail](#near-mono-retail) | `minimalism` | light only | `ecommerce` storefront, product-led brands | low | `hand-built` | Considered, premium, the product carries the colour |
| [editorial-precision](#editorial-precision) | `editorial-big-type` discipline + one glass zone | light with dark sections | `corporate-site`, technical brands | low | `hand-built` | Precise, confident, typographic |
| [magazine-hospitality](#magazine-hospitality) | `editorial-big-type`, adapted | light with deep sections | `health-tourism`, `travel-agency` storefront, hospitality | low | `hand-built` | Calm, exclusive, trust before persuasion |
| [civic-dense](#civic-dense) | `enterprise-clean` | light only | `recruiting`, public services, one language across public and panel | medium-high | `hand-built` | Competent, respects your time, runs on old hardware |
| [dark-gallery](#dark-gallery) | `editorial-big-type`, adapted | dark only, ground from the panel | `brand-showcase`, product-led luxury | low | `hand-built` | Slow, heavy, quiet; the object is the sculpture |

## What every look shares

These held across every shipped direction. A new look that drops one needs a stated reason.

- The brand is rationed: primary action, focus, active navigation, selected state. Never a surface, a heading or a rule.
- The raw brand seed usually fails as text on a light ground. Measure, then use a darker fill for actions and keep the seed for marks.
- White is not automatically the label on a brand fill: use white or ink, whichever passes on that fill.
- One secondary treatment, in one named and bounded zone. Never a second style pack.
- Dense surfaces get a quiet variant: hairlines return and gaps compress. Whitespace-only separation fails on a 10-row table.
- Numbers line up: `font-variant-numeric: tabular-nums` wherever a column of figures exists.
- Elevation is hairlines plus surface steps. One or two shadow levels; the tallest belongs to overlays.
- Hierarchy comes from size, weight 400/500/600 and space, not from bold or colour.

## control-room

Someone who opens it beside the kit's catalog sees one family, in the brand's colour.

| Decision | Value |
|---|---|
| Neutrals, surfaces, radii, elevation, motion | The kit's, untouched: radii 4/6/10/14/16, three elevation tiers |
| Brand | Nine members (`--brand`, `-fg`, `-ink`, `-hover`, `-soft`, `-tint`, `-ring`, `-ring-soft`, `-on-dark`) tuned by hand when the kit's helper misses a floor, asserted by a contrast test against the installed kit |
| Dark brand | Raise one channel only as far as 4.5:1 on the hardest ground demands; keeping the logo's hue exactly can land on a washed salmon |
| Where brand shows | Where the kit's components use it, and on no page surface of the project's own |
| Type | One variable sans for display, body and mono-adjacent labels; 13 to 14 px read for hours; a pack's serif display is refused and the deviation recorded |
| Motion | Routes, tabs and sections arrive with a short rise; first-paint rows in a capped stagger; a skeleton fades into content; a slim brand line says a route is loading. CSS on kit keyframes; nothing blocks input or moves layout; only the aurora and a shimmer run on an idle page |
| The zone | Dark-aurora in exactly two places: the sign-in screens and the Home header band. One layer per page, `pointer-events: none`, opacity ≤ 0.35, blur 80 px, 30 s transform-only drift, static under reduced motion, `contain: paint` on the band |
| Inside the zone | Primary-text colours and filled buttons only. A link, a ghost button or subtle text sits on a card, never on the band (measured failures) |
| Status | Severity maps to kit tones; `unknown` is grey, never green, never red |
| Hue collision | When the brand sits near the danger hue, primary and destructive fills differ by label and icon, never colour alone |

## quiet-enterprise

The screen is quiet so the record is the loudest thing.

| Decision | Value |
|---|---|
| Neutral | One navy-cast ink ramp: app ground `#F3F4F9`, surface `#FFFFFF`, inset `#E6E8F0`, body text `#212539` |
| Shell | Sidebar on the dark ink in both themes; 240 px sidebar, 64 px header, content max 1440 px, 24 px page padding, 16 px grid gap |
| Where life comes from | The chart palette, tinted icon tiles and badge grounds, never brand on surfaces. "Make it feel more branded" is refused |
| Charts | Six series colours in a fixed order, none grey; a value's meaning has its own tone tokens |
| Type | Inter, `-0.01em`; JetBrains Mono for codes and quantities; a brand display face only on sign-in and report covers |
| Tables | Row 40 px; `th` 11 px uppercase muted on the inset; `td` 13 px; row actions as text or menu |
| Shape | 6 button · 10 input · 14 card · 16 overlay; nothing above 16 reads enterprise |
| Motion | Informational only: overlays, drawers, count-ups |

## warm-console

For a small hand-built panel that must not look like a template. Five decisions make it itself:

1. **Warm paper, not grey.** A ground like `#f2efe9` under white cards. Grey reads as a default template.
2. **Sans for the interface, mono for data.** Identifiers, quantities, dates, column heads and eyebrow labels in mono: it stops a dense table reading as prose.
3. **Hairlines, one elevation.** One shadow lifts a card off the paper; only an overlay rises higher.
4. **Colour is state.** Many statuses map to five tonal families, so a screen with no problems is nearly monochrome and a warning is genuinely visible.
5. **Restraint on rows.** Row actions stay neutral until touched; sixty rows are not a fruit salad.

One accent, on the primary action of a flow, the active nav item, the focus ring and the revenue line. Controls 36 px (30 small, 42 large); rail 256 px collapsing to 68. Never coloured stat cards, an icon in a brand circle, gradient headers or emoji.

## near-mono-retail

The clothes carry the colour; the interface does not compete.

| Decision | Value |
|---|---|
| Palette | White page, near-black type and primary fill, one accent budgeted to price emphasis, primary action and active state: keep it countable, a handful of nodes |
| Greys | Three block greys whose steps are almost invisible on purpose; space separates sections, not tone |
| Type | One geometric sans; every heading weight 500, tracking `-0.02em`; size and space carry hierarchy; never opacity on text |
| Product card | Borderless, image-led, aspect ratio about 342:486, radius 16, 6 px info gap, no border or shadow: bounded by grid gap and image edge |
| Controls | Pill buttons 13 × 32 px padding; inputs 50 px high, radius 6, floating label |
| Elevation | One shadow; depth from the scrim |
| Motion | Fast and nearly invisible: fades, small translates; nothing past 0.6 s, no spring, no parallax |
| Quiet variant | Cart, checkout, account: hairlines return, gaps drop from 24/30 to 12/15; the accent marks the total and nothing else |

## editorial-precision

Typography is the design, hairlines are the structure. Proportions: about 80 % editorial, 15 % precision layer (thin system diagrams, mono micro-labels, real interface fragments), 5 % glass.

| Decision | Value |
|---|---|
| Type | One variable sans plus one mono, never a third. Display `clamp(2.5rem, 6.4vw, 4.5rem)`, leading 1.02, tracking −0.025em; h2 `clamp(1.9rem, 3.2vw, 2.75rem)`; body 16 to 19 px, leading 1.6, max 68ch; eyebrow mono 12 px, 0.08em, uppercase |
| Surfaces | Flat print: rules and space, no shadow. Radius 8 (4, 12). Pills exist only on the nav capsule and primary CTAs |
| Accent | The seed fails as text (2.85:1 on paper): fills and marks only; the primary CTA is accent fill with an ink label |
| Hover signature | One motif everywhere: corner brackets fade and slide 6 px into place around the unit, 200 ms. A second hover language is refused |
| Inputs | Bottom rule only; on focus a 2 px line draws left to right; label above, never placeholder-only |
| Motion | Runs once: micro 160 to 240 ms, section 300 to 500, headline 500 to 700. No spring, loop, parallax or scroll-jacking. Headlines authored as an array of lines, so per-letter animation is structurally impossible |
| Imagery | Real interface fragments and diagrams that explain a system. Never a stock photo, glowing orb or 3D blob |
| Glass | The floating nav and its menu only: fill ≥ 0.82 opacity, contrast judged on the worst backdrop, focus ring outside the border, `contain: paint`, never animated, opaque under `prefers-reduced-transparency`, unprefixed property only (a hand-written `-webkit-` twin makes the CSS build drop the standard one) |
| Proof | Never a fabricated metric, logo or testimonial |

## magazine-hospitality

A print magazine crossed with a five-star hotel: trust before persuasion.

| Decision | Value |
|---|---|
| Palette | White and pale-tinted grounds taking turns, flat deep navy sections, one brand for buttons, thin lines, numbers and small labels, a warm whisper for stars and tiny highlights (graphics only: it fails as text) |
| Type | A serif display (Playfair class) over a neutral sans; display `clamp(3.25rem, 7vw, 6rem)`, leading 0.98; serif at small sizes only for titles, quotes and numbers. RTL locales get their own pair and looser line height |
| Shape | Image cards radius 22, pill buttons, no card shadow; a soft tinted shadow replaces blur on fixed bars for scroll performance |
| Motion | One easing, three short durations; reveals rise 18 px; clip-path wipes on images; slow Ken Burns; a light page transition. Springs only for pointer or scroll-following chrome |
| Texture | None: a film-grain overlay was dropped for scroll performance |
| Quiet variant | Legal pages: 760 px reading column, 1.05rem / 1.8; fact sheets use hairline rows, no zebra |
| Re-skin | The look is seeded per customer from one token set, so a second clinic is a token change |

## civic-dense

One language for a citizen reading a listing and an employer working a list for an hour.

| Decision | Value |
|---|---|
| Palette | A neutral ramp carries about 95 % of every screen; brand on actions only; a secondary accent bound to ONE zone (progress and completeness indicators), never chrome |
| Type | A warm humanist family with strong Latin Extended (Plex class): holds at table density and renders the local alphabet correctly. Load `latin-ext` explicitly |
| Shape | 8 · 12 · 16 px, clamped: oversized radii read consumer |
| Cost | Zero blur, zero texture: office hardware is a real constraint |
| Motion | Informational only; a decorative hero with particles and orbs is out of contract |

## dark-gallery

The object is the sculpture: the interface steps back into a dark room. Departs from "What every look shares" on one point: radius 0 and no elevation at all, since hairlines and raised ground do the work.

| Decision | Value |
|---|---|
| Palette | Ground `#0E0E0D`, raised `#161615`, ink `#EDEAE4`, muted `#8C8A85` (5.6:1), line = ink at alpha 0.12. One accent for tiny marks only: numbers, errors, selection, never an area. A steel grey for drawings and progress |
| Type | One family, display weight 300, tracking −0.02em, line height 1.05, never hyphenated. Hero 52 → 208 px, page word 15vw capped 240 px, section `clamp(52px, 8vw, 128px)`. Body 15 / 1.7, label 11 px uppercase 0.2em, nothing below 11 px, tabular numerals |
| Surfaces | Radius 0, no shadow, no gradient. Hairlines separate; raised ground only on footer, sheets and menus. Only swatches and dots are round |
| Imagery | Fixed frames (card 4:5 capped 420 px, gallery 1:1 ≤ 70svh) on a brushed-steel fallback, never an empty box. Per-slot CSS tones (`grayscale(0.3) brightness(0.82)` on cards). Text on a photo sits on a ground-coloured scrim; photo areas stay dark under any palette |
| Motion | Reactions ≤ 0.4 s, scroll reveals 0.8 to 1.0 s, first hero 1.2 / 1.4 / 1.6 s. Text on `cubic-bezier(0.22, 1, 0.36, 1)`, frames and hovers on `cubic-bezier(0.76, 0, 0.24, 1)`. Text rises from a mask, images clip-wipe with a 1.15 → 1 settle. No custom cursor, no blur anywhere |
| Shell effects | Intro once per session ≤ 1.4 s, route curtain 0.7 s, wheel smoothing lerp 0.16. The client asked for these on the live site after a flow pass at lower numbers read as a jump; they are above the template's defaults for interaction effects, so a project picking this look confirms each by name |
| Signature, controls | A line draws left to right 1.0 s; link text rolls 0.7 s; a card's detail shot wipes in; touch shows none of it. One filled rectangle per group in the ink colour; every other action a text link. Inputs: a bottom rule, a line draws on focus 0.7 s |
| Re-skin | The client may pick ground and ink in the panel; the other tokens derive with contrast floors |

## Adding a look

A look enters here only after it ships. Write the decisions with values, drop the customer's name and brand seed, and name which family it fits. A failed direction belongs in the family's Anti-patterns instead.
