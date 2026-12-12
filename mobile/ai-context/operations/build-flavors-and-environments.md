# Build Flavors and Environments

Three flavors (`dev,prod`), one `AppEnv`, one config mechanism: `--flavor <f>` selects the native variant
(app id, name, icon, Firebase project) and `--dart-define-from-file=config/<flavor>.json` supplies the compile-time
values Dart reads. This doc owns the flavor matrix, the `AppEnv` contract, per-flavor native wiring and the
config-file policy. Secrets policy: [../standards/security-and-privacy.md](../standards/security-and-privacy.md).

## 1. Flavor matrix

| Flavor | Android `applicationId` | iOS bundle id | Display name | Icon | Config | Backend | Distribution |
|---|---|---|---|---|---|---|---|
| `dev` | `com.altek.planlayici.dev` | `com.altek.planlayici.dev` | `Planlayıcı Dev` | `AppIcon-dev` (DEV badge) | `config/dev.json` | dev API, dev Firebase project | local `flutter run`, debug/profile only |
| `staging` | `com.altek.planlayici.staging` | `com.altek.planlayici.staging` | `Planlayıcı Staging` | `AppIcon-staging` (STG badge) | `config/staging.json` | staging API (prod-like data shape) | Play internal track, TestFlight internal group |
| `prod` | `com.altek.planlayici` | `com.altek.planlayici` | `Planlayıcı` | `AppIcon` | `config/prod.json` (gitignored) | `http://localhost:3000/api` | stores ([ci-cd-and-release.md](ci-cd-and-release.md)) |

- All three flavors install side by side on one device; a QA phone carries `staging` and `prod` at once.
- A flavor changes WHERE the app talks and HOW it is labelled, never WHAT it does: the same `lib/` ships in
  every flavor; implementations are selected at the composition root
  ([../architecture/dependency-injection.md](../architecture/dependency-injection.md)).

HARD RULE: no `if (AppEnv.flavor == …)`, `kDebugMode` or `appFlavor` branch outside `lib/app/` (`bootstrap.dart`,
`app.dart`, `env/`, DI root); `features/` and `core/` receive environment differences as injected values.

## 2. `AppEnv` contract

```dart
// lib/app/env/flavor.dart
enum Flavor { dev, staging, prod; bool get isProd => this == .prod; }

// lib/app/env/app_env.dart — the ONLY file that calls `fromEnvironment`
import 'package:flutter/services.dart' show appFlavor;
import 'package:planlayici/app/env/flavor.dart';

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
      deepLinkHost: const String.fromEnvironment('DEEP_LINK_HOST', defaultValue: 'planlayici.example.com'),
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
| `API_BASE_URL` | https URL, no trailing slash | the only base URL; `ApiClient` appends `/v1` ([../standards/networking.md](../standards/networking.md)) |
| `DEEP_LINK_HOST` | host | `planlayici.example.com` in prod; per-flavor hosts need their own AASA/assetlinks ([platform-config.md](platform-config.md)) |
| `SENTRY_DSN` (and every conditional integration key: `REALTIME_URL`, `SSO_*`) | string, `""` = disabled | optional integrations resolve to `null`, never to a crash |
| `PINNING_ENABLED` | bool | `false` only in `dev`; the pin set itself is code, not config ([../standards/security-and-privacy.md](../standards/security-and-privacy.md)) |

- `AppEnv.fromEnvironment()` runs once in `bootstrap()` and is injected through DI as an app-scoped
  singleton — [../architecture/app-startup.md](../architecture/app-startup.md). Every value is a compile-time constant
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
| Signing | `release` buildType reads `android/key.properties` (gitignored) | provided by CI ([ci-cd-and-release.md](ci-cd-and-release.md)); debug key for `dev` |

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


## 6. Commands and visible environment

| Task | Command |
|---|---|
| Run dev | `flutter run --flavor dev --dart-define-from-file=config/dev.json` (`.vscode/launch.json` and `tool/run.sh <flavor>` wrap it) |
| Run staging in profile mode | `flutter run --profile --flavor staging --dart-define-from-file=config/staging.json` |
| Build (CI only for prod) | `flutter build appbundle|ipa --flavor <flavor> --dart-define-from-file=config/<flavor>.json …` — full release flags: [ci-cd-and-release.md](ci-cd-and-release.md) |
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
- A `prod` build showing the flavor banner; a `staging` build pointing at `http://localhost:3000/api`.

See also: [../architecture/app-startup.md](../architecture/app-startup.md) · [../architecture/dependency-injection.md](../architecture/dependency-injection.md) · [../standards/security-and-privacy.md](../standards/security-and-privacy.md) · [ci-cd-and-release.md](ci-cd-and-release.md) · [platform-config.md](platform-config.md) · [../examples/app-bootstrap-and-router.md](../examples/app-bootstrap-and-router.md)
