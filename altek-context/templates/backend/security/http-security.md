# HTTP security

Transport-level hardening: helmet, credentialed CORS, request limits, mass-assignment defense,
stored-content and export encoding, SSRF guards, response hygiene, dependency scanning.
<!-- IF:auth.enabled -->
Auth transport lives in [security/auth.md](security/auth.md).
<!-- /IF -->
<!-- IF:auth.transport in (cookie, dual) -->
CSRF lives in [security/csrf.md](security/csrf.md).
<!-- /IF -->
This file covers the rest of the wire.

## Helmet

Registered FIRST on the Fastify instance (order in [backend/middlewares.md](backend/middlewares.md)).
Helmet v8 defaults are right for an API except where annotated:

| Header / module | Setting | Why |
|---|---|---|
| `contentSecurityPolicy` | API mounts: `default-src 'none'; frame-ancestors 'none'` | The API serves JSON — no scripts, no frames. Minimal beats the browser-page default. |
| — `/docs` mount only | `default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:` | Swagger UI needs self-hosted assets + inline styles. Scoped to the docs router, never global. |
| `crossOriginResourcePolicy` | `same-site` | v8 default `same-origin` blocks the SPA on a sibling subdomain from embedding API-served files. |
| `strictTransportSecurity` | prod only: `maxAge: 31536000, includeSubDomains: true, preload: false` | Never send HSTS over plain HTTP in dev. `preload: true` only as a deliberate, documented decision — the preload list is near-irreversible and binds every subdomain to HTTPS forever. |
| `xFrameOptions` | `deny` | v8 default is `SAMEORIGIN`; an API response is never legitimately framed. |
| `xContentTypeOptions` | v8 default (`nosniff`) | Keep. |
| `referrerPolicy` | v8 default (`no-referrer`) | Keep. |
| `X-Powered-By` | removed | Fastify sends none. |

```ts
await app.register(helmet, {
  contentSecurityPolicy: { directives: { defaultSrc: ["'none'"], frameAncestors: ["'none'"] } },
  crossOriginResourcePolicy: { policy: "same-site" },
  strictTransportSecurity: env.NODE_ENV === "production"
    ? { maxAge: 31_536_000, includeSubDomains: true }
    : false,
  xFrameOptions: { action: "deny" },
});
```

## CORS — credentialed

Cookie auth requires `credentials: true`, and that changes the rules:

HARD RULE: with `credentials: true` the `origin` option is an exact-string allowlist
read from env — never `*`, never a permissive regex, never blind reflection of the
request `Origin` header.

| Option | Value | Notes |
|---|---|---|
| `origin` | exact match against `CORS_ORIGINS` (comma-separated env) | Unlisted origin → CORS headers omitted (browser blocks); the request itself is NOT rejected — CORS is not auth. |
<!-- IF:auth.enabled -->
| `credentials` | `true` | Required for the cookie transport of [security/auth.md](security/auth.md). |
<!-- /IF -->
| `allowedHeaders` | `Content-Type, Authorization, X-CSRF-Token, X-App-Platform, X-Request-Id, Idempotency-Key` + the conditional rows below | Every custom header a browser client sends MUST be listed or preflight fails. A header added to a client contract is added here in the same change. |
<!-- IF:i18n.multi -->
| ↳ `allowedHeaders` + | `X-Locale` | locale negotiation — [standards/i18n-api.md](standards/i18n-api.md) |
<!-- /IF -->
<!-- IF:auth.enabled -->
| ↳ `allowedHeaders` + | `X-App-Version, X-Device-Id, X-Client-Timezone` | client signal — [security/session-and-device-tracking.md](security/session-and-device-tracking.md) |
<!-- /IF -->
<!-- IF:auth.admin_surface -->
| ↳ `allowedHeaders` + (admin surface) | `x-reauth-token` | step-up — [security/audit-and-reauth.md](security/audit-and-reauth.md) |
<!-- /IF -->
| `exposedHeaders` | `X-Request-Id, Idempotency-Replayed, Retry-After, RateLimit-Limit, RateLimit-Remaining, RateLimit-Reset` | Response headers the SPA reads. `X-Request-Id` is the only correlation id ([standards/error-handling.md](standards/error-handling.md)). |
| `maxAge` | `86400` | Preflight cache; Chromium caps at 7200s — harmless. |

