# CSRF Protection

> Template note (delete on generation): generate this doc only when auth cookies exist (`{{AUTH_TRANSPORT}}` = `cookie` or `dual`).

Bearer-only APIs need none of this.

CSRF is a cookie problem: browsers attach auth cookies to cross-site requests
automatically; Bearer clients are structurally immune. Model: **signed double-submit
cookie** (OWASP) with SameSite and fetch-metadata as defense in depth.

## Why signed, not naive

Naive double-submit (random cookie must equal header) is insufficient per OWASP: an
attacker who can set cookies for the registrable domain (subdomain takeover, MITM on an
http subdomain) plants a matching cookie/header pair. Binding the token to the session via
a server-side secret (`CSRF_SECRET`, `#config/env`) defeats planted pairs — the attacker cannot forge the HMAC.

## Token format

```ts
// #core/security/csrf-token
import { createHmac, randomBytes, timingSafeEqual } from "node:crypto";
import { env } from "#config/env.js";

export function issueCsrfToken(sessionId: string): string {
  const random = randomBytes(16).toString("base64url");
  const mac = createHmac("sha256", env.CSRF_SECRET ?? "")
    .update(`${sessionId}!${random}`).digest("base64url");
  return `${mac}.${random}`;                      // hmac.random
}

export function verifyCsrfToken(token: string, sessionId: string): boolean {
  const [mac, random] = token.split(".");
  if (!mac || !random) return false;
  const expected = createHmac("sha256", env.CSRF_SECRET ?? "")
    .update(`${sessionId}!${random}`).digest();
  const given = Buffer.from(mac, "base64url");
  return given.length === expected.length && timingSafeEqual(given, expected);
}
```

- `sessionId` = the current session's `jti`, minted into the access JWT as `sid` — the token
  dies with the session.
- Delivery: JS-readable `csrf` cookie (attributes in [security/auth.md](security/auth.md)) + `csrfToken` in
  the login/refresh body. The client echoes it in the `x-csrf-token` header on every write.
- **Rotation on login** and on every refresh rotation — a new session id invalidates the old binding.

## Enforcement predicate

HARD RULE: enforce CSRF exactly when — write method AND auth cookie present AND no
Bearer header. Nothing else, ever:

```ts
const WRITE = new Set(["POST", "PUT", "PATCH", "DELETE"]);
const enforce = WRITE.has(request.method)
  && hasAuthCookie(request)                        // access OR refresh cookie present
  && !request.headers.authorization?.startsWith("Bearer ");
```

Everything else passes untouched — all GETs, anonymous requests, every Bearer request;
mobile never sees CSRF. Kill switch `AUTH_COOKIE_ENABLED=0` removes auth cookies entirely, so the predicate is never true.

## Cookies that carry no session

The HMAC binding needs the `sid` of a VERIFIED access token. An enforced write whose access
cookie is absent (only the path-scoped refresh cookie arrived) or fails `jwt.verify` (expired,
malformed, bad signature) borrows no live session. After the fetch-metadata and Origin checks
it passes WITHOUT the token compare. The `AuthGuard` then answers 401 `TOKEN_MISSING` /
`TOKEN_EXPIRED` / `TOKEN_INVALID` ([security/auth.md](security/auth.md)), or a `@Public()` route
continues anonymous. Rejecting such a write here would answer 403 to every cookie-mode refresh
after expiry (the browser drops the access cookie at `maxAge`, which is why the client
refreshes). It would also turn an expired session into a 403 that the client never refreshes on.

HARD RULE: on a non-exempt path, an access cookie that verifies but carries no `sid` → 403
`CSRF_TOKEN_INVALID`, never a pass. Only "no access cookie" and "verify throws" skip the compare.

Check order in `CsrfGuard`: predicate → `Sec-Fetch-Site` → `Origin` → exact-path exemption
or no verifiable access cookie → signed token. An exemption skips ONLY the token compare; fetch
metadata and Origin still run on exempt paths.

## Defense in depth

| Layer | Rule |
|---|---|
| `SameSite=Lax` | baseline — blocks cookies on cross-site POSTs in modern browsers |
| Fetch metadata | `Sec-Fetch-Site: cross-site` on an enforced request → 403, regardless of token |
| Origin check | `Origin` present and not in the CORS allowlist → 403 |
| Signed token | header vs cookie, HMAC-bound to session, timing-safe compare |

Absence of `Sec-Fetch-Site`/`Origin` alone never rejects (older clients) — the signed
token remains the required factor.

## Failure contract

403 `Errors.forbidden("CSRF_TOKEN_INVALID")` — never 401 (401 triggers client
refresh/logout loops). Log with request context; never log token contents.

## Exemptions

| Route class | Why |
|---|---|
| `POST {{API_BASE}}{{API_VERSION_PREFIX}}/auth/login` | uses no existing session; a live access cookie whose `csrf` cookie is gone (cleared or evicted separately) must not block sign-in; the response issues a fresh token |
| `POST {{API_BASE}}{{API_VERSION_PREFIX}}/auth/refresh` | the refresh cookie IS the credential; rate-limited; the response issues a fresh token |
<!-- IF:integrations.webhooks_inbound -->
| Signature-verified inbound webhooks | authenticated by their own HMAC; no cookies — [integrations/webhooks-inbound.md](integrations/webhooks-inbound.md) |
<!-- /IF -->
| Health/readiness endpoints | unauthenticated GETs |
| Bearer-authenticated requests | already excluded by the predicate — never add route exemptions for mobile |

Exempt via the guard's explicit exact-path list, never broad path regexes.

## CORS coupling

Credentialed CORS must list the header — `allowedHeaders: [..., "x-csrf-token"]` with
`credentials: true` — or preflights fail in ways that look like random CSRF 403s.

## Test matrix

The matrix runs as integration tests through the real guard chain
([development/testing.md](development/testing.md)):

| Request | Expected |
|---|---|
| Cookie auth + valid `x-csrf-token` | 2xx |
| Cookie auth, missing or invalid token | 403 `CSRF_TOKEN_INVALID` |
| Cookie auth + a valid token minted for another session | 403 `CSRF_TOKEN_INVALID` |
| Live access cookie that verifies but has no `sid`, valid-looking token | 403 `CSRF_TOKEN_INVALID` |
| Cookie auth + valid token, `Sec-Fetch-Site: cross-site` | 403 |
| Refresh cookie only (access cookie expired), `POST /auth/refresh`, no `x-csrf-token` | 2xx |
| Live access cookie, no `csrf` cookie, `POST /auth/login` | 2xx |
| Live access cookie, `POST /auth/login`, `Sec-Fetch-Site: cross-site` | 403 |
| Expired access cookie, `AuthGuard` write route, no token | 401 `TOKEN_EXPIRED` |
| Bearer auth, no token | 2xx |
| GET with cookie auth, no token | 2xx |

## Rules

- HARD RULE: never compare tokens with `===` — `timingSafeEqual` only.
- HARD RULE: never enforce CSRF on Bearer requests.
- Never mint token randomness with `Math.random()` — `randomBytes` only.
- Never exempt routes by path regex.

Full implementation: [examples/core-modules/README.md](examples/core-modules/README.md).

See also: [security/auth.md](security/auth.md), [security/http-security.md](security/http-security.md),
[backend/middlewares.md](backend/middlewares.md), [standards/error-handling.md](standards/error-handling.md).
