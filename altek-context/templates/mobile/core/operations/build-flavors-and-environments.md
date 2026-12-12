# Build Flavors and Environments

Three flavors (`{{FLAVORS}}`), one `AppEnv`, one config mechanism: `--flavor <f>` selects the native variant
(app id, name, icon, Firebase project) and `--dart-define-from-file=config/<flavor>.json` supplies the compile-time
values Dart reads. This doc owns the flavor matrix, the `AppEnv` contract, per-flavor native wiring and the
config-file policy. Secrets policy: [standards/security-and-privacy.md](standards/security-and-privacy.md).

## 1. Flavor matrix

| Flavor | Android `applicationId` | iOS bundle id | Display name | Icon | Config | Backend | Distribution |
|---|---|---|---|---|---|---|---|
| `dev` | `{{APP_ID}}.dev` | `{{APP_ID}}.dev` | `{{APP_DISPLAY_NAME}} Dev` | `AppIcon-dev` (DEV badge) | `config/dev.json` | dev API, dev Firebase project | local `flutter run`, debug/profile only |
| `staging` | `{{APP_ID}}.staging` | `{{APP_ID}}.staging` | `{{APP_DISPLAY_NAME}} Staging` | `AppIcon-staging` (STG badge) | `config/staging.json` | staging API (prod-like data shape) | Play internal track, TestFlight internal group |
| `prod` | `{{APP_ID}}` | `{{APP_ID}}` | `{{APP_DISPLAY_NAME}}` | `AppIcon` | `config/prod.json` (gitignored) | `{{API_BASE_URL}}` | stores ([operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)) |

- All three flavors install side by side on one device; a QA phone carries `staging` and `prod` at once.
- A flavor changes WHERE the app talks and HOW it is labelled, never WHAT it does: the same `lib/` ships in
  every flavor; implementations are selected at the composition root
  ([architecture/dependency-injection.md](architecture/dependency-injection.md)).

HARD RULE: no `if (AppEnv.flavor == …)`, `kDebugMode` or `appFlavor` branch outside `lib/app/` (`bootstrap.dart`,
`app.dart`, `env/`, DI root); `features/` and `core/` receive environment differences as injected values.

## 2. `AppEnv` contract

```dart
// lib/app/env/flavor.dart
enum Flavor { dev, staging, prod; bool get isProd => this == .prod; }

// lib/app/env/app_env.dart — the ONLY file that calls `fromEnvironment`
import 'package:flutter/services.dart' show appFlavor;
import 'package:{{PACKAGE_NAME}}/app/env/flavor.dart';

final class AppEnv {
  const AppEnv({required this.flavor, required this.apiBaseUrl, required this.deepLinkHost,
      this.sentryDsn, this.pinningEnabled = true});
  final Flavor flavor; final String apiBaseUrl; final String deepLinkHost;
  final String? sentryDsn; final bool pinningEnabled;

  static AppEnv fromEnvironment() {
    const dsn = String.fromEnvironment('SENTRY_DSN');
    final env = AppEnv(
      flavor: Flavor.values.byName(const String.fromEnvironment('FLAVOR')), // throws when missing → fail fast
      apiBaseUrl: const String.fromEnvironment('API_BASE_URL'),
      deepLinkHost: const String.fromEnvironment('DEEP_LINK_HOST', defaultValue: '{{DEEP_LINK_HOST}}'),
      sentryDsn: dsn.isEmpty ? null : dsn,
      pinningEnabled: const bool.fromEnvironment('PINNING_ENABLED', defaultValue: true),
    );
    assert(appFlavor == env.flavor.name, '--flavor ${appFlavor} but FLAVOR=${env.flavor.name}');
    assert(env.apiBaseUrl.startsWith('https://'), 'API_BASE_URL must be https');
    return env;
  }
  // Conditional fields follow the same pattern: realtimeUrl (REALTIME_URL), analyticsForce (ANALYTICS_FORCE), ssoIssuer / ssoClientId (SSO_ISSUER / SSO_CLIENT_ID).
}
```