- A same-origin deployment (SPA behind the API's reverse proxy) never preflights, so a missing header shows up only when an origin changes, as a browser network/CORS error.
- Test: from an allowed origin, a preflight for each listed header returns that header in `Access-Control-Allow-Headers`, and a cross-origin response exposes `X-Request-Id` via `Access-Control-Expose-Headers`.

Per-surface config — public and admin surfaces have separate allowlists:

| Surface | Env allowlist | Typical value |
|---|---|---|
| `{{API_BASE}}{{API_VERSION_PREFIX}}` (public) | `CORS_ORIGINS` | app + marketing origins |
| `{{API_BASE}}{{ADMIN_PREFIX}}` (admin) | `CORS_ADMIN_ORIGINS` | the single admin-panel origin |

## Request limits

| Surface | Default | Where set |
|---|---|---|
| JSON body | `1mb` | `new FastifyAdapter({ bodyLimit: 1_048_576 })` |
| urlencoded body | not registered | JSON only |
| Per-route override | see table below | the route's own `bodyLimit`, applied before `@Validated` |
| URL + query string | 2048 chars (reverse proxy) · Node `maxHeaderSize` 16kb | reject with 414 at the edge |
| Path/param length | `.max()` on every string in `#core/validation/rules` (`zIdParams`, `zSlugParam`) | Zod, never unbounded |
<!-- IF:modules.uploads -->
| Multipart | file-count + per-file + total caps | normative home: [infrastructure/file-storage.md](infrastructure/file-storage.md) |
<!-- /IF -->

Per-route body overrides (each row needs a one-line justification on the controller):

| Route class | Limit |
|---|---|
| Bulk import / admin batch | `10mb` |
<!-- IF:integrations.webhooks_inbound -->
| Inbound webhook (raw body for signature) | `1mb` — see [integrations/webhooks-inbound.md](integrations/webhooks-inbound.md) |
<!-- /IF -->
| Rich-text content create | `2mb` |

## Mass assignment

Two layers, both mandatory:

1. Schema layer — bodies are `z.strictObject()`: unknown keys are rejected with 422
   before any handler runs (normative home: [standards/validation.md](standards/validation.md)).
2. Persistence layer:

HARD RULE: never spread a request body (or `input.body`) into an ORM
create/update — `data: { ...input }` is a greppable violation. Repositories receive an
explicit field-by-field pick so a schema change can never silently widen a write.

```ts
// FORBIDDEN                                   // CORRECT
db.user.update({ where, data: { ...input } }); db.user.update({ where, data: { displayName: input.displayName, bio: input.bio } });
```

## Stored content and exports

Validation decides shape; this table decides what a stored value may later DO in a browser, a spreadsheet or a mail client.

| Input / output | Treatment |
|---|---|
| Rich text (HTML-capable fields: page bodies, bios, descriptions) | allow-list sanitiser on WRITE (`#core/security/sanitize-rich-text`): listed tags and attributes only, no `<script>`, no `on*` handlers, URL schemes `http:`, `https:`, `mailto:` and relative only; the sanitised value is what is stored |
| CSV / spreadsheet export | every cell through `csvCell` (`#core/security/csv-cell`): quote it, double inner quotes, and prefix a STRING cell starting with `=`, `+`, `-`, `@`, tab or CR with `'`; numbers are emitted as numbers, never prefixed |
<!-- IF:modules.uploads -->
| SVG upload | outside the upload allowlist by default; admitting it — [infrastructure/file-storage.md](infrastructure/file-storage.md) |
<!-- /IF -->
<!-- IF:modules.email -->
| Email HTML | every interpolated value escaped — [infrastructure/email.md](infrastructure/email.md) |
<!-- /IF -->

HARD RULE: exports are built only through `csvCell` (or the spreadsheet writer's typed-cell
API); `.join(",")` over raw values is a greppable defect.

## SSRF — outbound fetch of user-supplied URLs

HARD RULE: any URL that originates from user input (webhook targets, avatar-by-URL,
link previews) is fetched ONLY through `safeFetch` from `#core/http/safe-fetch` —
never raw `fetch`/`axios`.

`safeFetch` contract:

- `https:` only; hostname must match the `OUTBOUND_FETCH_ALLOWLIST` env allowlist when one is configured for the feature.
- Resolve DNS first, reject private/reserved ranges: `127.0.0.0/8`, `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, `169.254.0.0/16`, `0.0.0.0/8`, `::1`, `fc00::/7`, `fe80::/10`.
- Resolve-then-pin: connect to the ALREADY-RESOLVED IP (custom `lookup`), so a DNS-rebinding flip between check and connect cannot redirect the request.
- Redirects: max 3, each hop re-validated through the same checks.
- Caps: `timeoutMs: 10_000`, `maxBytes: 5_000_000` — abort past either.

## Response hygiene — 404 vs 403

Uniform existence-hiding policy, applied via `Errors.notFound(entity)`:

| Situation | Respond |
|---|---|
| Resource exists but caller may not read it (other tenant/owner, unpublished) | `404 NOT_FOUND` — indistinguishable from truly absent |
| Soft-deleted resource | `404 NOT_FOUND` |
<!-- IF:auth.rbac -->
| Caller lacks a permission on a surface they legitimately see (admin RBAC gate) | `403` per [security/rbac.md](security/rbac.md) |
<!-- /IF -->

HARD RULE: object-level access denial on public resources returns 404, never 403 —
a 403 confirms existence.

## Dependency scanning

| Gate | Tool | Policy |
|---|---|---|
| CI blocking | `npm audit --omit=dev --audit-level=high` | high/critical fails the build |
| CI advisory | `osv-scanner` | full-tree report, non-blocking triage |
| Continuous | Renovate | weekly grouped PRs; security patches immediate |

Pipeline wiring: [operations/ci-cd.md](operations/ci-cd.md).

## Anti-patterns

- `origin: "*"` (or origin reflection) together with `credentials: true`.
- `@fastify/helmet` with `contentSecurityPolicy: false` for the whole API: relax it for the one path that needs it.
- `data: { ...body }` / `data: { ...input }` in any repository.
- Raw `fetch(userUrl)` anywhere outside `#core/http/safe-fetch`.
- HSTS emitted in dev, or `preload: true` without a recorded decision.
- 403 on a not-owned public resource (existence leak).
- Sanitising rich text on READ only — search index, email and export consumers get the raw value.
- A CSV export assembled by string concatenation or `.join(",")`.

See also: [security/rate-limit.md](security/rate-limit.md),
<!-- IF:auth.transport in (cookie, dual) -->
[security/csrf.md](security/csrf.md),
<!-- /IF -->
<!-- IF:auth.enabled -->
[security/auth.md](security/auth.md),
<!-- /IF -->
<!-- IF:auth.rbac -->
[security/rbac.md](security/rbac.md),
<!-- /IF -->
[standards/validation.md](standards/validation.md),
<!-- IF:modules.uploads -->
[infrastructure/file-storage.md](infrastructure/file-storage.md),
<!-- /IF -->
[operations/ci-cd.md](operations/ci-cd.md).
