# Session & Auth

How the app stores tokens, keeps the access token fresh, reacts to 401s, expires and restores a
session, logs out, and gates guests. HTTP mechanics (interceptor order, `QueuedInterceptor`, retry
clone) are owned by [standards/networking.md](standards/networking.md); this doc owns the policy they implement.

## Files and states

| File (`lib/core/auth/`) | Owns |
|---|---|
| `token_store.dart` → `TokenStore` | the only reader/writer of `StorageKeys.accessToken` / `refreshToken` / `accessExpiresAt`; caches the access token in memory after the first read |
| `session_manager.dart` → `SessionManager` | `resolve()` from the splash gate, single-flight `refresh()`, `onSignedIn()`, `expire()`, `logout()`; exposes `ValueListenable<AuthState>` (the router's `refreshListenable`) |
| `auth_state.dart` → `AuthState` | sealed: `AuthUnknown` (before resolve) · `AuthGuest` · `Unauthenticated(expired:)` · `Authenticated(userId)` (profile and roles filled by `/auth/me`) |

```dart
// lib/core/auth/session_manager.dart — contract
abstract interface class SessionManager {
  ValueListenable<AuthState> get state;
  Future<AuthOutcome> resolve({Duration timeout = const Duration(seconds: 3)}); // once, from StartupGate; completes authResolved
  Future<String?> accessToken();                 // refreshes when < 30 s remain; null for guests
  Future<RefreshOutcome> refresh();              // single-flight; the HTTP call carries Options(extra: {'skipAuth': true})
  Future<void> onSignedIn(SessionBundle bundle);  // EVERY sign-in path ends here
  Future<void> expire(SessionExpiredReason reason);
  Future<void> logout({bool everywhere = false});
  String? get hashedUserId;                      // SHA-256(userId + AppEnv salt), first 16 hex chars — logs/analytics/crash identity
  bool get isStaff;                              // from roles or server-resolved domain; closes the analytics gate
}

sealed class RefreshOutcome { const RefreshOutcome(); }
final class Refreshed extends RefreshOutcome { const Refreshed(this.pair); final TokenPair pair; }
final class RefreshRejected extends RefreshOutcome { const RefreshRejected(); }         // 401 / invalid_grant
final class RefreshTransient extends RefreshOutcome { const RefreshTransient(this.failure); final Failure failure; }
```
<!-- IF:mobile.state=riverpod -->
`sessionManagerProvider` is a `keepAlive` provider; view models `ref.watch(authStateProvider)` and never touch `TokenStore`.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
`SessionManager` is a `registerLazySingleton`; `AuthCubit` mirrors `state` for widgets, and no other cubit touches `TokenStore`.
<!-- /IF -->

## Token storage and policy

| Item | Rule |
|---|---|
| Where | `SecureStore` with `KeychainAccessibility.first_unlock_this_device` (flutter_secure_storage 11.2.0, 2026-09) — [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) |
| Access token | lifetime `{{JWT_ACCESS_TTL}}` (≤ 15 min); treated as opaque — never decode claims for authorization decisions; roles come from `GET {{API_VERSION_PREFIX}}/auth/me` |
| Refresh token | rotating, `{{JWT_REFRESH_TTL}}` (≤ 30 days absolute, ≤ 14 days idle); server reuse detection revokes the family, so a refresh token is used exactly once |
| Expiry clock | `accessExpiresAt = receivedAt + expires_in` computed on the device at response time; never trust device clock vs server `exp` |
| Write order | `TokenStore.save()` writes refresh → access → expiresAt; a crash between writes still leaves a usable refresh token |
| Reads | a corrupt or partial pair is treated as "absent" and logged at warning; reads never clear storage |
| Transport | `Authorization: Bearer` header only; never in a URL, query string, log line, analytics parameter or crash breadcrumb |
| Grant | Authorization Code + PKCE (S256) through the system browser (`ASWebAuthenticationSession` / Custom Tabs); password grant and embedded WebView login are forbidden (RFC 8252 / RFC 9700) |

HARD RULE: `StorageKeys.accessToken` / `refreshToken` are read or written only inside `lib/core/auth/token_store.dart`.
HARD RULE: tokens never appear in a URL (`?token=`, `access_token=`), a log line or an analytics event.

## Refresh contract

- Proactive: `accessToken()` refreshes when fewer than 30 s remain; `AppLifecycleListener` resume calls `accessToken()` once so the first request after background never 401s ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)).
- Reactive: a 401 on a required-auth request triggers one `refresh()` and one retry of the original request (`extra['retried'] = true`).
- Single-flight: concurrent callers await the same future; a second refresh in parallel would burn the rotated token and log the user out.

```dart
Future<RefreshOutcome>? _inflight;
Future<RefreshOutcome> refresh() =>
    _inflight ??= _refreshOnce().whenComplete(() => _inflight = null);
```

HARD RULE: only `RefreshRejected` (HTTP 401 or `invalid_grant` from the refresh endpoint) ends a session; timeouts, offline and 5xx are `RefreshTransient` — the session stays, the failure surfaces, no logout.

