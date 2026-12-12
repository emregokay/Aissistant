# Auth & Security

Session handling, request security, and client hardening. This is the frontend half of
the backend dual-transport auth contract (`{{AUTH_TRANSPORT}}`): the API accepts
httpOnly-cookie sessions (web default) and bearer tokens (native/legacy clients).
Web builds run in **cookie mode** unless the legacy flag is set.

## Transport modes

| Mode | Token storage | Sent via | When |
|---|---|---|---|
| `cookie` (default) | httpOnly `Secure SameSite=Lax` cookies set by the API | Automatic, `credentials: "include"` | All new web projects |
| `bearer` (legacy fallback) | `localStorage` | `Authorization: Bearer` header | Only against backends that cannot set cookies yet |

Activation: `VITE_AUTH_TRANSPORT` typed in `src/lib/env.ts` (default `cookie`).

HARD RULE: token-in-localStorage code exists only inside the legacy adapter in
`src/lib/api/auth-transport.ts` — no page, hook, or store touches raw tokens.

## Cookie mode mechanics

- The API sets `access` ({{JWT_ACCESS_TTL}}) and `refresh` ({{JWT_REFRESH_TTL}})
  httpOnly cookies on login/refresh; JS never sees token values. `src/lib/api/client.ts`
  sends `credentials: "include"`; backend CORS must allow the origin with `credentials: true`.
- CSRF: the API sets a JS-readable `csrf` cookie; the client mirrors it into an
  `x-csrf-token` header on every write (POST/PUT/PATCH/DELETE):

```ts
function csrfHeader(): HeadersInit {
  const v = document.cookie.match(/(?:^|; )csrf=([^;]+)/)?.[1];
  return v ? { "x-csrf-token": decodeURIComponent(v) } : {};
}
```

- JS cannot read httpOnly cookie expiry, so login/refresh responses return
  `accessTokenExpiresAt` (epoch ms) in the body — this drives proactive refresh timing.

## Refresh contract (single-flight)

- Proactive: refresh `PROACTIVE_REFRESH_LEEWAY_MS = 60_000` (60s) before
  `accessTokenExpiresAt`; re-check on a 30s tick and on `visibilitychange` (tab wake).
- Reactive: 401 triggers one shared refresh; concurrent 401s queue behind it.

```ts
// src/lib/api/client.ts — the ONLY place refresh logic lives
const RENEWABLE = new Set(["TOKEN_EXPIRED", "TOKEN_MISSING"]);   // a stale cookie; any other 401 is a verdict
let refreshPromise: Promise<void> | null = null;

export function refreshSession(): Promise<void> {
  refreshPromise ??= rawPost<RefreshResponse>("/auth/refresh") // cookie carries refresh token
    .then((r) => scheduleProactiveRefresh(r.accessTokenExpiresAt))
    .finally(() => { refreshPromise = null; });
  return refreshPromise; // concurrent callers await the same promise (the failed-request queue)
}

async function request<T>(path: string, init: ApiInit = {}): Promise<T> {
  const mark = readCookie("csrf");                     // every rotation issues a new one
  const res = await doFetch(path, init);               // builds its headers each time: the retry re-reads CSRF
  if (res.status === 401 && !init._retry && RENEWABLE.has(await codeOf(res))) {
    if (readCookie("csrf") === mark) await refreshSession();   // changed: already rotated; a second rotation revokes the first's retries
    return request<T>(path, { ...init, _retry: true });        // once, same body, same idempotency key
  }
  return parse<T>(res);
}
```

| Status | Handling |
|---|---|
| 401 `TOKEN_EXPIRED`, `TOKEN_MISSING` | Refresh + retry once; a second 401 → `logout("Session expired")` |
| 401 `REFRESH_TOKEN_STALE`, on the refresh | Another tab rotated: wait up to 2 s for the `csrf` cookie to change, then retry once |
| 401 `SESSION_REVOKED`, `TOKEN_INVALID`, `REFRESH_TOKEN_REUSED` | `logout`: a refresh cannot revive it |
| 401 `INVALID_CREDENTIALS`, `MFA_REQUIRED`; 403 `REAUTH_*` | The form or dialog that asked answers it: a mistyped password never ends a session |
| 403, any other | Toast via `@/lib/utils/toast` — session stays open |
| 5xx | Generic toast + report ([standards/errors-and-monitoring.md](standards/errors-and-monitoring.md)) |
| Other 4xx | Surface-level handling (form field errors etc.), no global toast |

## AuthContext contract

```ts
interface AuthContextValue {
  user: User | null;
  isAuthenticated: boolean;
  isLoading: boolean;      // initial session restore via GET /auth/me
  isRefreshing: boolean;   // token refresh in flight
  hasRole: (...roles: Role[]) => boolean;
  hasPermission: (perm: Permission) => boolean;
  login: (input: LoginInput) => Promise<void>;  // server sets cookies, then /auth/me
  logout: (reason?: string) => Promise<void>;   // POST /auth/logout clears cookies
}
```

- `logout()` clears the Query cache (`queryClient.clear()`) and non-persisted stores,
  then navigates to `/`. User-initiated logout passes no `reason` — no misleading "Session expired" toast.

## Protected routes & permission gates

```tsx
// src/app/router.tsx
<Route element={<ProtectedRoute roles={["{{STAFF_ROLE_A}}", "{{STAFF_ROLE_B}}"]} />}>
  <Route path="/settings" element={<SettingsPage />} />
</Route>
```

