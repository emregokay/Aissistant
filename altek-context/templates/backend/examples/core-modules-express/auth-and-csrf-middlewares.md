# Core module — auth & CSRF middlewares

Full reference implementation of dual-transport auth, cookie helpers, `csrfProtect` and
`requirePermission`. Normative rules:
<!-- IF:auth.enabled -->
[security/auth.md](security/auth.md),
<!-- /IF -->
<!-- IF:auth.transport in (cookie, dual) -->
[security/csrf.md](security/csrf.md),
<!-- /IF -->
<!-- IF:auth.rbac -->
[security/rbac.md](security/rbac.md),
<!-- /IF -->
[backend/middlewares.md](backend/middlewares.md)
— this file is the code. `AuthUser` lives in `#core/context` next to `RequestContext`:

```ts
export interface AuthUser {
  id: string;                          // internal id — server-side only, never serialized
  publicId: string;                    // {{PUBLIC_ID_FIELD}} — the only client-facing identity
  roles: Role[];                       // filled by requirePermission (empty until then)
  permissions: ReadonlySet<PermKey>;
  impersonatedBy?: string;
}
```

## `src/core/auth/cookies.ts` — setter / clearer

```ts
import type { Response } from "express";
import { env } from "#config/env.js";

// Attribute table: security/auth.md. __Host- needs Secure + Path=/ + no Domain; the
// Path-scoped refresh cookie therefore uses __Secure-. Cross-subdomain deploys set
// AUTH_COOKIE_DOMAIN and drop both prefixes.
export const COOKIE = {
  access: env.AUTH_COOKIE_DOMAIN ? "access" : "__Host-access",
  refresh: env.AUTH_COOKIE_DOMAIN ? "refresh" : "__Secure-refresh",
  csrf: "csrf",
} as const;

const REFRESH_PATH = "{{API_BASE}}{{API_VERSION_PREFIX}}/auth/refresh";   // never rides on normal API calls

const base = {
  httpOnly: true,
  secure: env.AUTH_COOKIE_SECURE,                  // 1 in prod
  sameSite: env.AUTH_COOKIE_SAMESITE,              // "lax" default
  ...(env.AUTH_COOKIE_DOMAIN ? { domain: env.AUTH_COOKIE_DOMAIN } : {}),
} as const;

export function setAuthCookies(res: Response, t: {
  accessToken: string; refreshToken: string; csrfToken: string;
  accessMaxAgeMs: number; refreshMaxAgeMs: number;   // derived from JWT TTLs by the auth service
}): void {
  res.cookie(COOKIE.access, t.accessToken, { ...base, path: "/", maxAge: t.accessMaxAgeMs });
  res.cookie(COOKIE.refresh, t.refreshToken, { ...base, path: REFRESH_PATH, maxAge: t.refreshMaxAgeMs });
  res.cookie(COOKIE.csrf, t.csrfToken, { ...base, httpOnly: false, path: "/", maxAge: t.refreshMaxAgeMs }); // JS must read it
}

export function clearAuthCookies(res: Response): void {   // clear options must match set options
  res.clearCookie(COOKIE.access, { ...base, path: "/" });
  res.clearCookie(COOKIE.refresh, { ...base, path: REFRESH_PATH });
  res.clearCookie(COOKIE.csrf, { ...base, httpOnly: false, path: "/" });
}
```

## `src/core/auth/user-cache.ts` — auth cache (TTL 60 s)

