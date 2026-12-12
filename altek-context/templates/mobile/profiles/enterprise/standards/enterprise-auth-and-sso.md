# Enterprise Auth and SSO

Corporate sign-in on top of the core session contract: OIDC through the system browser, MFA delegated to the identity provider, a biometric app lock with an inactivity timeout, device binding and logout-everywhere. This doc only ADDS to [standards/session-and-auth.md](standards/session-and-auth.md) (tokens, refresh, hooks) and [standards/security-and-privacy.md](standards/security-and-privacy.md) (storage, attestation, screen protection).

## 1. OIDC sign-in via AppAuth

flutter_appauth 12.x (date unverified) wraps AppAuth-Android (Chrome Custom Tabs) and AppAuth-iOS (`ASWebAuthenticationSession`): Authorization Code + PKCE (S256) per RFC 8252 / RFC 9700, no embedded user agent. `SsoService` in `lib/core/auth/sso_service.dart` is the only caller.

| Input | Source | Notes |
|---|---|---|
| `issuer` / discovery URL | `AppEnv.ssoIssuer`, overridden by managed config `sso_issuer` | `/.well-known/openid-configuration`; https only |
| `clientId` | `AppEnv.ssoClientId` / managed config `sso_client_id` | public client — no client secret exists anywhere in the app |
| `redirectUrl` | `{{URL_SCHEME}}:/oauthredirect` | scheme lowercase and app-unique, registered in both manifests ([operations/platform-config.md](operations/platform-config.md)) |
| `scopes` | `openid profile email offline_access` + the API audience scope | `offline_access` only when the IdP issues rotating refresh tokens |
| `additionalParameters` | `{'tenant': tenantId}`, `acr_values` for MFA (§2) | never PII beyond `loginHint` |

```dart
// lib/core/auth/sso_service.dart
sealed class SsoOutcome { const SsoOutcome(); }
final class SsoSignedIn extends SsoOutcome { const SsoSignedIn(this.bundle); final SessionBundle bundle; }
final class SsoCancelled extends SsoOutcome { const SsoCancelled(); }
final class SsoFailed extends SsoOutcome { const SsoFailed(this.failure); final Failure failure; }

final _log = AppLogger('SsoService');

final class SsoService {
  SsoService(this._appAuth, this._config);
  final FlutterAppAuth _appAuth;
  final SsoConfig _config; // issuer, clientId, tenantId: AppEnv merged with managed config

  Future<SsoOutcome> signIn({String? loginHint, bool ephemeral = false}) async {
    try {
      final res = await _appAuth.authorizeAndExchangeCode(AuthorizationTokenRequest(
        _config.clientId, '{{URL_SCHEME}}:/oauthredirect',
        discoveryUrl: '${_config.issuer}/.well-known/openid-configuration',
        scopes: const ['openid', 'profile', 'email', 'offline_access'],
        loginHint: loginHint,
        preferEphemeralSession: ephemeral, // shared devices; iOS/macOS only, Android has no equivalent
      ));
      return SsoSignedIn(SessionBundle.fromAppAuth(res)); // → SessionManager.onSignedIn(bundle)
    } on FlutterAppAuthUserCancelledException {
      return const SsoCancelled();
    } on FlutterAppAuthPlatformException catch (e, s) {
      _log.warn('sso failed code=${e.code}', e, s);         // the code goes to the log, never into the Failure
      return const SsoFailed(UnauthorizedFailure());
    }
  }
}
```

- `SsoSignedIn.bundle` feeds `onSignedIn(bundle)` unchanged; refresh runs through the core single-flight path but calls `_appAuth.token(TokenRequest(..., refreshToken: ...))` instead of the app refresh endpoint.
- `SsoCancelled` is not an error surface: the user is back on the sign-in screen with no snackbar and no log above `info`.
- `logout()` step 2 also calls the IdP `end_session_endpoint` (`_appAuth.endSession(...)`, 5 s, best-effort) so the browser SSO cookie dies with the app session.

HARD RULE: SSO opens in the system browser through `FlutterAppAuth`; `webview_flutter`, `flutter_inappwebview` or any `WebViewController` loading an authorization URL is forbidden (`grep -rn "authorize\|/oauth2/" lib/ --include=*.dart` hits only `lib/core/auth/`).
HARD RULE: no `clientSecret:` argument, client secret constant or `grant_type=password` request exists in the app; the IdP registration is a public client with PKCE.

## 2. MFA and step-up

MFA is enforced by the identity provider and verified by the app; it is never re-implemented client-side.

| Need | Request | Verify |
|---|---|---|
| MFA at sign-in | tenant `acr_values` in `additionalParameters` | ID token `amr` contains `mfa` (or `acr` equals the requested value); otherwise the bundle is rejected and the screen shows `auth_mfa_required` |
| Step-up for a high-value action | `authorizeAndExchangeCode` again with `promptValues: ['login']`, `additionalParameters: {'max_age': '300'}` | `auth_time` ≤ 300 s old; the action is sent with the new access token |
| Device-local step-up | `AppLockService.confirm()` (§3) | for the actions listed in [standards/security-and-privacy.md](standards/security-and-privacy.md) §7 — in addition to, never instead of, IdP step-up when the tenant policy demands it |

<!-- IF:auth.two_factor -->
The core TOTP flow stays only for break-glass local accounts (no SSO); SSO tenants disable it in `/auth/me` capabilities.
<!-- /IF -->

HARD RULE: when the tenant policy requires MFA, `SsoService` checks `amr`/`acr` on every sign-in; a bundle without the expected claim never reaches `onSignedIn()`.

## 3. Biometric app lock and inactivity timeout