### 401 decision table

| Request | On 401 |
|---|---|
| Required-auth endpoint (default) | `refresh()` → retry once → second 401 → `expire(SessionExpiredReason.rejected)` |
| Optional-auth endpoint (`Options(extra: {'authOptional': true})`: public content that personalizes when signed in) | retry once WITHOUT `Authorization`, only when the failed request carried one; schedule a background `refresh()`; the public content never blocks on auth |
| Anonymous public read (`extra['anonymous']`, GET only: user-independent data a CDN caches publicly) | never carries `Authorization` — a bearer token makes the server answer `Cache-Control: private` and every poll misses the cache; no refresh, no 401 retry; never for user-scoped or staff-filtered data |
| Refresh endpoint (`extra['skipAuth'] == true`) | never retried, never refreshed; mapped to `RefreshOutcome` |
| Credential submission: sign-in, sign-up, 2FA, OAuth exchange, password reset (`extra['skipAuth']`, never `authOptional`) | wrong credentials → `UnauthorizedFailure` to the form, never resent — a resend spends one of the server's lockout attempts; the session is untouched |
| Already retried (`extra['retried'] == true`) | propagate `UnauthorizedFailure`; no loop |
| Guest (no token) | no refresh; `UnauthorizedFailure` → guest gate |
| Any request returning 403 | session stays; `ForbiddenFailure` → no-permission UI ([standards/error-handling.md](standards/error-handling.md)) |

## Startup resolution

`StartupGate` calls `resolve(timeout: 3 s)` once; its `AuthOutcome` completes the `authResolved` gate, both owned by [architecture/app-startup.md](architecture/app-startup.md):

1. No refresh token → `Unauthenticated`, or `AuthGuest` when `StorageKeys.guestMode` is true → `AuthOutcome.unauthenticated`.
2. Refresh token present → `refresh()` within the 3 s cap: `Refreshed` → `Authenticated`; `RefreshTransient` (incl. timeout) → `Authenticated` with the cached access token (optimistic, offline-tolerant); `RefreshRejected` → `TokenStore.clear()` → `Unauthenticated(expired: true)`.
3. Authed bootstrap work (`/auth/me`, push registration, consent sync) starts only after the gate — an early 401 must never trigger the expiry UX.

## Session expired UX

- `expire()` is a no-op while `AuthUnknown` or `AuthGuest`; a second call within 2 s is ignored; one expiry flow at a time.
- Remember `returnTo` (current location) and keep form drafts ([standards/forms-and-validation.md](standards/forms-and-validation.md)); show `SessionExpiredScreen` (`PopScope(canPop: false)`) with the last method (`StorageKeys.lastAuthMethod`) preselected and the sign-in hint from `SecureStore` prefilled.
- Success → `onSignedIn()` → navigate to `returnTo`; "Sign out" → `logout()`. Copy comes from one l10n key (`sessionExpired`), shown once — never on a user-initiated logout.

HARD RULE: re-login must resolve to the same `userId`; a different account first runs `logout()` (full wipe) — no identity inherits the previous user's caches, roles or analytics identity.

## Sign-in and sign-out hooks (same everywhere)

| `onSignedIn(bundle)` — in order | `logout()` — in order |
|---|---|
| 1. `TokenStore.save(pair)` | 1. cancel in-flight requests (`ApiClient.cancelAll()`), pause realtime/sync |
| 2. `state = Authenticated(userId)`; `guestMode = false` | 2. `POST {{API_VERSION_PREFIX}}/auth/logout` (or `/sessions` when `everywhere`) — 5 s timeout, best-effort |
| 3. `GET /auth/me` → profile/roles | 3. `TokenStore.clear()` + `StorageWiper.wipeUserData()` ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)) + `AppImageCache.manager.emptyCache()` ([standards/images-and-assets.md](standards/images-and-assets.md)) |
| 4. `CrashReporter.setUser(hashedUserId)`, analytics identify with `hashedUserId` | 4. push `deleteToken()`, analytics `reset()`, `CrashReporter.setUser(null)` |
| 5. push token registration | 5. `navigationReady.value = false` + `PendingNavigation.clear()` ([architecture/app-startup.md](architecture/app-startup.md)); dispose every Session-lifetime object through the container ([architecture/dependency-injection.md](architecture/dependency-injection.md)) |
| 6. replay the pending deep link / push route ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)) | 6. `state = Unauthenticated()`; the router guard redirects |

<!-- IF:mobile.analytics -->
Step 4 details (hashed ids, `reset()`): [standards/analytics-and-consent.md](standards/analytics-and-consent.md).
<!-- /IF -->
<!-- IF:mobile.push -->
Step 5 / `deleteToken()` details: [standards/push-notifications.md](standards/push-notifications.md).
<!-- /IF -->

HARD RULE: every sign-in path (password, OAuth, 2FA, passkey, re-login) ends in `onSignedIn()` and every sign-out path (user, expiry, account deletion, credential change) goes through `logout()` — no partial hook sets.
HARD RULE: local logout always succeeds offline; the server revoke is best-effort and never gates step 3.

