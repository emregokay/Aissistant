# Errors and monitoring

Two halves: **boundaries** (what the user sees) and **Sentry** (what the team sees).

## Error boundary hierarchy

| Level | Component | Catches | Fallback UI | Retry affordance |
|---|---|---|---|---|
| Root | `RootErrorBoundary` in `src/app/providers.tsx` | Anything uncaught below (last resort) | Full-page fallback: logo, "Something went wrong", support hint | "Reload" → `location.reload()` |
| Route | `errorElement` placement per [standards/routing-and-navigation.md](standards/routing-and-navigation.md) §Route tree (pathless child inside the shell) | Loader/render errors of one route | `PageShell` + `EmptyState variant="error-loading"` | "Try again" → reset boundary + `queryClient.invalidateQueries` for the route's keys |
| Widget | `AsyncBoundary` around each independent section/widget | Render + query errors of that section only | Dense `error-loading` card inside the section frame | "Retry" → refetch only that section's query |

HARD RULE: a route or widget error never blanks the app shell — navigation, sidebar,
and sibling widgets stay interactive. Only the failed surface shows its fallback.

Boundaries do NOT catch event-handler/async-callback errors — mutation failures go
through `onError` → rollback + toast ([standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md)).

## `throwOnError` for critical queries

**Critical** = the surface is meaningless without the data (detail record, dashboard
core set). Critical queries throw to the nearest boundary:

```tsx
// features/{{DOMAIN_A}}/queries.ts
export const {{RESOURCE}}DetailQuery = (id: string) =>
  queryOptions({
    queryKey: ["{{DOMAIN_A}}", "detail", id],
    queryFn: () => api.{{DOMAIN_A}}.get(id),
    throwOnError: true, // route boundary renders error-loading; page never half-renders
  });
```

Widget-level queries keep the default `throwOnError: false` and render
`EmptyState variant="error-loading"` from their own `isError` inside `AsyncBoundary`.

## ApiError code → user message (single module)

One map module; components never string-match `error.message`. Precedence: a detail-aware renderer, then the server's own sentence when the server wrote one for the reader, then the code dictionary, then generic. 172 of 180 backend call sites wrote a reader sentence, and a dictionary-first client hid it behind "Request invalid". Prefer a backend flag marking reader-facing messages over a client list of generic ones. Each dictionary sentence stands alone, since production strips `details`.

```ts
// src/lib/api/error-messages.ts — the ONLY code→copy map
import { ApiError } from "@/lib/api/client";

type BackendErrorCode = // the backend's ErrorCode union: base codes + semantic catalog
  "VALIDATION_ERROR" | "NOT_FOUND" | "STALE_VERSION" | "RATE_LIMITED" /* | … */;
export type ApiErrorCode = BackendErrorCode | "network_error" | "timeout";

const MESSAGES: Record<ApiErrorCode, string> = { // a missing sentence is a compile error
  VALIDATION_ERROR: "Some fields need attention.",
  NOT_FOUND: "This record no longer exists.",
  STALE_VERSION: "Someone changed this record. Refresh and try again.",
  RATE_LIMITED: "Too many requests. Wait a moment, then retry.",
  network_error: "No connection. Check your network, then retry.",
  timeout: "The server took too long to answer. Try again.",
};

const isMapped = (code: string): code is ApiErrorCode => Object.hasOwn(MESSAGES, code);

export function userMessage(error: unknown): string {
  if (error instanceof ApiError && isMapped(error.code)) return MESSAGES[error.code];
  return "Something went wrong. Please try again.";
}
```

HARD RULE: map keys are spelled exactly as the backend emits them; an unmapped code
silently shows the generic copy and every `error.code === …` branch never fires.

- `src/lib/api/error-messages.test.ts` holds the backend's code list (`BACKEND_CODES`,
  refreshed together with the API types —
  [standards/types-dtos-and-codegen.md](standards/types-dtos-and-codegen.md)) and asserts
  each code has its own sentence; the union cannot catch a code it has never heard of.
- Every sentence makes sense without `details`; the backend strips `details` in
  production except documented opt-ins.

<!-- IF:i18n.multi -->
In Mode B the map returns i18n keys resolved per locale — see [standards/i18n.md](standards/i18n.md).
<!-- /IF -->

### Support code: unexpected errors only

A 5xx or unexpected-error fallback shows `ApiError.requestId`
([standards/api-client.md](standards/api-client.md) §Error normalization) as copyable mono
text. An expected 4xx never does: a 409 with a support code reads as an incident to report,
when the person can fix it themselves.

## Toast vs boundary vs inline — decision table

