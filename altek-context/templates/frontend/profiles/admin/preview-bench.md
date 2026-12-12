# Preview bench — looking at screens that live behind a login

`preview.html` · source `src/dev/`. Development only; `vite.config.ts` keeps it out of the
production bundle.

## Why it exists

This product's screens sit behind a session. "How does this screen look" is answered
neither by a unit test (jsdom paints no pixels) nor by reading a class list (nobody knows
from Tailwind classes what folds under a phone's viewport).

HARD RULE: "tests passed" is not visual proof. A new or changed admin screen is looked at
in the bench at the three widths, in both themes, before the PR.

## Running it

```bash
npx vite --port <PORT> --strictPort
open "http://localhost:<PORT>/preview.html?w=1440&theme=dark#<screen-key>"
```

The URL carries the bench state — `?w=<1440|1024|375>&theme=<light|dark>#<screen-key>` —
so a view is shareable as a link and the Back button works. The theme override lives at the
top of `src/dev/preview.tsx` (not inline in the HTML: a Content Security Policy refuses
inline scripts); the base theme comes from the same `theme-init` file the app uses.

## The screen renders in an `iframe`

The width switch is honest only this way: a screen inside a 375 px `div` never triggers
`sm:`/`md:` breakpoints, because those read the VIEWPORT, not the container. Inside the
frame the viewport really is 375 px. The same document plays two roles: without `?frame=1`
it is the bench (picker + width + theme); with it, it is the screen itself.

`transform: scale()` is NOT used — it would show a 44 px touch target as 30 px and make
"is the target big enough" unmeasurable.

## The mock server — `src/dev/preview-server.ts`

Replaces `window.fetch` and answers by path (query string ignored; the cursor is the one
exception). Writing into the query cache is not enough: `queryOptions` brings its own
`queryFn`, and list keys carry the filter object.

- HARD RULE: an unknown endpoint answers `501` with a `problem+json` body — never an empty
  list. An empty list is a plausible lie for list routes and a fabricated body for every
  other route; it hides the missing fixture AND crashes screens that expected a shape. With
  501 the screen draws its own error state (which also needs looking at) and names the
  missing endpoint on screen.
- Fixtures live in `src/dev/preview-data.ts` (+ one file per large area); a paginated
  fixture is `{ rows, pagination }`, a cursor fixture `{ rows, cursor }`; `ROUTES` picks the
  LONGEST matching prefix.
- HARD RULE: no real names, addresses or identifiers in fixtures — the file is in the repo
  and travels in screenshots. Times are written relative to NOW (`hoursAgo(3)`): a fixed
  date ages at every opening and a running job shows "3898 min".
- A fixture ages with the contract: when an endpoint changes, its fixture changes in the
  same task — a stale fixture is the first thing the bench reveals.
- The realtime channel is replaced by a silent stub that reports "connected" and emits
  nothing — a real stream would answer 401 without a session and the reconnect loop would
  blank the page.

## Registering a screen

`src/dev/preview-screens.tsx` → `SCREENS`: key, label, element, and `path: { pattern, entry }`
for editors that read their id from the route (`entry` may carry a query string). Screens
that belong to a section shell are registered WITH the shell — "does the visual language
match" is only visible next to sibling tabs. The bench session carries every permission and
module flag; gates are not what is measured here.

## Roles, refusals and held reads

- `?role=<preset>` narrows the bench session, so "the lowest role that can reach it" is a link: the default session holds every permission and never exercises a gate.
- `?hold=loading|slow` and `?write=<kind>` drive [development/state-scan.md](development/state-scan.md). States the URL cannot carry are seeded `element`s or router state. Error screens are registered overrides returning the real error envelope.
- Offline: override `navigator.onLine`, dispatch `offline`, make the fake server unreachable.
- Fixtures are built from the same typed factories as the unit tests, each route typed from the generated paths; they carry locale-hostile data. An area whose writes change what it reads brings a fake engine with the BACKEND's rules.
- A build assertion fails the production build if anything under the bench folder reaches a chunk. The bench exposes `keys` and `heldReads()` to the scan.
- Register admin screens inside their section shell, and apply the same bottom reserve as the shell.
- After a kit upgrade delete the bundler's prebundle cache before judging a screen.

## Production mode under the real CSP

The bench is not in the production bundle, but screens behind a login can only be measured
against the shipped policy by building the bench with the production config:

```bash
npx vite build --config vite.preview.config.ts     # → dist-preview/ (gitignored, never deployed)
node scripts/csp-check.mjs                          # serves it under the policy, opens every screen, counts violations
```

Screens open DIRECTLY via `?frame=1#<key>`: the bench's outer frame puts its own page in an
`iframe`, which `frame-ancestors 'none'` rightly refuses.

## Anti-patterns

- A width switch implemented with a container `div` or `transform: scale()`.
- A mock that answers `{ rows: [] }` for unknown routes.
- Real customer data in fixtures; fixtures with absolute dates.
- Shipping a screen nobody looked at in the bench at 375 px.
- Inline scripts in `preview.html` (the CSP blocks them in the production-mode check).

See also: [development/sample-data-mode.md](development/sample-data-mode.md) ·
[development/dev-workflow.md](development/dev-workflow.md) ·
[standards/responsive-and-mobile.md](standards/responsive-and-mobile.md) ·
[standards/auth-and-security.md](standards/auth-and-security.md) ·
[standards/empty-states.md](standards/empty-states.md)