`AppLockService` (`lib/core/auth/app_lock_service.dart`) puts a device-local lock in front of an authenticated session. Unlock mechanics (strong biometrics only, PIN fallback, key unwrapping, enrollment change) are core; this section owns WHEN the lock engages.

| State | Enters when | Leaves when |
|---|---|---|
| `unlocked` | successful unlock or sign-in | background (`hidden`/`paused`) longer than `AppLockPolicy.timeout`, or foreground without a pointer event for the same duration, or user taps "Lock" → `locked` |
| `locked` | timeout elapsed (default 5 min; managed config `inactivity_timeout_min` 1–30), every cold start with a stored session | local_auth 3.0.2 (2026) success → `unlocked`; 5 failures → device credential; cancel → stays `locked` |
| `expired` | the refresh token is rejected while locked | `logout()` → sign-in; drafts survive, caches do not |

- `AppLockGate` wraps the router in `app.dart` `builder:`; while `locked` it renders `LockScreen` above everything and the privacy overlay hides content. The foreground inactivity timer is a `Listener` in `AppLockGate` counting pointer events.
- A locked app keeps syncing and receiving pushes; notification content with PII is not rendered while locked.
- No enrolled biometrics or an enrollment change → `LockScreen` offers "Sign in again" (full `logout()` + SSO), never a bypass.
<!-- IF:mobile.kiosk -->
- Shared and kiosk devices use shorter timeouts from [standards/kiosk-and-device-modes.md](standards/kiosk-and-device-modes.md).
<!-- /IF -->

HARD RULE: `AppLockGate` in `lib/app/app.dart` is the single lock surface; an `authenticate(` call outside `lib/core/auth/` and a literal `Duration(minutes: 5)` for the timeout in a feature are both forbidden — the value comes from `AppLockPolicy`.

## 4. Token and session policy

Owned by core; the enterprise profile pins the IdP defaults and adds tenant scoping.

| Item | Default | Owner |
|---|---|---|
| Access token lifetime | ≤ 15 min (`{{JWT_ACCESS_TTL}}`), proactive refresh 30 s before expiry | IdP policy · [standards/session-and-auth.md](standards/session-and-auth.md) |
| Refresh token | rotating; ≤ 30 d absolute, ≤ 14 d idle (`{{JWT_REFRESH_TTL}}`); reuse revokes the family | IdP |
| Storage | `TokenStore` → `SecureStore` with `first_unlock_this_device` | core |
| Tenant | `StorageKeys.tenantId` (this profile adds it to `prefs` + `userScoped`) saved at sign-in; every `AppDatabase.userTables` row carries `tenantId` | this doc |
| Claims | `/auth/me` → permissions in memory, prefs hydrate cold start | [standards/role-based-ui.md](standards/role-based-ui.md) |

HARD RULE: a session bundle whose `tenantId` differs from `StorageKeys.tenantId` runs `logout()` (full wipe) before `onSignedIn()`; rows of two tenants never share one database.

## 5. Device binding

| Mechanism | Client | Server |
|---|---|---|
| Device identity | `StorageKeys.deviceId` (UUID v4, created once, survives logout, cleared by the fresh-install guard) sent as `X-Device-Id` — [standards/networking.md](standards/networking.md) | device registry per user: id, model, OS, app version, first/last seen |
| Attestation at sign-in | Play Integrity standard request / App Attest assertion, `requestHash = SHA-256(authorizationCode + deviceId)` — [standards/security-and-privacy.md](standards/security-and-privacy.md) §6 | verifies and stores the tier with the session |
| Session ↔ device | the refresh token is bound to `deviceId` server-side | a refresh from another device id is a reuse event: revoke family, security event |
| Posture change | `ThreatPolicy` root/hook detection → step-up or read-only | tier downgrade on next refresh |

HARD RULE: device binding is enforced by the server on refresh and on every write; `X-Device-Id` is an identifier, never an authorization input.

## 6. Logout everywhere and remote sign-out

| Trigger | Client | Result |
|---|---|---|
| "Sign out of all devices" (Settings → Security) | `DELETE {{API_VERSION_PREFIX}}/sessions` (5 s), then `logout()` | every refresh family revoked; other devices hit `RefreshRejected` on their next refresh → core session-expired UX |
| Admin revokes the user or tenant | — | same; with push enabled a silent `{type: 'session_revoked'}` message runs `logout()` immediately |
| MDM selective wipe | OS deletes app data | next start has no `StorageKeys.installed` → fresh-install guard |
| Password or MFA change at the IdP | — | IdP revokes refresh tokens → `RefreshRejected` → SSO re-login |

- The screen lists the device registry (model · last seen · "this device") and the confirmation names the device count.
- Offline: the local logout still completes (core rule); the screen says "Other devices sign out when you're back online" and the revoke is retried once on `onlineRestored`.

## Anti-patterns

- `import 'package:webview_flutter/…'` or `WebViewController(` anywhere under `lib/core/auth/` or a sign-in screen.
- `clientSecret:` in a `TokenRequest`; `grant_type=password`; a `/token` POST hand-written with dio.
- `LocalAuthentication().authenticate(` in a feature; `Duration(minutes: 5)` as a lock timeout literal.
- An SSO bundle accepted without the `amr`/`acr` check when the tenant mandates MFA.
- `preferEphemeralSession: false` on a shared device; a refresh token persisted in kiosk mode.
- Trusting `X-Device-Id` or a client-parsed Play Integrity verdict.
- `StorageKeys.tenantId` overwritten without `logout()`.

See also: [standards/session-and-auth.md](standards/session-and-auth.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md) · [standards/role-based-ui.md](standards/role-based-ui.md) · [architecture/app-startup.md](architecture/app-startup.md)
<!-- IF:mobile.mdm -->
· [standards/mdm-and-managed-config.md](standards/mdm-and-managed-config.md)
<!-- /IF -->
