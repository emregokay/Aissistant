# Authentication

Dual-transport auth is the reference model: ONE auth business logic (hashing, sessions, rotation, reuse detection) behind a platform-aware transport — web gets httpOnly cookies, everything else keeps `Authorization: Bearer` + JSON refresh. This project: the kernel reads both carriers, but the only client is the mobile app, so no route issues cookies: login and refresh always answer the bearer body below.

## This project (owner's decision, 2026-12-12)

Single user, username + password. The one account is written by `npm run bootstrap:owner` from `OWNER_USERNAME` / `OWNER_PASSWORD` (idempotent; a changed password re-hashes and revokes every session). There is no sign-up and no third-party sign-in. Code: `src/modules/identity/`.

| Route | Marker · budget | Answer |
|---|---|---|
| `POST /api/v1/auth/login` `{ username, password }` | `@Public()` · `@RateLimit("login")` | 200 session bundle (bearer) · 401 `INVALID_CREDENTIALS` · 403 `USER_LOCKED` |
| `POST /api/v1/auth/refresh` `{ refreshToken }` | `@Public()` · `@RateLimit("auth")` | 200 new bundle · 401 per the catalog below |
| `DELETE /api/v1/sessions` | `@Authenticated()` | 204: revokes the session of the presented access token |
| `GET /api/v1/me` | `@Authenticated()` | 200 `{ id, username, displayName, createdAt }` |

No RBAC: an authenticated user holds every permission key (`AuthorizationService`); the guard chain keeps its shape.

## Token model

- **Access token** — JWT, TTL `15m`, payload `{ sub, iat, exp }` (`sub` = internal user id).
- **Refresh token** — JWT, TTL `30d`, payload `{ sub, jti: randomUUID() }`.
  The `jti` matters: without it, parallel refresh calls in the same second produce
  identical JWT strings that collide on the unique session-hash column.
- Separate secrets `JWT_ACCESS_SECRET` / `JWT_REFRESH_SECRET`.
- Passwords: **argon2id** behind the single hash service `#core/hash` (`hash(plain)` /
  `verify(plain, hash)`); bcrypt (cost ≥ 12) is the documented alternative — the interface hides the choice.
- Password reset, email verification, login lockout: [account-flows.md](account-flows.md).

HARD RULE: TTLs and secrets are never hardcoded — read via `#config/env` only.

## Transport detection

Explicit opt-in only — the client declares itself:

```ts
// onRequest hook: ctx.client.platform ← X-App-Platform header
const cookieMode = env.AUTH_COOKIE_ENABLED
  && env.AUTH_WEB_PLATFORMS.split(",").includes(platform ?? ""); // e.g. "WEB,WEB_ADMIN"
```

- HARD RULE: never infer transport from User-Agent. Clients that omit `X-App-Platform`
  keep the JSON contract — mobile regression risk is zero.
- `AuthGuard` tags every authenticated request: `ctx.session.authVia = "cookie" | "bearer"`
  (Bearer read first, access-cookie fallback).
- Kill switch: `AUTH_COOKIE_ENABLED=0` reverts everyone to token-in-JSON — the rollback story.

## Cookie attributes

| Cookie | Purpose | Attributes | Path |
|---|---|---|---|
| `__Host-access` | access JWT | HttpOnly; Secure; SameSite=Lax | `/` |
| `__Secure-refresh` | refresh JWT | HttpOnly; Secure; SameSite=Lax | `/api/v1/auth/refresh` |
| `csrf` | CSRF double-submit | Secure; SameSite=Lax — **not** HttpOnly (JS must read it) | `/` |

- `__Host-` prefix (requires Secure, `Path=/`, no Domain) whenever no cross-subdomain sharing is needed. The refresh cookie is Path-scoped so it never rides along on normal API calls; prefix rules there force `__Secure-` instead of `__Host-`.
- Cross-subdomain deployments set `AUTH_COOKIE_DOMAIN` (e.g. `.example.com`) and drop the prefixes. Env keys: `AUTH_COOKIE_ENABLED`, `AUTH_WEB_PLATFORMS`, `AUTH_COOKIE_DOMAIN`, `AUTH_COOKIE_SECURE` (1 in prod), `AUTH_COOKIE_SAMESITE` (lax default).

## Web flow (cookie transport)

Login/refresh set the three cookies and strip raw tokens from the JSON body:

```ts
// 200 body for cookie-mode login/refresh
{ data: { user: UserResponseDto, tokenDelivery: "cookie", csrfToken: string,
          accessTokenExpiresAt: number } }   // epoch ms
```

`accessTokenExpiresAt` is mandatory: the SPA cannot decode an httpOnly JWT and needs the timestamp for proactive refresh scheduling.
CSRF token contract: [csrf.md](csrf.md).

## Mobile flow (bearer transport)

```ts
// 200 body for bearer-mode login/refresh
{ data: { user: UserResponseDto, tokenDelivery: "json", accessToken: string,
          refreshToken: string, accessTokenExpiresAt: number } }
```

Refresh/logout send `{ refreshToken }` in the JSON body. This project: refresh does; sign-out (`DELETE /sessions`) needs only the access token, whose `sid` names the row.

## Dual-read hydration (refresh/logout)

Refresh/logout controllers resolve the token as **body first, cookie fallback** — `body.refreshToken ?? request.cookies["__Secure-refresh"]` — and pass it to the service. Mobile keeps body refresh; legacy web sessions holding localStorage tokens migrate silently. Never hydrate by mutating the request object.

## `AuthGuard` + semantic 401 codes

`AuthGuard` (credential mandatory, sets `ctx.actor`; on a `@Public()` route a valid credential
still sets it, and none leaves the caller anonymous). Rejections use `Errors.unauthorized(code)`:

