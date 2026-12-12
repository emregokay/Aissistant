# App Shell — UI Profile

Consumer-facing shell for {{PROJECT_NAME}}: marketing pages and the logged-in app share
one header/footer chrome. Density is airy (principle 3). Shell components live in
`src/components/layout/`; routing and providers in `src/app/`.

## Navigation pattern decision

| Viewport | Pattern | Rules |
|---|---|---|
| ≥1024px | Topnav: logo left, 4–6 links, auth slot right | >6 top-level items → group into a mega-menu, never a longer row |
| 768–1023px | Topnav, overflow items collapse into a "More" menu | Nav never wraps to two rows |
| <768px, app-like with ≤5 destinations | Fixed bottom tab bar, 56px + safe-area inset | 18px icons + 11px labels; active tab tinted from `--color-primary` |
| <768px, content/marketing site | Hamburger → full-height `Sheet` from the right | 48px tap targets; auth CTA pinned to sheet bottom |

HARD RULE: pick ONE mobile pattern per product — never mix bottom tabs and hamburger.

## Sticky header: hide on scroll down, reveal on up

- Header is `position: fixed`; hide/reveal animates `transform: translateY(-100%)`
  ONLY — never `top`, `height`, or shadow/blur values.
- Ignore scroll deltas <8px. Never hide within the first 120px of the page. Any upward
  scroll ≥8px reveals immediately. Duration `--duration-base` (200ms), `--ease-out`.
- Force-reveal on: keyboard focus entering the header, route change, and while any
  menu panel is open (open menu locks the header visible).

```tsx
// src/components/layout/SiteHeader.tsx
const { hidden } = useScrollHide({ delta: 8, topGuard: 120 }); // from @/lib/hooks
return (
  <header
    data-hidden={hidden || undefined}
    className="fixed inset-x-0 top-0 z-40 bg-[var(--surface-overlay)] transition-transform
               duration-[var(--duration-base)] ease-[var(--ease-out)] data-hidden:-translate-y-full"
  >
```

Variants: a brochure site may compact without hiding; a phone-first site hides past 240 px and returns on any upward scroll, never while a menu is open. Record the choice.

## One navigation model

Desktop nav, mobile menu, footer and any bottom toolbar render ONE data source. In-page anchors come from the same list, and each `id` must match. A link to the page already shown scrolls to the top. The current item carries `aria-current="page"` plus a second non-colour cue. A desktop-only addition once stayed invisible on every phone.

## Bottom action bar

A bottom bar of conversion actions (chat, call, primary CTA) is not a navigation pattern and may sit beside a hamburger. Shown only below the desktop-nav breakpoint; appears after 80 % of a viewport of scroll; hides while the lead form is on screen; `inert` while hidden; solid surface, safe-area padding; the footer reserves its height. Both this bar and a floating contact button yield to the consent banner.

A bar that repeats an action from inside a block (a picker block on a product page) appears once the whole BLOCK has left the top: observe the block, because an observer on the link never fires when the page jumps past it. It steps aside when the MIDDLE of the screen enters the closing band or footer, not at their edge.

## Mega-menu contract

| Concern | Rule |
|---|---|
| Hover intent | Open after 150ms of sustained hover; close after 300ms of the pointer leaving BOTH trigger and panel (grace polygon between them) |
| Keyboard | Trigger is a `<button>`; Enter/Space/↓ opens and focuses the first item; ←/→ move between triggers; Esc closes and returns focus to the trigger |
| Touch | First tap toggles the panel — a mega-menu trigger NEVER navigates on tap; put the section's landing link inside the panel instead |
| Layout | ≤4 columns × 5 items, one optional promo tile; panel animates per the overlay contract in [standards/motion-system.md](standards/motion-system.md) |

HARD RULE: at most one panel open; opening another swaps content without a close/open
re-animation gap.

<!-- IF:auth.enabled -->
## Auth-state header slot

| Session state | Right slot renders |
|---|---|
| Resolving | 32px circle skeleton + 80px `SkLine` |
| Guest | Ghost "Log in" + primary "Get started" — this is the page's single primary CTA ([standards/marketing-and-landing.md](standards/marketing-and-landing.md)) |
| Authenticated | 32px avatar `IconButton` → Radix dropdown: account, settings, theme, sign out |

HARD RULE: the auth slot renders its skeleton until the session query resolves — a
guest→avatar flash violates [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md).

A public site does not ask who an anonymous visitor is. The API sets a readable, non-secret hint cookie beside the HttpOnly pair, and the session call runs only when it is present: without it every page view of every guest cost a 401, a refresh and a second 401, and the console was never clean.
<!-- /IF -->

## Page transition choreography

Route transitions use the View Transitions API with feature-detected fallback; the full
contract (shared elements, SPA `layoutId` fallback) lives in
[standards/routing-and-navigation.md](standards/routing-and-navigation.md). Shell rule:
header, footer, and tab bar sit OUTSIDE the transition scope — only the page region
animates. New route scrolls to top; back/forward restores scroll position.

## Footer standard

- Sitemap: 3–5 columns (Product, Company, Resources, Legal), ≤6 links each; column
  headings are labels, not `h2`-sized type.
- Legal row: copyright with runtime year (`new Date().getFullYear()`), privacy, terms,
  and a "Cookie preferences" link that reopens the consent surface
  ([standards/analytics-and-consent.md](standards/analytics-and-consent.md)).
- Social icons 18px lucide, `aria-label` each. i18n Mode B adds the locale switcher to
  the legal row ([standards/i18n.md](standards/i18n.md)).
- Footer surface: `--surface-2`, top border `--border-w --border-color`.

## Notification and badge integration

- Bell `IconButton` (18px) in the header opens `NotificationCenter`; badge shows the
  unread count, capped at `9+`; zero unread → no badge, never `0`.
- Trigger `aria-label` includes the count: `"Notifications, 3 unread"`. Badge changes
  are announced via the global polite announcer
  ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)).
<!-- IF:modules.realtime -->
- Unread count updates live over the socket ([standards/realtime.md](standards/realtime.md));
  fall back to a 60s poll when the socket is down.
<!-- /IF -->

## Anti-patterns

- Animating `top`, `height`, or `backdrop-filter` for header hide/reveal.
- Mega-menu opening on raw `mouseenter` with 0ms intent delay.
- Mega-menu trigger that navigates on first touch tap.
- Bottom tab bar and hamburger menu shipped together.
- Auth slot rendering guest CTAs before the session query resolves.
- `{open && <Sheet/>}` conditional mounting — kills the exit animation
  ([standards/motion-system.md](standards/motion-system.md)).

See also: [standards/routing-and-navigation.md](standards/routing-and-navigation.md) ·
[standards/motion-system.md](standards/motion-system.md) ·
[standards/responsive-and-mobile.md](standards/responsive-and-mobile.md) ·
[standards/notification-and-feedback.md](standards/notification-and-feedback.md) ·
[standards/marketing-and-landing.md](standards/marketing-and-landing.md) ·
[examples/ui-landing-page.md](examples/ui-landing-page.md)
