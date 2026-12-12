# Project Map (Planlayıcı)

> Repo root: `mobile` · package `planlayici` · app id `com.altek.planlayici` (dev: `.dev` suffix) · Flutter 3.47.9 /
> Dart 3.13.7 · iOS 15+, Android 8+ (API 26) · profile **enterprise** · state **bloc** · style **cupertino-native**.
> This file records what EXISTS (verified 2026-12-12); where things belong is ruled by
> [architecture/project-structure.md](architecture/project-structure.md). A new folder, entry point, dependency
> or command updates this file in the same change ([development/ai-rules.md](development/ai-rules.md)).
> Every deviation from the standards is tracked in [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md).

## Repository tree

```text
mobile/
├── pubspec.yaml · pubspec.lock · analysis_options.yaml · build.yaml · l10n.yaml · dart_test.yaml
├── config/                  # dev.json · example.json · dev.local.example.json committed
│                            #   dev.local.json (DEV_API_KEY) + prod.json gitignored
├── lib/
│   ├── main.dart            # main() => bootstrap()
│   ├── app/
│   │   ├── app.dart         # MaterialApp.router, light/dark AppTheme, Locale('tr'), flavor banner
│   │   ├── bootstrap.dart   # zone, env, CrashReporter, intl tr_TR, stores, DI, SyncTriggers.start, runApp
│   │   ├── env/             # app_env.dart (only fromEnvironment) · flavor.dart (dev, prod)
│   │   ├── di/              # injection.dart (+ .config.dart) · app_module.dart · router_module.dart
│   │   └── router/          # app_router.dart · routes.dart (+ .g.dart, typed) · guards.dart · app_shell.dart
│   ├── core/
│   │   ├── auth/            # session_manager(_impl) · token_store · token_refresher · session_signals
│   │   │                    #   · auth_state · session_bundle (freezed) · dev_access · biometric_lock (stand-in)
│   │   ├── errors/          # failure.dart (9 leaves) · result.dart · error_mapper.dart
│   │   ├── l10n/            # arb/app_tr.arb · generated/ · l10n.dart (context.l10n)
│   │   ├── logging/         # app_logger.dart · crash_reporter.dart (Sentry, no-op without DSN)
│   │   ├── network/         # api_client.dart (the one Dio) · api_envelope.dart · request_extras.dart
│   │   │                    #   · interceptors/ (identity_headers, auth)
│   │   ├── platform/        # build_info.dart
│   │   ├── storage/         # app_database.dart (drift) · tables/ (14 entities + outbox, sync_meta,
│   │   │                    #   sync_conflicts) · converters · secure_store · prefs_store · storage_keys
│   │   │                    #   · storage_wiper · sync_status · outbox_op · outbox_state
│   │   ├── sync/            # sync_engine · outbox_queue · sync_api + remote_sync_api · sync_registry
│   │   │                    #   · wire_serializer · sync_state · sync_triggers
│   │   ├── theme/           # app_theme · app_tokens · app_style · style_pack (brand #2E7D7A) · app_typography
│   │   │                    #   · app_motion · theme_context
│   │   ├── utils/           # id_generator (UUID v7) · date_only · formatters (AppFormat)
│   │   └── widgets/         # App* catalog + sync_badge · widgets.dart barrel
│   └── features/
│       ├── auth/            # presentation: LoginCubit, LoginScreen
│       ├── startup/         # StartupScreen (resolves the session)
│       ├── tasks/           # end to end: domain/ · data/ (local source + repository) · presentation/
│       ├── panel/ week/ workouts/   # placeholders reading local drift data (Bugün, Hafta, Spor)
│       └── settings/        # "Daha fazla": sync status, sync now, sign-out, flavor·host
├── test/                    # mirrors lib/ · fakes/ · helpers/ (test_db, pump_screen, a11y)
│                            #   · integration/sync_round_trip_test.dart (tag `integration`)
├── android/                 # Kotlin DSL, flavors dev/prod, network_security_config (dev cleartext)
├── ios/                     # SwiftPM, schemes dev/prod, Flutter/<Build>-<flavor>.xcconfig
└── tool/run.sh              # run a flavor (adds dev.local.json when present)
```

Not present yet (see [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md)): `assets/`, `drift_schemas/`,
`integration_test/`, `pigeons/`, `.github/workflows/`, `tool/ci.sh`, `tool/check_imports.dart`, the analytics
module, `ConnectivityService`, `PendingNavigation`. Feature folders still to build: `planning`, `course`,
`nutrition`, `notes`.

## Entry points

| Entry | Starts | Notes |
|---|---|---|
| `lib/main.dart` → `lib/app/bootstrap.dart` | env, crash reporter, stores, DI, sync triggers, `runApp(App)` | [architecture/app-startup.md](architecture/app-startup.md) |
| `lib/app/app.dart` | `MaterialApp.router`, `AppTheme`, `AppLocalizations` | [standards/design-tokens.md](standards/design-tokens.md) |
| `lib/app/router/app_router.dart` | the single `GoRouter`: typed routes, `RouteGuard.onEnter`, `StatefulShellRoute` with five tabs | [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) |
| `lib/core/sync/sync_triggers.dart` | sync on sign-in and app resume; repositories schedule a debounced sync after writes | [standards/offline-first-sync.md](standards/offline-first-sync.md) |
| `config/<flavor>.json` (+ `config/dev.local.json`) | compile-time values read by `AppEnv` | [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) |

## Tech stack (pinned from pubspec.lock, 2026-12-12)