```ts
import { db } from "#db/client.js";
import { userRepository } from "#repositories/user.repository.js";

const TTL_MS = 60_000;

export interface AuthUserState {
  id: string;
  publicId: string;                    // row.{{PUBLIC_ID_FIELD}}
  eligible: boolean;                   // isActive && !isBanned
  passwordChangedAt: Date | null;
}

const cache = new Map<string, { state: AuthUserState | null; expiresAt: number }>();

async function refresh(userId: string): Promise<AuthUserState | null> {
  const row = await userRepository.findAuthState(db, userId);   // soft-deleted → null → SESSION_REVOKED
  const state = row === null ? null : {
    id: row.id, publicId: row.{{PUBLIC_ID_FIELD}},
    eligible: row.isActive && !row.isBanned, passwordChangedAt: row.passwordChangedAt,
  };
  cache.set(userId, { state, expiresAt: Date.now() + TTL_MS });
  return state;
}

export async function getAuthUserState(userId: string): Promise<AuthUserState | null> {
  const hit = cache.get(userId);
  if (hit && hit.expiresAt > Date.now()) {
    // HARD RULE: never reject off a stale entry — when the cache says ineligible, do a
    // one-shot fresh DB check first (closes the stale-403 window after an unban).
    if (hit.state !== null && !hit.state.eligible) return refresh(userId);
    return hit.state;
  }
  return refresh(userId);
}

// Called by ban / soft-delete / password-reset flows (security/auth.md).
export function invalidateUserAuthCache(userId: string): void { cache.delete(userId); }
```

## `src/middlewares/auth/authenticate.ts` — `requiredAuth` / `optionalAuth`

```ts
import type { NextFunction, Request, Response } from "express";
import jwt from "jsonwebtoken";
import { env } from "#config/env.js";
import { Errors, type AppError } from "#core/errors/index.js";
import type { AuthUser } from "#core/context/index.js";
import { COOKIE } from "#core/auth/cookies.js";
import { getAuthUserState } from "#core/auth/user-cache.js";

declare global { namespace Express { interface Request { authVia?: "bearer" | "cookie" } } }

const AUTH_MEMO = Symbol("authResult");   // per-request memo — stacked routers never re-verify
interface AuthMemo { user?: AuthUser; authVia?: "bearer" | "cookie"; error?: AppError }
type MemoizedRequest = Request & { [AUTH_MEMO]?: AuthMemo };
interface AccessClaims { sub: string; sid?: string; iat: number; exp: number }

// Bearer FIRST, access-cookie fallback — the tag drives CSRF immunity and logging.
function extractToken(req: Request): { token?: string; via?: "bearer" | "cookie" } {
  const header = req.headers.authorization;
  if (header?.startsWith("Bearer ")) return { token: header.slice(7), via: "bearer" };
  const cookie = (req.cookies as Record<string, string> | undefined)?.[COOKIE.access];
  return cookie ? { token: cookie, via: "cookie" } : {};
}

function verifyAccess(token: string): AccessClaims {
  try { return jwt.verify(token, env.JWT_ACCESS_SECRET) as AccessClaims; }
  catch (err) {
    throw err instanceof jwt.TokenExpiredError
      ? Errors.unauthorized("TOKEN_EXPIRED") : Errors.unauthorized("TOKEN_INVALID");
  }
}

async function resolve(req: MemoizedRequest): Promise<AuthMemo> {
  if (req[AUTH_MEMO]) return req[AUTH_MEMO];
  const memo: AuthMemo = {};
  const { token, via } = extractToken(req);
  if (token) {
    try {
      const claims = verifyAccess(token);
      const state = await getAuthUserState(claims.sub);
      if (state === null) throw Errors.unauthorized("SESSION_REVOKED");            // user gone
      if (state.passwordChangedAt && state.passwordChangedAt.getTime() > claims.iat * 1000)
        throw Errors.unauthorized("SESSION_REVOKED");                              // password changed after issue
      if (!state.eligible) throw Errors.forbidden("USER_INACTIVE_OR_BANNED");      // valid credential, ineligible account
      memo.user = { id: state.id, publicId: state.publicId, roles: [], permissions: new Set() };
      memo.authVia = via;
    } catch (err) { memo.error = err as AppError; }   // memoized failure — optionalAuth swallows it
  }
  req[AUTH_MEMO] = memo;
  return memo;
}

// Express 5 forwards rejected promises to errorHandler — no try/catch needed.
export async function requiredAuth(req: Request, _res: Response, next: NextFunction): Promise<void> {
  const memo = await resolve(req as MemoizedRequest);
  if (memo.error) throw memo.error;
  if (!memo.user) throw Errors.unauthorized("TOKEN_MISSING");
  req.context.user = memo.user; req.authVia = memo.authVia;
  next();
}

export async function optionalAuth(req: Request, _res: Response, next: NextFunction): Promise<void> {
  const memo = await resolve(req as MemoizedRequest);   // never throws: anonymous continues
  if (memo.user) { req.context.user = memo.user; req.authVia = memo.authVia; }
  next();
}
```