| Code | When | Client behavior |
|---|---|---|
| `TOKEN_MISSING` | no Bearer header and no access cookie | attach credential / go to login |
| `TOKEN_INVALID` | malformed header, bad signature, wrong `typ` | discard tokens, logout |
| `TOKEN_EXPIRED` | signature ok, `exp` passed | call refresh once, retry |
| `SESSION_REVOKED` | session revoked, user deleted, or password changed after token `iat` (`passwordChangedAt` check) | full logout, re-login |
| `REFRESH_TOKEN_STALE` | refresh replay inside the ~120s rotation-race window | retry with newest token, else re-login |
| `REFRESH_TOKEN_REUSED` | refresh replay outside the window | logout + security notice |

Inactive/banned/soft-deleted users get **403** `USER_INACTIVE_OR_BANNED` — the credential
is valid, the account is not; client logs out with a friendly message.

### Auth cache memoization

To avoid a DB lookup per request, `AuthGuard` reads a small in-process user cache (TTL ~60s) holding only DB-side state: `id, publicId, isActive, isBanned, deletedAt, passwordChangedAt`; ban / soft-delete / password-reset flows call `invalidateUserAuthCache(userId)`.
HARD RULE: when the cache says inactive/banned, do a one-shot fresh DB check before rejecting — closes the stale-403 window after an unban. Memoize the guard's result per request (a `Symbol` on `req`) so stacked routers don't re-run verification.

## Session bundle and devices

Successful login issues a **session bundle**: device record upsert → revoke prior active sessions for the same user+device → create a session row storing the **SHA-256 hash of the refresh token** (never the token itself) + a login audit event. `GET /auth/devices` lists active sessions; `POST /auth/devices/:id/revoke` kills one.

This project: no device table and no device endpoints yet. Login writes the `Session` row (hash only, platform, app version, IP, user agent) and a `LOGIN_SUCCESS` security event in one transaction; each login opens a new family.

## Refresh — rotation + reuse classification

`POST /api/v1/auth/refresh`:

1. JWT verify fails → 401 `TOKEN_INVALID`.
2. Hash matches an active session → **rotation**: revoke the old session, issue a new bundle (cookie mode re-sets all three cookies).
3. No match → classify: a rotated-away token inside **~120 s** → `REFRESH_TOKEN_STALE` (a race:
   401, nothing else). Outside the window → revoke that token's FAMILY and write
   `TOKEN_REUSE_DETECTED`; classifying alone left stolen tokens usable. Variants:
   [session-variants.md](session-variants.md).

HARD RULE: reuse revokes one family, never the user's other sessions: that turns races into false
global logouts in production.

- A valid signature with no matching row, or a row revoked any other way (logout, reuse) → `SESSION_REVOKED`.
- Rotation is not a sign-out: an access token of a rotated-away row stays valid for its short TTL while its family
  still has an active row, so requests in flight during a refresh do not end the session. Logout and reuse end the family.

## Revocation triggers

| Trigger | Action |
|---|---|
| Logout | revoke session by hash + audit event |
| Password change/reset | `revokeAllSessionsEverywhere` + `invalidateUserAuthCache` (here: `bootstrap:owner` with a new `OWNER_PASSWORD`) |
| Account ineligible (ban / soft delete) | every session dies at next refresh |
| Device revoke endpoint | revoke that one session row |

## Public identifier pattern

HARD RULE: the internal DB id (autoincrement) of the authenticated user never appears in
auth/me responses — it is enumerable and leaks row counts. The only client-side identity
is `publicId` (UUID), exposed as `id` by mappers. This project's `User.id` is itself a UUID v7
(no autoincrement column), so it is exposed as `id` directly.

- Per-user channels/payloads are addressed by public id; subscribe guards compare against it.
- The client never knows its internal id, so "assigned to me" filters use a **`me`
  sentinel** query value that the controller resolves from `ctx.actor.id` server-side.
- Exception: admin endpoints managing OTHER users may expose internal ids as tooling; the caller's own session identity never does.

## Development API key

So the owner does not type credentials in the simulator, `X-Api-Key: <DEV_API_KEY>` authenticates a request as the owner.

- `AuthGuard` checks the header before any token: a match (`devApiKeyMatches`, SHA-256 of both sides, then `timingSafeEqual`)
  makes the owner the actor with `ctx.authVia = "api_key"` and no session row; a mismatch is 401 `TOKEN_INVALID`;
  the key together with a Bearer header is 400.
- `DEV_API_KEY` is at least 32 characters, lives in the gitignored `.env`, and is never logged: the masker matches the
  `x-api-key` header name and the key's `pdk_` value shape; boot logs `DEV_API_KEY_ENABLED` without the value.
- The mobile app sends it only from its dev flavor, read from a gitignored config file (root `ai-context/contracts.md`).

HARD RULE: the env schema refuses to boot when `NODE_ENV=production` and `DEV_API_KEY` is set (and in any non-api role).
A production process holding the dev key does not start; a test proves it (`tests/unit/env.test.ts`).

## Anti-patterns

- Transport decided by User-Agent sniffing.
- A raw refresh token stored anywhere server-side — SHA-256 hash only.
- Access token in a JS-readable cookie or localStorage on web; refresh cookie with `Path=/`.
- Blanket session revocation inside reuse detection.
- argon2/bcrypt calls outside `#core/hash`; direct `process.env` reads in auth code (`#config/env` only).

See also: [account-flows.md](account-flows.md) · [session-variants.md](session-variants.md) · [../standards/error-handling.md](../standards/error-handling.md) · [csrf.md](csrf.md) · [../examples/core-modules/README.md](../examples/core-modules/README.md)