| Key in `config/<flavor>.json` | Type | Rule |
|---|---|---|
| `FLAVOR` | `dev` \| `staging` \| `prod` | equals the `--flavor` value; `bootstrap()` asserts `appFlavor == env.flavor.name` |
| `API_BASE_URL` | https URL, no trailing slash | the only base URL; `ApiClient` appends `{{API_VERSION_PREFIX}}` ([standards/networking.md](standards/networking.md)) |
| `DEEP_LINK_HOST` | host | `{{DEEP_LINK_HOST}}` in prod; per-flavor hosts need their own AASA/assetlinks ([operations/platform-config.md](operations/platform-config.md)) |
| `SENTRY_DSN` (and every conditional integration key: `REALTIME_URL`, `SSO_*`) | string, `""` = disabled | optional integrations resolve to `null`, never to a crash |
| `PINNING_ENABLED` | bool | `false` only in `dev`; the pin set itself is code, not config ([standards/security-and-privacy.md](standards/security-and-privacy.md)) |
<!-- IF:mobile.analytics -->
| `ANALYTICS_FORCE` | bool, default `false` | `AppEnv.analyticsForce`: lets a `dev`/`staging` build collect for DebugView; never set in `config/prod.json` ([standards/analytics-and-consent.md](standards/analytics-and-consent.md)) |
<!-- /IF -->
<!-- IF:auth.sso -->
<!-- IF:mobile.profile=enterprise -->
| `SSO_ISSUER` / `SSO_CLIENT_ID` | https URL / string | `AppEnv.ssoIssuer` / `AppEnv.ssoClientId`: public-client defaults that managed config may override ([standards/enterprise-auth-and-sso.md](standards/enterprise-auth-and-sso.md)) |
<!-- /IF -->
<!-- /IF -->

- `AppEnv.fromEnvironment()` runs once in `bootstrap()` and is injected through DI as an app-scoped
  singleton — [architecture/app-startup.md](architecture/app-startup.md). Every value is a compile-time constant
  baked into `libapp.so`/the IPA and recoverable with `strings`: configuration, never a secret.
- Adding a key = edit `AppEnv`, `config/example.json`, all three `config/*.json` and the CI secret for prod in
  one PR; a missing key fails the build through `Flavor.values.byName` or an `assert` in `fromEnvironment()`.

HARD RULE: `String.fromEnvironment`, `bool.fromEnvironment` and `int.fromEnvironment` appear only in
`lib/app/env/app_env.dart`; every build and run command passes `--dart-define-from-file=config/<flavor>.json`
paired with `--flavor <flavor>` for the same flavor.

HARD RULE: `config/dev.json`, `config/staging.json` and `config/example.json` are committed; `config/prod.json`
is gitignored and written by CI from a secret immediately before `flutter build`; `flutter_dotenv`, `.env` files
and `assets:` entries under `config/` are not a configuration mechanism in any flavor.

## 3. Android product flavors (`android/app/build.gradle.kts`, AGP 9.1.0 (2026-08))

```kotlin
android {
    flavorDimensions += "env"
    productFlavors {
        create("dev")     { dimension = "env"; applicationIdSuffix = ".dev";     versionNameSuffix = "-dev" }
        create("staging") { dimension = "env"; applicationIdSuffix = ".staging"; versionNameSuffix = "-stg" }
        create("prod")    { dimension = "env" }
    }
}
```

| Per-flavor artifact | Location | Rule |
|---|---|---|
| App name | `android/app/src/<flavor>/res/values/strings.xml` → `app_name` | never `resValue("string", "app_name", …)` — breaks on AGP 9.0+ (unverified); manifest uses `android:label="@string/app_name"` |
| Launcher icon | `android/app/src/<flavor>/res/mipmap-*/ic_launcher*` (adaptive) | dev/staging carry a corner badge so testers never confuse builds |
| Firebase config | `android/app/src/<flavor>/google-services.json` | one Firebase project per flavor (§5) |
| `abiFilters` | `defaultConfig` only (Flutter 3.35 default, unverified) | never inside `productFlavors` (unsupported) |
| Signing | `release` buildType reads `android/key.properties` (gitignored) | provided by CI ([operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)); debug key for `dev` |

## 4. iOS schemes and xcconfig

| Item | Value |
|---|---|
| Schemes | `dev`, `staging`, `prod` — scheme name == flavor name (Flutter requires it); shared (`xcshareddata`) |
| Build configurations | `Debug-<flavor>`, `Release-<flavor>`, `Profile-<flavor>` per flavor (9 total); plain `Debug`/`Release` removed |
| xcconfig | `ios/Flutter/<flavor>.xcconfig` holds `PRODUCT_BUNDLE_IDENTIFIER`, `APP_DISPLAY_NAME`, `ASSETCATALOG_COMPILER_APPICONSET_NAME`; included by `Debug-<flavor>.xcconfig`/`Release-<flavor>.xcconfig` after `Generated.xcconfig` |
| `Info.plist` | `CFBundleDisplayName = $(APP_DISPLAY_NAME)`, `CFBundleIdentifier = $(PRODUCT_BUNDLE_IDENTIFIER)`; no literal names or ids |
| Icons | `Assets.xcassets/AppIcon-dev`, `AppIcon-staging`, `AppIcon` |
| Firebase config | `ios/config/<flavor>/GoogleService-Info.plist` copied into the app bundle by a "Copy Firebase config" run-script phase keyed on `$(CONFIGURATION)`; never one plist for all flavors |
| Entitlements | one `Runner.entitlements`; `aps-environment` and associated domains differ per flavor only through `CODE_SIGN_ENTITLEMENTS = Runner/<flavor>.entitlements` when hosts differ |
| Capabilities | each flavor's bundle id is its own App ID in the developer portal (push, associated domains, Sign in with Apple enabled per id) |