- While `isLoading || isRefreshing`: render the route's `PageSkeleton` — content flash
  and blank frames forbidden ([standards/loading-and-skeleton.md](standards/loading-and-skeleton.md)).
- `!isAuthenticated` → `<Navigate to="/login" state={{ from: location.pathname }} replace />`.
- Role/permission miss → `EmptyState variant="no-permission"` in place, naming the permission — never
  a redirect ([routing-and-navigation.md](standards/routing-and-navigation.md)); `hasPermission` hides controls.

After-login redirect — validate, never trust arbitrary router state:

```ts
const from = (location.state as { from?: string } | null)?.from;
const redirectTo = // fallback "/" resolves the role's landing — never a hard-coded feature route
  from?.startsWith("/") && !from.startsWith("//") && from !== "/" ? from : "/";
```

## Multi-tab logout

Cookie mode shares the session across tabs automatically; a channel propagates the UI
reset so no tab keeps rendering a dead session:

```ts
// src/lib/hooks/useAuthChannel.ts
const ch = new BroadcastChannel("auth");
ch.postMessage({ type: "logout" }); // every tab listens → clears caches, redirects
```

Fallback without `BroadcastChannel`: an `auth:logout` timestamp key + window `storage` event.

## Reauth for dangerous actions

Irreversible or high-risk operations (bulk delete, force-logout, role change):

1. Action triggered → `useReauthAction` checks the in-memory cache; without a valid
   reauth token it opens `<ReauthDialog>` (password + TOTP when enabled).
2. The API returns a short-lived reauth token; the real request carries it as
   `x-reauth-token`. Missing/expired token → API responds 403.
3. Cache: memory only (non-persisted Zustand slice), 10 min TTL, cleared on logout.
4. UI: `ConfirmDialog` destructive variant + reauth — that pair is sufficient;
   double-confirm is forbidden. Success toast may note "This action was audit-logged."

HARD RULE: reauth tokens are never persisted — no localStorage, sessionStorage, or
JS-written cookies.

## Global ErrorBoundary

One `<ErrorBoundary>` wraps the router at the top of `src/app/`. Production fallback is
generic (no stack traces) with a "Reload page" action; errors report to monitoring
([standards/errors-and-monitoring.md](standards/errors-and-monitoring.md)).

## CSP (Vite)

Production CSP ships as a server/edge header (Nginx, CDN); a `<meta>` tag in
`index.html` is a dev-only stopgap. Vite emits no inline scripts in production, so:

```
default-src 'self'; base-uri 'self'; form-action 'self'; frame-ancestors 'none';
script-src 'self' 'nonce-{SERVER_NONCE}';
style-src 'self';
img-src 'self' data: blob:; font-src 'self' data:;
connect-src 'self' wss:;
```

Add the API origin to `connect-src` only when it is not same-origin (prefer a
same-origin `{{API_BASE}}` proxy). Inline-style libraries → hash allowlist, never
`'unsafe-inline'` in `script-src`. Next variant: nonce + CSP header set in middleware.

## Console policy

- No direct `console.*`. Use `@/lib/utils/logger`: `logger.dev(scope, ...args)` (no-op unless `import.meta.env.DEV`);
  `logger.warn`/`logger.error` run in all environments and forward as monitoring breadcrumbs.
- ESLint: `"no-console": ["warn", { "allow": ["warn", "error"] }]`.
- Vite build: `esbuild: { pure: ["console.log", "console.debug", "console.info"] }`. Never no-op `console.*` in a server-side file: [standards/personal-data-on-screen.md](standards/personal-data-on-screen.md).

## Mobile web & PWA notes

- Keep the API same-origin (`{{API_BASE}}` behind a reverse proxy) so cookies stay
  `SameSite=Lax`. A cross-site API domain forces `SameSite=None; Secure` and falls
  under iOS ITP, which caps and can purge such cookies — avoid it.
- iOS ITP may evict client storage after 7 days without engagement — never treat
  localStorage/IndexedDB as session proof; the httpOnly refresh cookie + `GET /auth/me`
  restore is the single source of truth.
- Login inputs: 16px minimum font on mobile ([standards/forms-and-validation.md](standards/forms-and-validation.md)).

## Anti-patterns

- `localStorage.setItem("accessToken"` / `"refreshToken"` outside `src/lib/api/auth-transport.ts`.
- `document.cookie =` writes for session cookies — only the server sets them.
- Refresh logic re-implemented in a component or feature hook — `client.ts` owns it.
- Missing `_retry` guard → infinite refresh loop on a revoked session.
- `useState(saving)` / `formState.isSubmitting` for login pending — use `mutation.isPending` ([standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md)).
- Double-confirm dialogs in front of dangerous actions.
- `'unsafe-inline'` in production `script-src` · `console.log` in committed code.
<!-- IF:modules.realtime -->
- `?token=` in a WebSocket URL while in cookie mode ([standards/realtime.md](standards/realtime.md)).
<!-- /IF -->

See also: [standards/api-client.md](standards/api-client.md) · [standards/routing-and-navigation.md](standards/routing-and-navigation.md) · [standards/errors-and-monitoring.md](standards/errors-and-monitoring.md) · [standards/forms-and-validation.md](standards/forms-and-validation.md)
<!-- IF:modules.realtime -->· [standards/realtime.md](standards/realtime.md)<!-- /IF -->
