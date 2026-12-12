# MDM and Managed Configuration

How the app reaches managed devices and how it receives configuration from the organisation's MDM/EMM: Apple Business Manager Custom Apps and managed Google Play on the outside, one Pigeon plugin for managed app config on the inside. Device posture and per-app VPN are noted here; attestation and runtime protection are owned by [standards/security-and-privacy.md](standards/security-and-privacy.md).

## 1. Distribution

| Channel | iOS | Android |
|---|---|---|
| Private to the organisation | Custom App via Apple Business Manager (Organization ID; full App Review; free only; App Store Connect → Pricing and Availability → Private) | managed Google Play private app (Play Console → Advanced settings → Managed Google Play; ≤ 1000 organisation IDs) |
| Pilots | TestFlight, assigned to the org's testers | Play internal testing track for the org's test group |
| Mixed managed / BYOD audience | Unlisted App (link-only, full review) | private app installed into the work profile |
| Not used | Apple Developer Enterprise Program (in-house signing) unless > 100 employees and no store path exists | sideloaded APKs |

- A private app can never become public: the private edition's `{{APP_ID}}` is distinct from any public edition (suffix `.internal` recommended), with its own signing key, Firebase project and deep-link host.
- Managed Play private apps are exempt from the Play target-SDK deadline; the kit still targets API 36 ([operations/platform-config.md](operations/platform-config.md)). Lanes, tracks and rollout: [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md); the MDM then assigns the app to device groups.

HARD RULE: private and public editions never share an application id, bundle id or signing key; a build whose `{{APP_ID}}` matches a public listing is never uploaded to a private channel.

## 2. Managed configuration keys

The MDM pushes a dictionary; the app reads it through ONE Pigeon plugin (§3) and validates it against ONE Dart schema (`ManagedConfig`, `lib/core/platform/managed_config.dart`). Android declares the keys in `android/app/src/main/res/xml/app_restrictions.xml` (`<meta-data android:name="android.content.APP_RESTRICTIONS">`); iOS reads `com.apple.configuration.managed` from `NSUserDefaults`; feedback goes to keyed app states (Android) and `com.apple.feedback.managed` (iOS).

| Key | Type | Default | Consumed by |
|---|---|---|---|
| `server_url` | string, https | `AppEnv.apiBaseUrl` | `ApiClient` base URL — [standards/networking.md](standards/networking.md) |
| `tenant_id` | string | — (sign-in asks) | `SsoService`, `StorageKeys.tenantId` |
| `sso_issuer` | string, https | `AppEnv.ssoIssuer` | `SsoService` discovery |
| `sso_client_id` | string | `AppEnv.ssoClientId` | `SsoService` |
| `login_hint_domain` | string | null | prefilled `@domain` on the sign-in screen |
| `feature_flags` | string, JSON object of bool | `{}` | `FeatureFlags` service |
| `log_level` | choice `error` · `warning` · `info` | `warning` | `AppLogger` floor; release never goes below `warning` — [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md) |
| `inactivity_timeout_min` | integer 1–30 | 5 | `AppLockPolicy` — [standards/enterprise-auth-and-sso.md](standards/enterprise-auth-and-sso.md) |
| `allow_screenshots` | bool | false | sensitive-route policy via `ScreenSecurityApi` |
<!-- IF:mobile.kiosk -->
| `kiosk_mode` | bool | false | `KioskService` — [standards/kiosk-and-device-modes.md](standards/kiosk-and-device-modes.md) |
<!-- /IF -->

- Unknown keys are ignored and logged once at `info`; a value failing validation falls back to its default and is reported as `config_error:<key>` through feedback.
- `server_url` and `sso_issuer` must be https and, when `tenant_id` is set, match a host in `AppEnv.allowedHosts`; otherwise the value is rejected — an MDM typo or compromise cannot point the app at an arbitrary host.

HARD RULE: managed configuration carries no secret — no client secret, API key, password or token; a restriction key named `*_secret`, `*_key`, `password` or `token` fails review.
HARD RULE: key names, types and defaults exist once, in `ManagedConfig`; `app_restrictions.xml` mirrors it and `tool/check_managed_config.dart` fails CI on any drift between the two.

## 3. The managed config plugin

```dart
// pigeons/managed_config.dart — pigeon 29.0.6 (2026-10); generated files are committed
@HostApi()
abstract class ManagedConfigHostApi {
  Map<String, Object?> read();                 // RestrictionsManager.getApplicationRestrictions() / NSUserDefaults
  void reportState(String key, String value);  // keyed app states / com.apple.feedback.managed
}

@FlutterApi()
abstract class ManagedConfigFlutterApi {
  void onChanged(Map<String, Object?> raw);    // ACTION_APPLICATION_RESTRICTIONS_CHANGED / NSUserDefaultsDidChangeNotification
}
```