## `src/middlewares/security/csrf-protect.ts`

```ts
import { timingSafeEqual } from "node:crypto";
import type { NextFunction, Request, Response } from "express";
import jwt from "jsonwebtoken";
import { env } from "#config/env.js";
import { Errors } from "#core/errors/index.js";
import { verifyCsrfToken } from "#core/security/csrf-token.js";   // token format: security/csrf.md
import { COOKIE } from "#core/auth/cookies.js";

const WRITE = new Set(["POST", "PUT", "PATCH", "DELETE"]);
const EXEMPT_PATHS = new Set<string>([   // exact paths only — never regexes (security/csrf.md)
<!-- IF:modules.payments -->
  "{{API_BASE}}{{API_VERSION_PREFIX}}/webhooks/{{PROVIDER}}",   // signature-verified inbound webhook
<!-- /IF -->
]);

const cookiesOf = (req: Request) => req.cookies as Record<string, string> | undefined;
const hasAuthCookie = (req: Request) =>
  Boolean(cookiesOf(req)?.[COOKIE.access] ?? cookiesOf(req)?.[COOKIE.refresh]);

// HMAC binding id: the session bundle mints `sid` (= session jti) into the access JWT —
// the one payload addition cookie mode requires — so binding checks statelessly, pre-auth.
function sessionIdOf(req: Request): string | undefined {
  const token = cookiesOf(req)?.[COOKIE.access];
  if (!token) return undefined;
  try { return (jwt.verify(token, env.JWT_ACCESS_SECRET) as { sid?: string }).sid; }
  catch { return undefined; }
}

export function csrfProtect(req: Request, _res: Response, next: NextFunction): void {
  // HARD RULE: enforce exactly when — write method AND auth cookie AND no Bearer header.
  // Nothing else, ever. Bearer/mobile is immune; AUTH_COOKIE_ENABLED=0 kills the predicate.
  const enforce = env.AUTH_COOKIE_ENABLED
    && WRITE.has(req.method)
    && hasAuthCookie(req)
    && !req.headers.authorization?.startsWith("Bearer ");
  if (!enforce || EXEMPT_PATHS.has(req.path)) return next();

  // Fetch metadata: explicit cross-site → 403 regardless of token; absence never rejects.
  if (req.headers["sec-fetch-site"] === "cross-site") throw Errors.forbidden("CSRF_TOKEN_INVALID");
  const origin = req.headers.origin;
  if (origin && !env.CORS_ORIGINS.split(",").includes(origin)) throw Errors.forbidden("CSRF_TOKEN_INVALID");

  const header = req.get("x-csrf-token") ?? "";
  const cookie = cookiesOf(req)?.[COOKIE.csrf] ?? "";
  const sessionId = sessionIdOf(req);
  if (!header || !cookie || !sessionId) throw Errors.forbidden("CSRF_TOKEN_INVALID");

  // Double submit: header equals cookie — timing-safe, never `===`.
  const a = Buffer.from(header), b = Buffer.from(cookie);
  if (a.length !== b.length || !timingSafeEqual(a, b)) throw Errors.forbidden("CSRF_TOKEN_INVALID");
  // Signed: HMAC binds the token to the CURRENT session — defeats planted cookie pairs.
  if (!verifyCsrfToken(header, sessionId)) throw Errors.forbidden("CSRF_TOKEN_INVALID");
  next();
}
```

