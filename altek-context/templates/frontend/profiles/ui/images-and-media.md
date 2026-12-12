# Images and media

The same full-size original was served to a 1488 px grid and a 375 px phone. A map embed alone is a 1 MB third-party request that sets cookies, and it loaded with every contact page.

## One image primitive

CMS and product imagery render only through one primitive: AVIF or WebP, `sizes` that match the real rendered width, an explicit aspect box the parent reserves, a blur or dominant-colour placeholder, `loading="lazy"` below the fold, preload only the LCP candidate.

| Tier | Quality |
|---|---|
| Thumbnails | 60 |
| Default | 75 |
| Where compression shows first (hero, before and after, product macro) | 85 |

- A photo cover-cropped into a frame needs more pixels than the box is wide: pass the frame ratio and scale `sizes` by source aspect divided by frame aspect.
- A stock-photo CDN is asked for the rendered width. Never set a global image loader: it switches the optimizer off for CMS media.
- A product card keeps `width` and `height` at the card ratio and `object-fit: cover`.
- Media tiles have a FIXED ratio with a default when the record lacks one: a guess beats a reflow.

Budget: product image bytes for one 16-card listing page at most 900 KB.

## Text over a photograph

axe cannot judge text over a photograph. A pixel probe measures every header and hero-label box at each width and reports the count under 4.5:1 and the worst box: one site read 124 of 346 boxes under it, worst 1.01:1, in the approved design too.

- Never put `mix-blend-mode: difference` ink over a photograph: over a mid-tone it equals its ground.
- Draw plain ink. When the owner can replace the photograph, derive the layer from it: the server samples a 120 px rendition of the crop shown and returns the smallest ink opacity (0 to 0.6, step 0.02) that brings the band's 90th-percentile luminance to ≤ 0.10. A dark photograph or a failed sample gets 0, and a new photograph is measured on its next render.

## Embeds

An embed that sets cookies or weighs about 1 MB (map, video player, social feed) renders a same-size placeholder with an explicit button ("Show map") and a plain alternative link ("Open in Google Maps"). Only the click mounts the lazy, titled `<iframe>`, and focus moves into it, because the focused button is gone.

A YouTube or Vimeo embed renders a poster and uses the privacy-enhanced domain: an iframe that loads on page open writes a third-party cookie for every visitor before any consent.

## Ambient video

A looped ambient video gets no `src` until within 200 px of the viewport, uses `preload="none"`, plays only while visible, never under reduced motion or Save-Data (the poster is the fallback), and its source never appears in server HTML. Films with sound load only when the lightbox opens.

A self-hosted video may draw its own control bar only if it also owns the keyboard model: a real `input[type=range]` scrubber, `aria-valuetext` in words, the bar never hidden while a control inside it has keyboard focus, poster mandatory, captions track.

## Icons

Declare the site icon from ONE vector file in three links: `rel="icon" type="image/svg+xml"`, `rel="icon" sizes="any"`, and `rel="apple-touch-icon"`. Without the last, adding to a home screen uses a page screenshot. Verify after build: the icon URL answers 200 with `Content-Type: image/svg+xml`.

## Anti-patterns

- A hero image with no `sizes`.
- `<iframe src="https://www.google.com/maps/...">` on page load.
- An autoplaying video with sound.
- Alt text `image-product`: a product image's `alt` is the product name.

See also: [standards/performance-budgets.md](standards/performance-budgets.md) · [standards/analytics-and-consent.md](standards/analytics-and-consent.md) · [standards/seo-meta-and-social.md](standards/seo-meta-and-social.md)
