# Middlewares

## Global chain (app entry) — canonical order

```
helmet                       // HTTP security headers — ../security/http-security.md
→ cors(corsConfig)           // credentialed CORS, origin allowlist
→ compression                // gzip above threshold
→ parsers                    // express.json/urlencoded with size limits (e.g. 1mb)
→ requestLogger              // request logging: done/4xx/5xx/slow lines
→ requestContext             // builds req.context (requestId validated or minted, ip, locale)
→ extractClient              // platform/device/geo → req.context.client
<!-- IF:backend.device_identity -->
→ ensureDeviceUser           // device-bound anonymous identity — identity-and-context.md
<!-- /IF -->
→ csrfProtect                // cookie-auth writes only — ../security/csrf.md
→ baseRateLimit              // global limit (health exempt) — ../security/rate-limit.md
→ {{API_BASE}} routes
→ notFound → errorHandler    // ALWAYS last
```

HARD RULE: context before auth, auth before rbac, rbac before audit; `errorHandler`
is registered last and is the ONLY place errors become HTTP responses
([standards/error-handling.md](standards/error-handling.md)).

## Catalog by category

<!-- IF:auth.enabled -->
### auth/

| Middleware | Mounted | Contract | Doc |
|---|---|---|---|
| `requiredAuth` | route/router | Auth mandatory (Bearer or auth cookie per transport); sets `req.context.user` + `req.authVia`; semantic 401 codes | [security/auth.md](security/auth.md) |
| `optionalAuth` | route | Sets `req.context.user` when a valid token exists, else leaves it unset; never throws | [security/auth.md](security/auth.md) |
<!-- IF:auth.rbac -->
| `requireAdmin` | admin router, after `requiredAuth` | Panel-role gate (+ 2FA policy if used) | [security/rbac.md](security/rbac.md) |
<!-- /IF -->
<!-- IF:auth.admin_surface -->
| `requireReauth()` | dangerous admin routes | Fresh-credential proof (short-TTL signed header) for destructive actions | [security/audit-and-reauth.md](security/audit-and-reauth.md) |
<!-- /IF -->
<!-- /IF -->

<!-- IF:auth.transport in (cookie, dual) -->
### security/

| Middleware | Mounted | Contract | Doc |
|---|---|---|---|
| `csrfProtect` | global, before `baseRateLimit` | Signed double-submit token + `Sec-Fetch-Site`; enforced ONLY for write method + auth cookie + no Bearer header | [security/csrf.md](security/csrf.md) |
<!-- /IF -->

<!-- IF:auth.admin_surface -->
<!-- IF:auth.rbac -->
### rbac/

| Middleware | Mounted | Contract | Doc |
|---|---|---|---|
| `requirePermission(...perms)` | admin route | At least ONE listed permission required; super-admin bypass | [security/rbac.md](security/rbac.md) |
| `requireRole(roles)` | admin route | Narrower role-name gate | [security/rbac.md](security/rbac.md) |
<!-- /IF -->

### audit/

| Middleware | Mounted | Contract | Doc |
|---|---|---|---|
| `withAudit({ action, entity })` | admin mutation route | Writes an audit record when the mutation returns 2xx (fire-and-forget) | [security/audit-and-reauth.md](security/audit-and-reauth.md) |
| `withApiAccessLog` | admin router | Access-log row for every admin request (read + write) | [security/audit-and-reauth.md](security/audit-and-reauth.md) |
<!-- /IF -->

### rateLimit/ — tiers

| Middleware | Mounted | Contract | Doc |
|---|---|---|---|
| `baseRateLimit` | global | Default cap for everything (health exempt) | [security/rate-limit.md](security/rate-limit.md) |
| `publicRateLimit` | public reads | Anon vs authenticated caps | [security/rate-limit.md](security/rate-limit.md) |
| `authRateLimit` | register/refresh | Soft cap on auth endpoints | [security/rate-limit.md](security/rate-limit.md) |
| `loginRateLimit` | login | Strict per-IP cap (credential stuffing) | [security/rate-limit.md](security/rate-limit.md) |
| `adminRateLimit` | admin router | Keyed by admin user id | [security/rate-limit.md](security/rate-limit.md) |
| `writeRateLimit` | public writes | POST/PUT/PATCH/DELETE spam protection | [security/rate-limit.md](security/rate-limit.md) |
| `dangerousRateLimit({...})` | exports/broadcasts | Factory for one-off strict caps | [security/rate-limit.md](security/rate-limit.md) |