| Error class | Surface | Why |
|---|---|---|
| Render crash | Boundary (nearest level) | Component tree is broken; only a fallback can render |
| Critical query failure | Route boundary → `error-loading` | Page has nothing honest to show |
| Widget query failure | Widget `AsyncBoundary` → dense `error-loading` | Contain the blast radius; rest of page lives |
| Mutation failure | Toast + optimistic rollback | Surface already closed (close-then-sync); user must be told |
| Field validation (422) | Inline field error via `setError` — never a toast | Fix happens at the field |
| 401 / 403 / 5xx globals | See channel routing in [standards/notification-and-feedback.md](standards/notification-and-feedback.md) | One normative routing table |

## Offline detection

- `useOnlineStatus()` hook in `src/lib/hooks/` (wraps `navigator.onLine` + events).
  App shell renders a persistent offline **banner** — not a toast (state, not event).
- Retry queue: TanStack Query's default `networkMode: "online"` pauses mutations
  offline and resumes on reconnect. Do not build a custom queue; do surface paused
  state on the triggering button (`isPaused` → "Waiting for connection…").

## Deploys and version skew

A tab opened before a deploy asks for hashed chunks the new build no longer serves.

- On `vite:preloadError` (listener in `src/main.tsx`; `preventDefault()` when it reloads),
  or when a chunk-load error reaches a boundary (`Failed to fetch dynamically imported
  module`, Firefox's `error loading dynamically imported module`, Safari's `Importing a
  module script failed`), reload the page ONCE. A `sessionStorage` timestamp makes a
  second failure within 30 s show the error page instead, so an outage never loops. If
  storage is unavailable, show the error.
- The deploy keeps the previous build's hashed assets for at least 7 days.
<!-- IF:frontend.rendering=next -->
- Next: set `deploymentId` in `next.config.ts`, so a client navigation that reaches a
  newer server reloads the whole page; the chunk-error match adds `ChunkLoadError` and
  `Failed to load chunk`. Try again in `error.tsx` calls `retry()` (Next 16.3,
  unverified), which refetches the segment, never `reset()`, which re-renders the same
  failed payload.
<!-- /IF -->

## Sentry contract

Init once in `src/lib/monitoring.ts`, imported first in `src/app/` entry.

```ts
Sentry.init({
  dsn: import.meta.env.VITE_SENTRY_DSN,
  release: import.meta.env.VITE_APP_VERSION,   // git SHA or semver, injected in CI
  environment: import.meta.env.MODE,
  tracesSampleRate: 0.1,
  beforeSend: (event) => scrubPii(event),       // strip emails, tokens, cookies, form values
});
```

- **Release + source maps:** CI uploads source maps (`sentry-cli sourcemaps upload`)
  tagged with the same `release`; Vite builds with `sourcemap: "hidden"` — maps go to
  Sentry, never to the CDN.
- **PII scrub:** `beforeSend` removes emails, auth headers, cookies, and request
  bodies. Breadcrumbs never record input values.
- **User context:** after auth resolves, `Sentry.setUser({ id })` — id only, never
  email or name. `Sentry.setUser(null)` on logout.
- **Boundary reporting:** every boundary fallback calls `Sentry.captureException` with
  a `boundary: root|route|widget` tag, except an expected 4xx `ApiError` (product
  behavior, not an incident); 5xx, network-contract mismatches (`http_<status>`) and
  render crashes are reported.

### Grouping and alerting

Throw `Error` subclasses (`ApiError`), never strings — string throws destroy stacks.
Keep messages stable: no interpolated ids in `error.message` (put them in `extra`);
fingerprint API errors by `code + endpoint`. `ignoreErrors`: browser noise
(`ResizeObserver loop`, extensions), canceled requests, offline network errors.

Alert on: first-seen error in a new release · error-rate spike vs 7-day baseline ·
any root-boundary render (target: zero) · auth refresh-failure spike. Never alert on
individual 4xx or single occurrences of known-grouped issues.

## Anti-patterns

- One giant root boundary as the only boundary (whole app blanks for one widget).
- `error.message` shown raw to users; `alert(err)`.
- Catching errors and rendering `null` — silent failure violates Honest UI.
- `console.error` as the only reporting path in production.
- `Record<string, string>` as the code map; a support code under a 4xx message.
- A chunk-error `location.reload()` without the 30 s guard — an outage becomes a reload loop.

See also: [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) ·
[standards/notification-and-feedback.md](standards/notification-and-feedback.md) ·
[standards/empty-states.md](standards/empty-states.md) · [standards/api-client.md](standards/api-client.md) ·
[standards/routing-and-navigation.md](standards/routing-and-navigation.md)
