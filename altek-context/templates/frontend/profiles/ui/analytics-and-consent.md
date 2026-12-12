# Analytics & Consent

Privacy-first analytics for the `ui` profile: nothing tracks before opt-in, every event is typed, one module owns the vendor SDK. Vendors swap; this contract stays.

## Consent model

| Category | Examples | Loads |
|---|---|---|
| `essential` | session, CSRF, the consent record itself | Always — no banner needed |
| `analytics` | product analytics, page views | Opt-in only |
| `marketing` | ad pixels, remarketing, chat widgets | Opt-in only |

HARD RULE: no non-essential script loads, injects, or fires before explicit opt-in.
`index.html` contains zero vendor tags; the SDK is lazy-imported after consent.
HARD RULE: "Accept all" and "Decline all" are equal weight — same `Button` variant,
same size, side by side. No pre-checked toggles, no cookie wall, no dark patterns.

```ts
// src/lib/analytics/consent.ts
export interface ConsentState {
  version: 1;          // bump → banner re-prompts everyone; decidedAt kept for audit
  analytics: boolean;
  marketing: boolean;
}
export function hasConsent(category: "analytics" | "marketing"): boolean { /* … */ }
```

Stored in localStorage under `consent.v1`; absence shows the banner. Declining a
granted category persists state then reloads — loaded scripts cannot be trusted to unload.

Banner: bottom-anchored, non-modal, never traps focus or blocks content; `role="region"`
+ `aria-label="Cookie consent"`; actions: Accept all · Decline all · Preferences. The
preferences center (catalog `Modal`, one described toggle per category) stays reachable
forever from a footer "Privacy preferences" link.

## Third-party register

A table of every host the page loads from or sends data to, with purpose and consent category. A new third party enters the table in the same change; an unlisted host is not approved. Customer data leaves the browser only to the project's own backend or a listed processor. Audit every endpoint inherited from a bought theme: one newsletter form POSTed e-mails to a template-inherited host, and nobody noticed. The closed set of browser storage keys is a table too, each with a writer and a deleter.

## Consent Mode and the banner

With GTM, GA4 or Google Ads, emit Consent Mode v2 with every signal denied before any tag, then `update` from the stored choice. Load the container after any consent, GA4 only after analytics consent, a Pixel only after marketing consent. One module owns every tracking call. Banner: non-modal, Accept all, Reject all and Customize with the identical filled style on the first layer, every action 44 px tall. Withdrawing takes full effect on the next load and clears stored identifiers.

The banner gives room. Below 1024 px, at height ≤ 512 px and on any touch screen it is a flush bottom sheet of at most 40 % of the screen (`max-h-[40svh]`; text scrolls, actions stay); a floating card only with a mouse at 1024 px and up. While it is open the footer grows by its measured height (`--consent-h`, ResizeObserver) and `scroll-padding-bottom` takes the same value, since scroll padding alone creates no room at the end of a document. An `html` flag hides floating bottom UI until the END of its exit fade. Test: Tab through the footer, no focus under the banner. One banner covered 5 footer controls at every width, took the focus on 5 of 5 stops (WCAG 2.4.11) and held 58.8 % of a 360 × 640 phone.

## Typed event taxonomy

```ts
// src/lib/analytics/track.ts — the ONLY file that touches a vendor SDK
import { hasConsent } from "@/lib/analytics/consent";

export interface EventMap {
  page_viewed: { path: string };
  signup_started: { method: "email" | "oauth" };
  signup_completed: { method: "email" | "oauth" };
  checkout_started: { plan: string; interval: "month" | "year" };
  checkout_completed: { plan: string; value: number; currency: string };
<!-- IF:frontend.lead_capture -->
  lead_submitted: { placement: string; entity?: string };
  contact_clicked: { channel: "phone" | "email" | "chat"; placement: string };
<!-- /IF -->
}
export function track<E extends keyof EventMap>(event: E, payload: EventMap[E]) {
  if (!hasConsent("analytics")) return;   // silent no-op before opt-in
  getVendor()?.capture(event, payload);   // vendor lazy-loaded post-consent
}
```

- HARD RULE: components call `track()` only. Inline vendor calls — `gtag(`,
  `dataLayer.push(`, `posthog.capture(` — outside this module are forbidden.
- Names: `object_verb` past-tense snake_case (`checkout_started`); new event = `EventMap`
  entry first (typos become compile errors); curate to ≤30 — one per user intent.

## Page views on route change

```ts
// src/app/router.tsx — single subscription, fires once per completed navigation
router.subscribe((state) => {
  if (state.navigation.state === "idle") {
    track("page_viewed", { path: state.location.pathname }); // path only
  }
});
```

Query strings are never sent — they can carry tokens or emails; UTM travels separately.

## UTM capture & persistence

- `src/lib/analytics/utm.ts` captures `utm_source|medium|campaign|term|content`
  (+ `ref`) once on first load, then strips them via `history.replaceState`.
- First-touch → localStorage (`utm.first`, 30-day expiry); last-touch → sessionStorage.
- Attach to `signup_completed` / `checkout_completed` only; never auto-fill into form fields.
<!-- IF:frontend.lead_capture -->
  `lead_submitted` and `contact_clicked` carry UTM too.
<!-- /IF -->

## GDPR / KVKK

- IP anonymization on at the vendor; prefer EU data residency or a first-party proxy.
- HARD RULE: `navigator.globalPrivacyControl` or `doNotTrack === "1"` is treated as
  declined-all for non-essential categories; the banner may still offer opt-in.
- No PII in payloads (email, name, IP, free-text input). Identity = opaque backend id,
  joined only after auth. State retention (default 14 months) on the privacy page.

## Sentry vs analytics separation

- Sentry ([standards/errors-and-monitoring.md](standards/errors-and-monitoring.md))
  may run pre-consent as legitimate interest ONLY with `sendDefaultPii: false` + IP
  scrubbing — record the legal sign-off for {{PROJECT_NAME}}.
- HARD RULE: product events never go to Sentry; errors never to the analytics vendor;
  the modules never import each other. Failures stay silent — try/catch, no toast, no Sentry noise.

## Anti-patterns

- A vendor `<script>` tag in `index.html`.
- `gtag(` / `dataLayer.push(` / `posthog.capture(` inside a component.
- Primary "Accept" with "Decline" buried behind a link; pre-checked toggles; cookie walls.
- Firing events before the stored consent state hydrates; untyped
  `track(name: string, payload: any)` escape hatch.

See also: [standards/conversion-and-onboarding.md](standards/conversion-and-onboarding.md) ·
[standards/errors-and-monitoring.md](standards/errors-and-monitoring.md) · [standards/routing-and-navigation.md](standards/routing-and-navigation.md) ·
[standards/seo-meta-and-social.md](standards/seo-meta-and-social.md)
