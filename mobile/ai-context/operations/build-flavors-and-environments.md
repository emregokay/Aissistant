# Build Flavors and Environments

Two flavors (`dev`, `prod`), one `AppEnv`, one config mechanism: `--flavor <f>` selects the native variant
(app id, name, icon) and `--dart-define-from-file=config/<flavor>.json` supplies the compile-time
values Dart reads. This doc owns the flavor matrix, the `AppEnv` contract, per-flavor native wiring and the
config-file policy. Secrets policy: [../standards/security-and-privacy.md](../standards/security-and-privacy.md).

## 1. Flavor matrix

| Flavor | Android `applicationId` | iOS bundle id | Display name | Icon | Config | Backend | Distribution |
|---|---|---|---|---|---|---|---|
| `dev` | `com.altek.planlayici.dev` | `com.altek.planlayici.dev` | `Planlayıcı Dev` | default (MS8) | `config/dev.json` + gitignored `config/dev.local.json` | local backend `http://127.0.0.1:3000` (Android emulator: `http://10.0.2.2:3000`) | local `flutter run` |
| `prod` | `com.altek.planlayici` | `com.altek.planlayici` | `Planlayıcı` | default (MS8) | `config/prod.json` (gitignored, CI) | deployed API, https only (host open: D2) | stores ([ci-cd-and-release.md](ci-cd-and-release.md)) |

- Both flavors install side by side on one device.
- A flavor changes WHERE the app talks and HOW it is labelled, never WHAT it does: the same `lib/` ships in
  every flavor; implementations are selected at the composition root
  ([../architecture/dependency-injection.md](../architecture/dependency-injection.md)).

HARD RULE: no `if (AppEnv.flavor == …)`, `kDebugMode` or `appFlavor` branch outside `lib/app/` (`bootstrap.dart`,
`app.dart`, `env/`, DI root); `features/` and `core/` receive environment differences as injected values.

## 2. `AppEnv` contract

```dart
// lib/app/env/flavor.dart
enum Flavor { dev, prod; bool get isProd => this == .prod; }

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

As built (2026-12-12): `AppEnv` reads `FLAVOR`, `API_BASE_URL`, `SENTRY_DSN`, `DEV_API_KEY`; it throws when the URL is
missing or ends with `/`, when prod is not https, or when prod carries a dev key. `DEEP_LINK_HOST` and
`PINNING_ENABLED` arrive with deep links (D3) and pinning.

| Key in `config/<flavor>.json` | Type | Rule |
|---|---|---|
| `FLAVOR` | `dev` \| `prod` | equals the `--flavor` value; `bootstrap()` asserts `appFlavor == env.flavor.name` |
| `API_BASE_URL` | URL without trailing slash and without `/api`; https in prod, `http://` allowed only in dev | the only base URL; `AppEnv.apiRoot` appends `/api/v1` (contracts.md §Transport) |
| `DEV_API_KEY` | string, dev only, ONLY in `config/dev.local.json` | sent as `X-Api-Key` while no password session exists; `AppEnv` throws if a prod build carries it |
| `DEEP_LINK_HOST` | host | `planlayici.example.com` in prod; per-flavor hosts need their own AASA/assetlinks ([platform-config.md](platform-config.md)) |
| `SENTRY_DSN` (and every conditional integration key: `REALTIME_URL`, `SSO_*`) | string, `""` = disabled | optional integrations resolve to `null`, never to a crash |
| `PINNING_ENABLED` | bool | `false` only in `dev`; the pin set itself is code, not config ([../standards/security-and-privacy.md](../standards/security-and-privacy.md)) |

- `AppEnv.fromEnvironment()` runs once in `bootstrap()` and is injected through DI as an app-scoped
  singleton — [../architecture/app-startup.md](../architecture/app-startup.md). Every value is a compile-time constant
  baked into `libapp.so`/the IPA and recoverable with `strings`: configuration, never a secret.
- Adding a key = edit `AppEnv`, `config/example.json`, `config/dev.json` and the CI secret for prod in
  one PR; a missing key fails the build through `Flavor.values.byName` or an `assert` in `fromEnvironment()`.

HARD RULE: `String.fromEnvironment`, `bool.fromEnvironment` and `int.fromEnvironment` appear only in
`lib/app/env/app_env.dart`; every build and run command passes `--dart-define-from-file=config/<flavor>.json`
paired with `--flavor <flavor>` for the same flavor; the dev flavor adds a second
`--dart-define-from-file=config/dev.local.json` (later files override earlier keys).

HARD RULE: `config/dev.json`, `config/example.json` and `config/dev.local.example.json` are committed;
`config/dev.local.json` (the dev API key) is gitignored and never committed; `config/prod.json` is gitignored and written by CI from a secret immediately before `flutter build`; `flutter_dotenv`, `.env` files
and `assets:` entries under `config/` are not a configuration mechanism in any flavor.

