# Security and Privacy

The app is a public client: everything in the bundle (Dart constants, assets, `--dart-define` values) is
recoverable, every input (deep link, push payload, server JSON) is hostile, and every byte that leaves the device is
personal data until proven otherwise. This doc maps OWASP MASVS v2.1.0 (2025-01) controls to project artifacts
and owns secrets, storage classification, TLS and pinning, release hardening, runtime protection, screen and
clipboard leakage, WebView, privacy manifests, consent and PII rules.

## 1. MASVS v2.1.0 (2025-01) control map

Target profile: **L1** for every app; **L2 + R** when the app handles payments, health or regulated PII; **P**
whenever an analytics or ads SDK is present. Each row is a CI checklist item in the release gate
([operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)).

| Group | Controls | Project artifact | Level |
|---|---|---|---|
| STORAGE | 1 secure storage · 2 no leaks | `SecureStore` (§3), `Redaction` (`core/logging/redaction.dart`), `allowBackup="false"` | L1 |
| CRYPTO | 1 strong crypto · 2 key management | platform Keystore/Keychain via `SecureStore`; one maintained Dart crypto package (unverified) wrapped in `core/`; never hand-rolled primitives | L1 |
| AUTH | 1 auth · 2 local auth · 3 sessions | `SessionManager`, PKCE via system browser, biometric step-up (§7) | L1 |
| NETWORK | 1 TLS · 2 identity pinning | `ApiClient` adapter (§4), `network_security_config.xml`, ATS on | L1 (pinning L2) |
| PLATFORM | 1 IPC · 2 WebView · 3 UI leaks | deep-link/push allowlists (§8), `AppWebView` policy (§8), `FLAG_SECURE` + privacy overlay (§7) | L1 |
| CODE | 1 updates · 2 deps · 3 input · 4 build | force-update guard, dependency gates (§10), defensive parsing, release flags (§5) | L1 |
| RESILIENCE | 1 root/jailbreak · 2 tamper · 3 obfuscation · 4 anti-dynamic | `ThreatPolicy` (§6), attestation (§6), `--obfuscate` (§5) | R |
| PRIVACY | 1 minimise · 2 control · 3 transparency · 4 tracking | PII rules (§9), `ConsentService`, privacy manifest + Data safety (§9), ATT (§9) | P |

## 2. Secrets and configuration

| Item | Where | Rule |
|---|---|---|
| Base URL, flavor, public keys, feature flags, crash DSN | `config/<flavor>.json` → `--dart-define-from-file` → `AppEnv` | compile-time constants; `config/prod.json` gitignored and injected by CI ([operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md)) |
| Third-party API keys that must stay secret (maps billing, payment, AI, SMS) | server proxy/BFF | the app calls `{{API_BASE_URL}}`; the server holds the vendor key |
<!-- IF:auth.enabled -->
| Per-user credentials | issued at login, `SecureStore` only | [standards/session-and-auth.md](standards/session-and-auth.md) |
<!-- /IF -->
| Client-side vendor ids (Firebase config, OAuth client id, ads app id) | committed native config | public by design; restrict keys in the vendor console |
| Signing keys, `key.properties`, `*.jks`, `.p8`, `.p12`, match passphrase | CI encrypted secrets only | never in the repo, never `echo`ed, never available to fork PRs |

HARD RULE: no secret ships in the bundle: no `.env` or `flutter_dotenv` asset, no `*.pem`/`*.p12`/keystore under
`assets/`, no vendor secret in `--dart-define`; CI unzips the release artifact and fails when
`strings libapp.so | grep -E 'sk_live|AKIA|-----BEGIN'` returns a match.

## 3. Secure storage classification

Tiers, keys and the wipe-on-logout list: [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md). This table fixes WHAT may live in each tier.