```dart
// lib/core/platform/managed_config.dart
final class ManagedConfig {
  const ManagedConfig({required this.serverUrl, required this.inactivityTimeout, required this.featureFlags /* … */});
  factory ManagedConfig.fromRaw(Map<String, Object?> raw, {required AppEnv env}) => /* validate, coerce, default */ throw UnimplementedError();
  final Uri serverUrl; final Duration inactivityTimeout; final Map<String, bool> featureFlags;
}

abstract interface class ManagedConfigService {
  ValueListenable<ManagedConfig> get config;   // starts from AppEnv defaults; updated by refresh() and onChanged
  Future<void> refresh();                      // bootstrap() before ApiClient/SsoService exist, and on every onResume
}
```

- Read order: `bootstrap()` reads once before `ApiClient` and `SsoService` are built ([architecture/app-startup.md](architecture/app-startup.md)); `onResume` re-reads from the cached bundle; `onChanged` updates the listenable. A change of `server_url` or `tenant_id` while signed in runs `logout()` (tenant-switch rule).
- Within 5 s of applying a bundle the app reports `config_applied_version` (SHA-256 of the raw map) plus per-key errors through `reportState`.
- Tests inject a fake `ManagedConfigHostApi`; the dev flavor accepts `--dart-define=MANAGED_CONFIG_JSON=…` to simulate a bundle; staging and prod ignore it.

HARD RULE: Kotlin and Swift only forward the raw bundle; defaults, validation and type coercion live in `ManagedConfig.fromRaw` alone — no default values in native code and none in `app_restrictions.xml` beyond what the MDM console displays.

## 4. Precedence

| Layer | Wins over | Example |
|---|---|---|
| Managed config (validated) | everything below | `server_url` from the MDM |
| `--dart-define-from-file` → `AppEnv` | code defaults | flavor base URL — [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) |
| Code defaults in `ManagedConfig` | — | timeout 5 min |

Remote config fetched from the app's own backend after sign-in is a feature-flag source, not a managed-config replacement: it cannot configure sign-in itself.

## 5. Device posture

| Signal | Source | App response |
|---|---|---|
| MDM compliance (enrolled, encrypted, passcode) | enforced by the MDM before install; Conditional Access at the IdP | none in app — the IdP refuses non-compliant devices at sign-in |
| Root/jailbreak, hooking, debugger | `ThreatPolicy` (freerasp 8.2.4, date unverified) — [standards/security-and-privacy.md](standards/security-and-privacy.md) §6 | degrade per policy; report |
| App/device integrity | Play Integrity + App Attest, verified server-side — same doc | tiered allow / step-up / deny on the server |
| Intune app protection (MAM) | Intune App SDK through an app-owned native plugin, or MSAL for Conditional Access; Microsoft publishes no Flutter guidance (unverified); the App Wrapping Tool is LOB-only | only when the customer mandates MAM; otherwise MDM + IdP Conditional Access |

## 6. Per-app VPN and intranet

Per-app VPN is configured by the MDM, not by the app. The app's duties: `ConnectivityService.probe()` targets `{{API_BASE_URL}}/health`, so "online but intranet unreachable" is detected within 3 s and surfaced as the VPN error state ([standards/enterprise-ux-conventions.md](standards/enterprise-ux-conventions.md)); a changed `server_url` re-targets the probe; cleartext stays forbidden on intranet hosts (`network_security_config.xml`, ATS).

## 7. Testing on managed devices

| What | How |
|---|---|
| Config bundle | TestDPC or an MDM test tenant pushing `app_restrictions.xml` values; iOS needs an MDM-installed build on a supervised test device |
| Unit | `ManagedConfig.fromRaw` table test: every key × {missing, wrong type, out of range, valid} |
| Widget | sign-in screen golden with and without `login_hint_domain` |
| Release gate | `tool/check_managed_config.dart` diff of the Dart schema vs `app_restrictions.xml` |

## Anti-patterns

- `MethodChannel('…/managed_config')` or a second plugin reading restrictions beside `ManagedConfigHostApi`.
- `android:defaultValue` in `app_restrictions.xml` that differs from the `ManagedConfig` default.
- A `client_secret`, `api_key` or `password` restriction key.
- `server_url` accepted without the https + `allowedHosts` check.
- `{{APP_ID}}` shared between a managed-Play private app and a public listing.
- `com.apple.configuration.managed` read once at launch and never on resume.
- Intune App Wrapping Tool output shipped to a public store listing.

See also: [standards/enterprise-auth-and-sso.md](standards/enterprise-auth-and-sso.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md) · [standards/platform-integration.md](standards/platform-integration.md) · [operations/platform-config.md](operations/platform-config.md) · [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)
<!-- IF:mobile.kiosk -->
· [standards/kiosk-and-device-modes.md](standards/kiosk-and-device-modes.md)
<!-- /IF -->