## 5. Firebase per flavor

<!-- IF:mobile.push or mobile.analytics -->
| Rule | Value |
|---|---|
| Projects | three Firebase projects (`-dev`, `-staging`, `-prod`); dev devices never write to prod Analytics/Crashlytics data |
| Init | `Firebase.initializeApp()` with NO `options:` — the native config file of the active flavor is the source; no `firebase_options.dart` |
| Config files | `google-services.json` per Android source set (§3), `GoogleService-Info.plist` per flavor folder (§4); both contain only public client identifiers and are committed |
| Native collection flags | `firebase_analytics_collection_enabled=false` (manifest meta-data) and `FIREBASE_ANALYTICS_COLLECTION_ENABLED=NO` (plist) in every flavor; runtime enabling after consent is owned by the analytics doc |
| Crash environment | reporter `environment` = `AppEnv.flavor.name`; `release` = `{{APP_ID}}@<version>+<build>` ([standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)) |
<!-- /IF -->
<!-- IF:mobile.crash_reporter=crashlytics -->
Crashlytics uses the same per-flavor Firebase projects and config files (§3 / §4: one `google-services.json` per source set, one `GoogleService-Info.plist` per flavor, `Firebase.initializeApp()` without `options:`); reporter wiring: [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md).
<!-- /IF -->
<!-- IF:mobile.analytics -->
Consent gate and event rules: [standards/analytics-and-consent.md](standards/analytics-and-consent.md).
<!-- /IF -->
<!-- IF:mobile.push -->
APNs keys and FCM sender ids per project: [standards/push-notifications.md](standards/push-notifications.md).
<!-- /IF -->

## 6. Commands and visible environment

| Task | Command |
|---|---|
| Run dev | `flutter run --flavor dev --dart-define-from-file=config/dev.json` (`.vscode/launch.json` and `tool/run.sh <flavor>` wrap it) |
| Run staging in profile mode | `flutter run --profile --flavor staging --dart-define-from-file=config/staging.json` |
| Build (CI only for prod) | `flutter build appbundle|ipa --flavor <flavor> --dart-define-from-file=config/<flavor>.json …` — full release flags: [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) |
| Tests | no flavor: tests inject `AppEnv.test` through DI overrides, never through dart-defines |

- Non-prod builds wrap the app in a `Banner` (`app.dart` `builder`) reading `env.flavor.name.toUpperCase()`;
  Settings → About shows flavor, `version+build` and `apiBaseUrl` host in every flavor. `prod` shows no banner.
- Debug-only tooling (network inspector, feature-flag override sheet) is compiled in behind
  `env.flavor.isProd == false` in `app.dart` — never behind `kDebugMode`, so `staging` release builds keep it.

## Anti-patterns

- `String.fromEnvironment(` outside `lib/app/env/app_env.dart`; `--dart-define=API_BASE_URL=` on a command line.
- `flutter_dotenv`, `.env` under `assets:`, `config/prod.json` committed, `lib/main_dev.dart` / `main_prod.dart` entrypoints.
- `if (AppEnv.flavor == Flavor.dev)` or `if (kDebugMode)` inside `features/` or `core/`.
- `resValue("string", "app_name"`, `abiFilters` inside `productFlavors`, one `google-services.json` for all flavors.
- `CFBundleDisplayName` as a literal string, Xcode schemes not named after flavors, `firebase_options.dart` with `options:` selected at runtime.
- A `prod` build showing the flavor banner; a `staging` build pointing at `{{API_BASE_URL}}`.

See also: [architecture/app-startup.md](architecture/app-startup.md) · [architecture/dependency-injection.md](architecture/dependency-injection.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md) · [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) · [operations/platform-config.md](operations/platform-config.md) · [examples/app-bootstrap-and-router.md](examples/app-bootstrap-and-router.md)