| Slot | Choice · resolved version | Owner doc |
|---|---|---|
| Flutter · Dart | Flutter 3.47.9 · Dart 3.13.7 (no `.fvmrc` yet) | [standards/coding-style.md](standards/coding-style.md) |
| Design library | `material_ui` 1.13.0 · cupertino_icons 2.0.0 | [standards/design-tokens.md](standards/design-tokens.md) |
| State + DI | flutter_bloc 9.1.2 (bloc 9.2.2) · bloc_concurrency 0.3.1 · get_it 9.3.0 · injectable 3.0.0 | [architecture/state-management.md](architecture/state-management.md) |
| Routing | go_router 18.2.0 · go_router_builder 4.5.4 | [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) |
| HTTP | dio 5.11.1 (no retry package; the sync engine owns back-off) | [standards/networking.md](standards/networking.md) |
| Models · codegen | freezed 4.0.1 · freezed_annotation 3.1.0 · json_serializable 6.15.2 · json_annotation 4.12.0 · build_runner 2.16.1 · injectable_generator 3.1.3 | [standards/models-and-serialization.md](standards/models-and-serialization.md) |
| Local DB | drift 2.36.0 · drift_dev 2.36.0 · drift_flutter 0.3.1 (sqlite3 3.5.2) | [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) |
| Prefs · secure storage | shared_preferences 2.5.6 · flutter_secure_storage 11.2.0 · path_provider 2.1.6 | [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) |
| Ids · time | uuid 4.7.0 (v7 entity ids, v4 request keys) · clock 1.1.3 | [standards/offline-first-sync.md](standards/offline-first-sync.md) |
| i18n | gen-l10n (SDK) · flutter_localizations · intl 0.20.3; `Locale('tr')`, formats `tr_TR` | [standards/i18n-and-formatting.md](standards/i18n-and-formatting.md) |
| Lints · format | very_good_analysis 11.0.0 + strict modes · page width 80 | [standards/coding-style.md](standards/coding-style.md) |
| Tests | flutter_test · bloc_test 10.0.1 · mocktail 1.0.5 | [development/testing.md](development/testing.md) |
| Crash reporter | sentry_flutter 10.8.0 (no-op while `SENTRY_DSN` is empty) | [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md) |
| Android build | AGP 9.1.0 · Gradle 9.3.1 · Kotlin 2.4.0 · `minSdk 26` · target from Flutter | [operations/platform-config.md](operations/platform-config.md) |
| iOS build | Xcode 26 · `IPHONEOS_DEPLOYMENT_TARGET 15.0` · SwiftPM | [operations/platform-config.md](operations/platform-config.md) |

Flutter 3.47 moved the Material widget library into the `material_ui` package: every widget file imports
`package:material_ui/material_ui.dart`, and `App` uses `GlobalMaterialLocalizations.delegates` from it. This is the
one place that fact is recorded.

## Platform folders

| Folder | Holds | Rules |
|---|---|---|
| `android/` | `app/build.gradle.kts` with flavor dimension `env` (dev `.dev` suffix, prod); `app_name` per flavor via `resValue`; `src/main/res/xml/network_security_config.xml` (HTTPS only) overridden by `src/dev/…` (cleartext for 10.0.2.2, localhost, 127.0.0.1) | [operations/platform-config.md](operations/platform-config.md) |
| `ios/` | schemes `dev`, `prod`; build configs `Debug/Release/Profile-dev/prod` on `Flutter/<cfg>.xcconfig` (bundle id + `APP_DISPLAY_NAME` from `Flutter/dev.xcconfig` / `prod.xcconfig`); `Info.plist` `NSAllowsLocalNetworking` | [operations/platform-config.md](operations/platform-config.md) |
| `config/` | `dev.json` (`http://127.0.0.1:3000`) · `example.json` (prod template) · `dev.local.example.json`; never a `.env` | [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) |
| `tool/` | `run.sh <flavor>` only | [development/dev-workflow.md](development/dev-workflow.md) |

## Commands

| Purpose | Command |
|---|---|
| Run a flavor | `tool/run.sh dev` = `flutter run --flavor dev --dart-define-from-file=config/dev.json --dart-define-from-file=config/dev.local.json` |
| Codegen (freezed, json, drift, injectable, routes) | `dart run build_runner build` (2.16 dropped `--delete-conflicting-outputs`) |
| Localizations | `flutter gen-l10n` (also runs on `flutter pub get`; output `lib/core/l10n/generated/`) |
| Static gate | `flutter analyze` — zero issues |
| Unit + widget tests | `flutter test` (integration tests skip without `DEV_API_KEY`) |
| Round trip against a running backend | `DEV_API_KEY=… API_BASE_URL=http://127.0.0.1:3000 flutter test --tags integration` |
| Release build | `flutter build appbundle|ipa --release --flavor prod --dart-define-from-file=config/prod.json` |

Mac setup and the local backend loop: [development/dev-workflow.md](development/dev-workflow.md) §2.

## Anti-patterns

- A fifth entry under `lib/` (`lib/utils/`, `lib/services/`, `lib/models/`, `lib/widgets/`, `lib/screens/`).
- `import 'package:flutter/material.dart'` in new code; `Dio(` or `FlutterSecureStorage(` outside `lib/core/`.
- A `.env` file, a committed `config/dev.local.json` or `config/prod.json`, a `DEV_API_KEY` in any committed file.
- Hand-edited `*.g.dart` / `*.freezed.dart` / `*.config.dart`, or generated files missing from the commit.

See also: [architecture/project-structure.md](architecture/project-structure.md) · [architecture/app-startup.md](architecture/app-startup.md) ·
[operations/platform-config.md](operations/platform-config.md) · [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md)