## 3. Android product flavors (`android/app/build.gradle.kts`, AGP 9.1.0 (2026-08))

```kotlin
android {
    flavorDimensions += "env"
    productFlavors {
        create("dev")     { dimension = "env"; applicationIdSuffix = ".dev"; versionNameSuffix = "-dev" }
        create("prod")    { dimension = "env" }
    }
}
```

| Per-flavor artifact | Location | Rule |
|---|---|---|
| App name | `android/app/src/<flavor>/res/values/strings.xml` → `app_name` | never `resValue("string", "app_name", …)` — breaks on AGP 9.0+ (unverified); manifest uses `android:label="@string/app_name"` |
| Launcher icon | `android/app/src/<flavor>/res/mipmap-*/ic_launcher*` (adaptive) | dev carries a corner badge (not yet: MS8) so testers never confuse builds |
| `abiFilters` | `defaultConfig` only (Flutter 3.35 default, unverified) | never inside `productFlavors` (unsupported) |
| Signing | `release` buildType reads `android/key.properties` (gitignored) | provided by CI ([ci-cd-and-release.md](ci-cd-and-release.md)); debug key for every build today (MS9) |

## 4. iOS schemes and xcconfig

| Item | Value |
|---|---|
| Schemes | `dev`, `prod` — scheme name == flavor name (Flutter requires it); shared (`xcshareddata`) |
| Build configurations | `Debug-<flavor>`, `Release-<flavor>`, `Profile-<flavor>` per flavor (6), next to the plain `Debug`/`Release`/`Profile` that `Runner` keeps |
| xcconfig | `ios/Flutter/<flavor>.xcconfig` holds `PRODUCT_BUNDLE_IDENTIFIER`, `APP_DISPLAY_NAME`; `ios/Flutter/<Build>-<flavor>.xcconfig` includes `<Build>.xcconfig` (→ `Generated.xcconfig`) then `<flavor>.xcconfig` |
| `Info.plist` | `CFBundleDisplayName = $(APP_DISPLAY_NAME)`, `CFBundleIdentifier = $(PRODUCT_BUNDLE_IDENTIFIER)`; no literal names or ids |
| Icons | one `Assets.xcassets/AppIcon` today (MS8) |
| Entitlements | one `Runner.entitlements`; `aps-environment` and associated domains differ per flavor only through `CODE_SIGN_ENTITLEMENTS = Runner/<flavor>.entitlements` when hosts differ |
| Capabilities | each flavor's bundle id is its own App ID in the developer portal (push and associated domains enabled per id) |

## 5. Firebase

Not used (no push, no analytics).

## 6. Commands and visible environment

| Task | Command |
|---|---|
| Run dev | `flutter run --flavor dev --dart-define-from-file=config/dev.json --dart-define-from-file=config/dev.local.json` (`tool/run.sh dev` wraps it) |
| Run dev in profile mode | the same with `--profile` |
| Build (CI only for prod) | `flutter build appbundle|ipa --flavor <flavor> --dart-define-from-file=config/<flavor>.json …` — full release flags: [ci-cd-and-release.md](ci-cd-and-release.md) |
| Tests | no flavor: tests inject `AppEnv.test` through DI overrides, never through dart-defines |

- Non-prod builds wrap the app in a `Banner` (`app.dart` `builder`) reading `env.flavor.name.toUpperCase()`;
  Settings (Daha fazla) shows flavor and `apiBaseUrl` host in every flavor. `prod` shows no banner.
- Debug-only tooling (network inspector, feature-flag override sheet) is compiled in behind
  `env.flavor.isProd == false` in `app.dart` — never behind `kDebugMode`.

## Anti-patterns

- `String.fromEnvironment(` outside `lib/app/env/app_env.dart`; `--dart-define=API_BASE_URL=` on a command line.
- `flutter_dotenv`, `.env` under `assets:`, `config/prod.json` committed, `lib/main_dev.dart` / `main_prod.dart` entrypoints.
- `if (AppEnv.flavor == Flavor.dev)` or `if (kDebugMode)` inside `features/` or `core/`.
- `resValue("string", "app_name"`, `abiFilters` inside `productFlavors`, one `google-services.json` for all flavors.
- `CFBundleDisplayName` as a literal string, Xcode schemes not named after flavors, `firebase_options.dart` with `options:` selected at runtime.
- A `prod` build showing the flavor banner, pointing at `http://…`, or carrying `DEV_API_KEY`.

See also: [../architecture/app-startup.md](../architecture/app-startup.md) · [../architecture/dependency-injection.md](../architecture/dependency-injection.md) · [../standards/security-and-privacy.md](../standards/security-and-privacy.md) · [ci-cd-and-release.md](ci-cd-and-release.md) · [platform-config.md](platform-config.md) · [../examples/app-bootstrap-and-router.md](../examples/app-bootstrap-and-router.md)