Store: shared Redis counter when available, memory fallback. Full tier table with
numbers: [security/rate-limit.md](security/rate-limit.md).

### context/ and request/

| Middleware | Mounted | Contract | Doc |
|---|---|---|---|
| `requestLogger` | global | Logs request done/4xx/5xx/slow with requestId | [logging/logger.md](logging/logger.md) |
| `requestContext` | global | Adopts `X-Request-Id` only when it matches `^[A-Za-z0-9._-]{8,64}$`, otherwise mints `randomUUID()`. Echoes the id on the response. Builds `req.context` (`user` stays unset until auth). | [architecture/request-flow.md](architecture/request-flow.md) |
| `extractClient` | global | `X-App-Platform`/device/geo extraction into `req.context.client` | [architecture/request-flow.md](architecture/request-flow.md) |

- The request id goes into every log line and audit row of the request. Adopting an
  unchecked header lets a client forge correlation and write unbounded text into audit
  rows. Jobs and workers mint their own id and never adopt one.

### validation/, idempotency/, metrics/

| Middleware | Mounted | Contract | Doc |
|---|---|---|---|
| `validate({ body?, query?, params? })` | route | Strips U+0000 from the parsed copy ([standards/validation.md](standards/validation.md)), then runs the Zod parse → `req.validated`. Failures → `Errors.validation(details)`. | [backend/routing-and-validation.md](backend/routing-and-validation.md) |
| `idempotent()` | unsafe public writes | `Idempotency-Key` claim/replay per IETF draft semantics | [standards/idempotency.md](standards/idempotency.md) |
| `metrics` | global | Per-request OpenTelemetry duration/status histograms by route | [logging/observability.md](logging/observability.md) |

<!-- IF:auth.admin_surface -->
## Admin route stacking example

```ts
// Router-level pre-chain applied to all {{ADMIN_PREFIX}}/{{RESOURCES}} routes
router.use(adminRateLimit, requiredAuth, requireAdmin, withApiAccessLog);

router.post(
  "{{ADMIN_PREFIX}}/items",
  requirePermission(PERMS.ITEMS_WRITE),
  validate(createItemSchema),
  withAudit({ action: "ITEM_CREATE", entity: "Item" }),
  adminItemController.create,
);
```

Full write chain: `adminRateLimit → requiredAuth → requireAdmin → withApiAccessLog →
requirePermission → requireReauth → validate → withAudit → controller`. Dangerous
actions insert `requireReauth()` (and `dangerousRateLimit` if needed) before `validate`.
<!-- /IF -->

## Public route order

```ts
router.post("/items", writeRateLimit, requiredAuth, idempotent(), validate(createItemSchema), itemController.create);
```

## Rules

1. HARD RULE: route-level order is `rateLimit → auth → rbac → [reauth] → validate → audit → controller`. Document any deviation inline where it happens.
2. Webhook raw-body mounting is the only sanctioned parser deviation ([backend/routing-and-validation.md](backend/routing-and-validation.md)).
3. New middleware goes into the matching category folder under `src/core/middleware/` with a single responsibility — no god middleware.
4. Middleware never sends success responses; it either calls `next()` or throws/forwards an `AppError`.

See also: [backend/routing-and-validation.md](backend/routing-and-validation.md) ·
<!-- IF:backend.device_identity -->
[backend/identity-and-context.md](backend/identity-and-context.md) ·
<!-- /IF -->
<!-- IF:auth.enabled -->
[security/auth.md](security/auth.md) ·
<!-- /IF -->
<!-- IF:auth.transport in (cookie, dual) -->
[security/csrf.md](security/csrf.md) ·
<!-- /IF -->
[security/rate-limit.md](security/rate-limit.md) ·
[standards/idempotency.md](standards/idempotency.md) ·
[standards/error-handling.md](standards/error-handling.md)
