# Rate limiting

Tiered model: a small set of named limiters, each with its own key strategy, Redis prefix,
and env-tunable ceiling.

HARD RULE: no rate-limit number appears in a controller — every ceiling comes from
`#config/env` (the only `process.env` reader).

This project today: `RateLimitGuard` (first in the chain, before auth) runs three budgets,
all keyed on the client address with a fixed 60 s window in Redis: `base` (every `/api/v1`
route without its own budget, `RATE_LIMIT_GLOBAL_MAX`), `auth` (refresh, `RATE_LIMIT_AUTH_MAX`)
and `login` (`RATE_LIMIT_LOGIN_MAX`, 429 `LOGIN_RATE_LIMITED`, a successful sign-in gives its
hit back). Probes are exempt; Redis down → pass and `RATE_LIMIT_BACKEND_UNAVAILABLE`. The other
tiers and the authenticated per-user stage are not built.

## Tier model

| Limiter | Typical limit | Window | Key | Applied where |
|---------|---------------|--------|-----|---------------|
| `@RateLimit("base")` | anon ~300/min, auth ~800/min | 60 s | `auth:{sub}` if valid JWT, else `ip:{ip}` | The default budget of `RateLimitGuard` (the `@RateLimit("base")` slot of the canonical chain); admin routes, `/docs`, and `/health` exempt |
| `@RateLimit("public")` | anon ~300/min, auth ~800/min | 60 s | same key as base | Route-level tier for public read surfaces that need their own counter (prefix `rl:public`) |
| `@RateLimit("auth")` | ~800/min | 60 s | IP | Soft auth endpoints: register, refresh, verify-email, 2FA enroll |
| `@RateLimit("admin")` | ~1200/min | 60 s | `admin:{userId}` or `admin:{ip}` | Class-level on every admin controller; optionally skipped in dev (`RATE_LIMIT_ADMIN_SKIP_DEV`) |
| `@RateLimit("login")` | ~20/min | 60 s | `login:ip:{ip}`, `skipSuccessfulRequests: true` | Login, 2FA verify — credential-stuffing protection; pair with account lockout (see `security/account-flows.md`) |
| `@RateLimit("write")` | ~60/min | 60 s | `write:user:{id}` else `write:ip:{ip}` | Public POST/PUT/PATCH/DELETE surfaces (comments, feedback) |
| `@RateLimit("slowEndpoint")` | anon ~60/min, auth ~120/min | 60 s | same key as public | Most expensive queries (search, heavy detail) — applied IN ADDITION to the global limiter |
| `@RateLimit("dangerous", opts)` | factory; e.g. 5/hour | configurable | `{scope}:user:{id}` or `{scope}:ip:{ip}` | Per-route: password reset (`scope: "password-reset"`), exports, broadcasts, restarts, uploads |

## Config-driven limits

All ceilings live in `.env` with defaults in the env schema:

```env
RATE_LIMIT_GLOBAL_MAX=300
RATE_LIMIT_AUTH_MAX=800
RATE_LIMIT_ADMIN_MAX=1200
RATE_LIMIT_ADMIN_SKIP_DEV=1
RATE_LIMIT_LOGIN_MAX=20
RATE_LIMIT_WRITE_MAX=60
RATE_LIMIT_PASSWORD_RESET_MAX=5
RATE_LIMIT_SLOW_ANON_MAX=60
RATE_LIMIT_SLOW_AUTH_MAX=120
RATE_LIMIT_UPLOAD_MAX=20
RATE_LIMIT_DOCS_MAX=30
```

Rate-limit values are `.env`-only (never runtime DB config) — they must be stable and
auditable.

## Store: Redis with memory fallback

- `createRateLimitStore(prefix)` returns a Redis-backed store when a Redis client is
  available → all cluster instances share counters (real max, not `N × max`).
- If Redis is missing or the store package fails to load, return `undefined` → the limiter
  falls back to an in-process memory store (graceful degradation). In prod, log/alert on
  this fallback.
- Each limiter gets its own prefix: `rl:base`, `rl:public`, `rl:auth`, `rl:admin`,
  `rl:login`, `rl:write`, `rl:slow`, `rl:{scope}`.

## Behavior rules

- Admin and public traffic never share a quota: the global limiter skips admin paths;
  admin routes use their own limiter.
- Authenticated requests key on JWT `sub`; invalid/missing token falls back to IP.
- 429 responses go through `Errors.tooMany()` → `{ error: { code, message } }` +
  `Retry-After` header (seconds). Distinct codes per tier (`RATE_LIMITED`,
  `LOGIN_RATE_LIMITED`).
- Answers carry the `RateLimit-*` headers, never the legacy `X-RateLimit-*`.
- One guard reads one budget per handler, so a request is counted exactly once.

## Per-route tiers

- **Uploads** — never rely on the write tier alone:
  `@RateLimit("upload")`, its ceiling in env
  keyed per user. Body-size limits cap one request, not request volume.
- **`/docs`** (OpenAPI UI + `openapi.json`) — own IP-keyed tier
  (`scope: "docs"`, `RATE_LIMIT_DOCS_MAX`), exempt from the global public limiter so a
  docs refresh storm never consumes API quota (and vice versa).

## Two stages

A limiter that runs before auth cannot know the user: a single pre-auth guard makes every per-user budget
fall back to the address, and an office behind one NAT shares one counter.

| Stage | Runs | Key |
|---|---|---|
| Anonymous | BEFORE auth, on public routes | Client address |
| Authenticated | AFTER auth | `t:<tenant>|u:<user>` |

- A fixed window in Redis: `INCR` + `EXPIRE NX` + `TTL` in one `MULTI`; 429 carries `Retry-After` and `details.retryAfterSeconds`.
- Bucket by route SHAPE (`/employees/:id`), never the full URL: an attacker would get a fresh budget per id.
- Redis down: requests pass and `RATE_LIMIT_BACKEND_UNAVAILABLE` is logged loudly.
- Every public route declares its budget, and the build fails otherwise. `trustProxy` is a hop count, never `true`.
- Variant: one named budget table in code instead of env ceilings, when budgets should change only through review. Either way
  a ceiling lives in one place and never in runtime config.

## Adding a new route

- Public read → the default budget is enough; add `@RateLimit("public")`/`@RateLimit("slowEndpoint")`
  for endpoints needing their own counter or expensive queries.
- Public write → route-level `@RateLimit("write")`; file upload → the upload tier above.
- Auth routes → `@RateLimit("auth")`; brute-forceable surfaces get `@RateLimit("login")`.
- Admin → `@RateLimit("admin")` on the controller; a budget of its own for high-cost actions.

[account-flows.md](account-flows.md),
[../standards/error-handling.md](../standards/error-handling.md),
[../backend/middlewares.md](../backend/middlewares.md).