| Data | Tier | Options |
|---|---|---|
| Access/refresh tokens, DB encryption key, device-bound ids | `SecureStore` (flutter_secure_storage 11.2.0, 2026-09) | `KeychainAccessibility.first_unlock_this_device`; default `AndroidOptions()` (RSA-OAEP + AES-GCM); never `encryptedSharedPreferences: true` |
| Bulk personal data (records, messages, documents) | `AppDatabase` with SQLCipher when the data class is personal | 32-byte random key under `StorageKeys.dbKey` |
| Flags, UI prefs, consent record, hashed user id | `PrefsStore` | never a token, never an email or phone |
| Downloaded files | `getApplicationSupportDirectory()` | encrypted when personal; `getTemporaryDirectory()` for caches only |

HARD RULE: a token, password, OTP, API session key or DB key is stored only through `SecureStore`; `PrefsStore`,
Drift columns, files and `Hive` boxes never hold one (grep gate: `prefs.*[Tt]oken`, `setString(.*token`).

## 4. TLS and pinning

```dart
// lib/core/network/pinning_policy.dart — ≥ 2 SPKI SHA-256 pins per host, remotely rotatable, with a kill-switch
final class PinningPolicy {
  const PinningPolicy({required this.enabled, required this.pinsByHost, required this.expires});
  final bool enabled;                       // remote kill-switch; fetched from a non-pinned host
  final Map<String, Set<String>> pinsByHost; // host → {current, backup} base64 SPKI SHA-256
  final DateTime expires;                   // ≤ 12 months; expired policy == pinning disabled + security event

  bool verify(X509Certificate cert, String host) {
    if (!enabled || DateTime.now().isAfter(expires)) return true;
    final pins = pinsByHost[host];
    return pins == null || pins.contains(spkiSha256Of(cert)); // spkiSha256Of: ASN.1 SubjectPublicKeyInfo digest
  }
}

// lib/core/network/api_client.dart — the ONLY place the adapter is configured
dio.httpClientAdapter = IOHttpClientAdapter(
  createHttpClient: () => HttpClient(
    context: SecurityContext(withTrustedRoots: true)..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2,
  )..badCertificateCallback = (cert, host, port) => false,
  validateCertificate: (cert, host, port) => cert != null && pinning.verify(cert, host),
);
```

| Rule | Value |
|---|---|
| Transport | https only; Android `network_security_config.xml` with `cleartextTrafficPermitted="false"` and the same pin set for native SDK traffic; iOS ATS stays on (no `NSAllowsArbitraryLoads`) |
| Pinning scope | L2/R apps pin `{{API_BASE_URL}}` host(s); L1 apps may skip pinning but keep TLS 1.2+; Dart's BoringSSL stack ignores `network_security_config.xml`, so BOTH layers ship |
| Rotation | add the next key's pin as backup ≥ 1 release before rotation; remove the old pin ≥ 1 release after; the remote policy (ETag-cached, 24 h TTL) can disable pinning for a bad deploy |
| Failure | a pin mismatch maps to `NetworkFailure` and logs one `WARNING` security event with host + pin prefix (8 chars), never the body |

HARD RULE: `badCertificateCallback` never returns `true` and `validateCertificate` is never bypassed by flavor; staging
uses a real certificate (grep gate: `badCertificateCallback.*=> true`, `=> true; // staging`).

## 5. Release hardening and symbols

| Item | Value |
|---|---|
| Build flags, symbol upload, retention | the release build command, same-job symbol upload and ≥ 2-year retention are owned by [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) §6; this doc only requires `--obfuscate` on every store artifact |
| Android | `isMinifyEnabled = true`, `isShrinkResources = true`, `android:debuggable="false"`, `android:allowBackup="false"`, `android:usesCleartextTraffic="false"`; config tables in [operations/platform-config.md](operations/platform-config.md) |
| Obfuscation limits | renames classes/functions only; enums, strings and assets stay readable; `runtimeType.toString()` and class-name keyed serializers break silently |

## 6. Runtime protection and attestation (L2/R)