<!-- IF:auth.rbac -->
## `src/middlewares/rbac/require-permission.ts` — 60 s permission cache

```ts
import type { NextFunction, Request, Response } from "express";
import { Errors } from "#core/errors/index.js";
import { db } from "#db/client.js";
import { rbacRepository } from "#repositories/rbac.repository.js";
import { PERMS, type PermKey } from "../../constants/permissions.js";
import { ROLES, type Role } from "../../constants/roles.js";

declare global { namespace Express { interface Request { requirePermissions?: PermKey[] } } }

const TTL_MS = 60_000;
interface PermEntry { roles: Role[]; perms: ReadonlySet<PermKey>; expiresAt: number }
const permCache = new Map<string, PermEntry>();

async function loadPermissions(userId: string): Promise<PermEntry> {
  const hit = permCache.get(userId);
  if (hit && hit.expiresAt > Date.now()) return hit;
  const roles = await rbacRepository.findRoleNames(db, userId);   // UserRole → Role.name
  const perms = new Set<PermKey>(
    roles.includes(ROLES.SUPER_ADMIN)
      ? Object.values(PERMS)                                      // full set up front
      : await rbacRepository.findPermissionKeys(db, userId),      // RolePermission + UserPermission GRANT/DENY
  );
  const entry: PermEntry = { roles, perms, expiresAt: Date.now() + TTL_MS };
  permCache.set(userId, entry);
  return entry;
}

// Called on ANY role/permission change (security/rbac.md).
export function invalidatePermissionCache(userId: string): void { permCache.delete(userId); }

// Array = OR semantics: at least ONE key required. SUPER_ADMIN always passes.
export function requirePermission(required: PermKey | PermKey[]) {
  const keys = Array.isArray(required) ? required : [required];
  return async (req: Request, _res: Response, next: NextFunction): Promise<void> => {
    const user = req.context.user;
    if (!user) throw Errors.unauthorized("TOKEN_MISSING");        // requiredAuth must run first
    const { roles, perms } = await loadPermissions(user.id);
    user.roles = roles;                                           // feeds assertOwnership in services
    user.permissions = perms;
    req.requirePermissions = keys;                                // recorded for the admin access log
    if (roles.includes(ROLES.SUPER_ADMIN) || keys.some((k) => perms.has(k))) return next();
    throw Errors.forbidden("PERMISSION_DENIED");
  };
}
```
<!-- /IF -->

## Wire-up

```ts
// src/app.ts (excerpt) — positions per ../../backend/middlewares.md
app.use(express.json({ limit: "1mb", verify: rawBodyCapture }));   // rawBody: idempotency + webhooks
app.use(cookieParser());
app.use(requestLogger, requestContext, extractClient);
app.use(csrfProtect);                 // global, before baseRateLimit and routes
app.use(baseRateLimit);
// cors(corsConfig) earlier in the chain: allowedHeaders MUST include "x-csrf-token"

// routes/v1/{{RESOURCES}}.routes.ts
router.get("/{{RESOURCES}}", publicRateLimit, optionalAuth, validate(listSchema), controller.list);
router.post("/{{RESOURCES}}", writeRateLimit, requiredAuth, validate(createSchema), controller.create);
```

See also: [backend/middlewares.md](backend/middlewares.md),
<!-- IF:auth.enabled -->
[security/auth.md](security/auth.md),
<!-- /IF -->
<!-- IF:auth.transport in (cookie, dual) -->
[security/csrf.md](security/csrf.md),
<!-- /IF -->
<!-- IF:auth.rbac -->
[security/rbac.md](security/rbac.md),
<!-- /IF -->
<!-- IF:backend.device_identity -->
[backend/identity-and-context.md](backend/identity-and-context.md),
<!-- /IF -->
[examples/core-modules/errors-and-response.md](examples/core-modules/errors-and-response.md), [examples/core-modules/config-env-and-registry.md](examples/core-modules/config-env-and-registry.md)