## Guest mode gate

- `AuthGuest` is a first-class state persisted in `StorageKeys.guestMode`; guests have no server session: no `Authorization` header, no refresh, no expiry flow.
- Gate per action, not per screen: `AuthGate.require(context, onSignedIn: action, reason: l10n.signInToSave)` opens the sign-in sheet (titled with `reason`) with `returnTo` and replays the action exactly once after `onSignedIn()`. The router guard protects only routes meaningless without an account (profile, account settings).
- Leaving guest mode = `onSignedIn()`; "Continue as guest" from a signed-in state = `logout()` then `guestMode = true`.

<!-- IF:auth.oauth -->
## OAuth providers (Google, Apple)

- Provider id token → `POST {{API_VERSION_PREFIX}}/auth/oauth/<provider>` with a SHA-256 nonce → session bundle; the server verifies the token. `409 OAUTH_LINK_REQUIRED` → offer "sign in with your existing account to link".
- Sign in with Apple is mandatory whenever any third-party login exists (Guideline 4.8) — [operations/store-compliance.md](operations/store-compliance.md). Apple returns the user's name only on the FIRST authorization: keep it in `SecureStore` until the server confirms the profile.
- Redirect: `{{URL_SCHEME}}` (lowercase) is the OAuth-callback fallback only; never host the provider page in `webview_flutter`. The server returns `isNewUser` — the client cannot tell sign-up from sign-in.
<!-- /IF -->
<!-- IF:auth.two_factor -->
## Two-factor (TOTP)

- Sign-in with 2FA returns `{requiresTotp: true, pendingToken}` (5 min) and NO tokens; `pendingToken` stays in memory only. `TwoFactorScreen` posts the code or a backup code to `/auth/2fa/verify` → `onSignedIn()`.
- OTP field: `autofillHints: [AutofillHints.oneTimeCode]`, `enableSuggestions: false`, `autocorrect: false`, numeric keyboard. A 2FA challenge during re-login routes to the full `TwoFactorScreen`, never an inline field.
<!-- /IF -->
<!-- IF:auth.biometric -->
## Biometric unlock (local_auth 3.0.2, 2026)

- Two steps: `authenticate(options: AuthenticationOptions(biometricOnly: true))` accepted only when `getAvailableBiometrics()` contains `BiometricType.strong`; on unavailability or after 5 consecutive failures, a second call with `biometricOnly: false` falls back to the device credential.
- Binding: the refresh token (or `StorageKeys.dbKey`) is stored with the biometric-protected `SecureStore` options (`AndroidOptions.biometric()` / Keychain user-presence) so success UNWRAPS the secret — a bare `bool` gate is hookable and forbidden.
- App lock: re-prompt on cold start and after 5 min in background (`lockedAt` from `AppLifecycleListener`); the privacy overlay covers content while locked ([standards/security-and-privacy.md](standards/security-and-privacy.md) owns which actions require biometric step-up).
- Enrollment change invalidates the key (`PlatformException`): clear the wrapped secret and require a full sign-in.

HARD RULE: biometric success never flips a Dart boolean as the only gate; it unwraps a Keystore/Keychain-protected secret or the flow is rejected in review.
<!-- /IF -->
<!-- IF:auth.sso -->
<!-- IF:mobile.profile=enterprise -->
Enterprise OIDC SSO (AppAuth PKCE, MFA, inactivity lock, device binding) ADDS to this doc in [standards/enterprise-auth-and-sso.md](standards/enterprise-auth-and-sso.md).
<!-- /IF -->
<!-- /IF -->
<!-- IF:auth.rbac -->
## Permissions

`Permission` (enum) and `can(Permission)` live in `lib/core/auth/permission.dart`; `Authenticated(userId, permissions: Set<Permission>)` carries the set, filled from `/auth/me`, cached in memory (prefs hydrate the cold start) and re-fetched on every `onSignedIn()` and resume. The router guard ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)) and widget visibility call `can()`; client checks are UX only — the server enforces every write.
<!-- /IF -->

## Anti-patterns

- `FlutterSecureStorage(` or `StorageKeys.refreshToken` outside `lib/core/auth/token_store.dart`.
- `JwtDecoder.decode(` / `jsonDecode(base64` of a token to decide permissions.
- `refresh()` or `TokenStore.clear()` called from a feature or view model — `SessionManager` only.
- Missing `extra['retried']` guard → infinite refresh loop on a revoked session.
- `logout()` that waits for a successful `POST /auth/logout` — offline logout fails.
- `grant_type=password` · OAuth page inside `webview_flutter` · `?token=` in any URL.
- `authenticate(` result used as the only gate · `BiometricType.weak` accepted.
- "Session expired" copy on a user-initiated logout · guest gating in the router for content screens.

See also: [standards/networking.md](standards/networking.md) · [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md) · [standards/error-handling.md](standards/error-handling.md) · [architecture/app-startup.md](architecture/app-startup.md) · [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)
<!-- IF:modules.realtime -->
· [standards/realtime.md](standards/realtime.md)
<!-- /IF -->