Root/jailbreak, hooking, debugger, unlocked bootloader and untrusted-installer signals come from freerasp 8.2.4 (date unverified)
(date unverified) behind one `ThreatPolicy` in `core/platform/`; flutter_jailbreak_detection (unverified, unmaintained) is legacy and forbidden.

| Threat (release build) | Response | Report |
|---|---|---|
| debugger · hooking (Frida, LSPosed) · tampered signature | hide payment/credential features, force re-auth, show `AppErrorView.compact` on those routes | one security event |
| root/jailbreak · unlocked bootloader | degrade: read-only sensitive data, biometric step-up on every write | one security event |
| emulator · untrusted installer · UI automation | warn banner once per session | one security event |

HARD RULE: a detected threat degrades features through `ThreatPolicy`; the app never hard-crashes, `exit()`s or
blanks the whole UI on detection, and the security event carries device model, OS version and app version only.

Attestation: Play Integrity standard requests (Android) + App Attest (iOS), or Firebase App Check when Firebase is
already present. Verdicts are verified server-side only, bound to the request via `requestHash =
SHA-256(canonical body + user id)`, requested at login, token refresh and actions above the configured value
threshold, enforced tiered (allow / limit / step-up / deny). Unsupported devices get the BASIC tier, never a bypass.

## 7. Screen, clipboard and biometrics

| Rule | Value |
|---|---|
| Sensitive routes | route `metadata: {'sensitive': true}`; `AppScaffold` sets `FLAG_SECURE` (Android) via the Pigeon `ScreenSecurityApi` on enter and clears on exit; iOS mounts a privacy overlay on `AppLifecycleState.inactive`/`hidden` ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) |
| Scope | credential, card, balance, health and chat screens; never app-wide (blocks legitimate screenshots and screen-share accessibility) |
| Secret fields | `obscureText: true`, `enableSuggestions: false`, `autocorrect: false`, `enableInteractiveSelection: false` for OTP/password |
| Clipboard | `Clipboard.setData` of a secret schedules a clear after 60 s (`Timer` cancelled on dispose); never auto-read the clipboard |
<!-- IF:auth.enabled -->
| Biometric step-up | required before: payment or transfer confirmation, credential or MFA change, revealing stored card/health data, account deletion, and every write while `ThreatPolicy` reports root/jailbreak (§6); the unlock FLOW (strong-only two-step, secret binding, 5 min re-prompt, enrollment change) is owned by [standards/session-and-auth.md](standards/session-and-auth.md) |
<!-- /IF -->

## 8. WebView and untrusted input

```dart
// lib/core/widgets/app_web_view.dart — webview_flutter 4.14.1 (2026); the only WebViewController factory
WebViewController buildController({required Set<String> allowedHosts, bool firstParty = false}) =>
    WebViewController()
      ..setJavaScriptMode(firstParty ? JavaScriptMode.unrestricted : JavaScriptMode.disabled)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (req) => switch (Uri.tryParse(req.url)) {
          Uri(scheme: 'https', :final host) when allowedHosts.contains(host) => NavigationDecision.navigate,
          _ => NavigationDecision.prevent,
        },
      ));
```

- Never a WebView for OAuth login (RFC 8252 / RFC 9700, 2025-01); never a token in a URL or query string; every
  `JavaScriptChannel` message is schema-validated before use; external links open via `url_launcher`
  (`LaunchMode.externalApplication`, `http`/`https`/`mailto` only).
- Deep-link and push payloads are attacker-controlled: host allowlist `{{DEEP_LINK_HOST}}`, route allowlist, slug
  ≤ 200 chars, resolve to a typed route or `/not-found`, never to a dynamic URL
  ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)). Server JSON is
  untrusted in shape ([standards/models-and-serialization.md](standards/models-and-serialization.md)).

## 9. Privacy

| Obligation | Artifact | Rule |
|---|---|---|
| Apple privacy manifest | `ios/Runner/PrivacyInfo.xcprivacy` | lists collected data types + required-reason APIs: UserDefaults `CA92.1`/`54BD.1` (shared_preferences), FileTimestamp `C617.1`, SystemBootTime `35F9.1` as used; CI fails the iOS build when missing (ITMS-91053) |
| Play Data safety | owned data inventory `docs/data-inventory.md` | every type transmitted off-device, including by SDKs; updated in the same PR as the feature |
| ATT | `app_tracking_transparency` (version unverified) | only when IDFA/tracking is used, only after the first frame, only when `status == notDetermined`, after a pre-prompt explainer; no feature gating on the answer |
| Consent (GDPR/KVKK) | `ConsentService` → `PrefsStore` record `{policyVersion, timestamp, choices}` | analytics/ads SDKs initialise only after `granted`; "reject all" is one tap; opt-out stops collection immediately and drops queued events |
| Account deletion | Settings → Account → Delete (≤ 2 taps) + public web URL | in-app flow with re-auth and 2-step confirm; store policy and backend window ≤ 30 days owned by [operations/store-compliance.md](operations/store-compliance.md) |
| Retention | per data type in `docs/data-inventory.md` | local caches wiped on logout; crash/analytics retention ≤ 90 days unless legally required |

HARD RULE: PII (name, email, phone, precise location, government id, raw device identifiers) never enters logs,
crash reports, analytics parameters, URLs or push payloads; the user is identified downstream only by the salted
hash from `SessionManager.hashedUserId`, and every HTTP header built from user or device data is ASCII-sanitised.
<!-- IF:auth.enabled -->
`hashedUserId` and `isStaff` are defined once by [standards/session-and-auth.md](standards/session-and-auth.md).
<!-- /IF -->

<!-- IF:mobile.analytics -->
Event taxonomy, hashed ids and the consent gate in code: [standards/analytics-and-consent.md](standards/analytics-and-consent.md).
<!-- /IF -->

## 10. Dependency and supply-chain gates

| Gate | Rule |
|---|---|
| Lockfile | `pubspec.lock` committed; caret ranges; `any` constraints forbidden |
| Advisories | CI runs `dart pub get` and fails on any `affected by advisory` line not covered by `ignored_advisories:` with a dated justification comment (`dart pub audit` does not exist) |
| Freshness | `dart pub outdated` report attached to each release; Dependabot/Renovate weekly |
| Trust | security-relevant packages (storage, auth, crypto, network, RASP) from verified publishers or an audited fork; pub score and maintenance policy in [standards/platform-integration.md](standards/platform-integration.md) |
| SBOM | CycloneDX SBOM per release (tooling unverified); 16 KB alignment re-checked after every dependency bump |

## Anti-patterns

- `flutter_dotenv` / `assets/.env` / `rootBundle.loadString('.env')` — plaintext in the bundle.
- `String.fromEnvironment('STRIPE_SECRET'` or any vendor secret in `config/*.json`.
- `badCertificateCallback = (cert, host, port) => true` · `SecurityContext(withTrustedRoots: false)` without pins.
- `prefs.setString('access_token'` · `encryptedSharedPreferences: true` · `KeychainAccessibility.unlocked` for tokens.
- `exit(0)` / `SystemNavigator.pop()` in a threat callback · `flutter_jailbreak_detection` in `pubspec.yaml`.
- `JavaScriptMode.unrestricted` on a third-party page · `loadRequest(Uri.parse('$url?token=` · OAuth inside `WebViewWidget`.
- `FLAG_SECURE` set in `MainActivity.onCreate` for the whole app.
- `Sentry.configureScope((s) => s.setUser(SentryUser(email:` · `logEvent(parameters: {'email':`.
- `requestTrackingAuthorization()` before the first frame or on every launch.
- `pubspec.lock` in `.gitignore` · `ignored_advisories:` without a dated comment.

See also: [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) · [standards/networking.md](standards/networking.md) · [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md) · [operations/platform-config.md](operations/platform-config.md) · [operations/store-compliance.md](operations/store-compliance.md) · [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)
