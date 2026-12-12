# Project Map (Planlayıcı)

> Repo root: `mobile` · package `planlayici` · app id `com.altek.planlayici` · Flutter 3.47 /
> Dart 3.13 · iOS 15+, Android 8+ (API 26) · profile **enterprise** · state **bloc** · style **cupertino-native**.
> This file records what EXISTS; where things belong is ruled by
> [architecture/project-structure.md](architecture/project-structure.md). A new folder, entry point, dependency
> or command updates this file in the same change ([development/ai-rules.md](development/ai-rules.md)).

## Repository tree

No code yet (2026-12-12): the tree below is the target layout; feature folders will be `planning`, `tasks`, `course`, `workouts`, `nutrition`, `notes`, `settings`. Corrected to reality in the scaffold task.

```text
mobile/
├── pubspec.yaml · pubspec.lock · .fvmrc · analysis_options.yaml · l10n.yaml · build.yaml
├── config/                        # dev.json · staging.json · example.json committed; prod.json gitignored, written by CI
├── lib/
│   ├── main.dart                  # the ONLY entry point: runApp(await bootstrap())
│   ├── app/
│   │   ├── app.dart               # App: MaterialApp.router, theme, locale, builder (OfflineBanner, ForceUpdateGate)
│   │   ├── bootstrap.dart         # bootstrap(): bindings, env, logging, crash reporter, stores, DI, DeviceClass, runZonedGuarded
│   │   ├── router/                # app_router.dart (one GoRouter) · routes.dart (typed routes) · guards.dart (RouteGuard) · app_shell.dart
│   │   │                          #   · observers.dart (AnalyticsRouteObserver) · external_routes.dart (ExternalRouteResolver)
│   │   ├── di/                    # (mobile.state=bloc) composition root: injection.dart + <area>_module.dart
│   │   ├── env/                   # app_env.dart (AppEnv.fromEnvironment) · flavor.dart
│   │   └── retry_policy.dart      # (mobile.state=riverpod) appRetryPolicy for the root scope
│   ├── core/                      # shared infrastructure, zero feature knowledge
│   │   ├── network/               # api_client.dart · interceptors/ · api_envelope.dart · paged_result.dart · cache_policy.dart · pinning_policy.dart
│   │   │   └── realtime/          #   (modules.realtime) realtime_client.dart · realtime_service.dart · realtime_event.dart
│   │   ├── errors/                # failure.dart (sealed, 9 leaves) · result.dart (Ok/Err) · error_mapper.dart
│   │   ├── storage/               # secure_store.dart · prefs_store.dart · storage_keys.dart · storage_exception.dart · app_database.dart
│   │   │                          #   · storage_wiper.dart · tables/ (mobile.local_db=drift)
│   │   ├── auth/                  # (auth.enabled) session_manager.dart · token_store.dart · auth_state.dart · permission.dart (auth.rbac) · sso_service.dart (auth.sso)
│   │   ├── theme/                 # app_theme.dart · app_tokens.dart · app_style.dart · style_pack.dart (the ONLY pack-edited file)
│   │   │                          #   · app_typography.dart · app_motion.dart · theme_context.dart · app_assets.dart
│   │   ├── widgets/               # App* catalog: app_scaffold, app_button, app_text_field, app_card, app_list_tile, app_sheet,
│   │   │                          #   app_dialog, app_snack_bar, app_empty_state, app_error_view, app_skeleton, app_refresh,
│   │   │                          #   app_image, app_badge, app_chip, app_segmented_control, app_progress, offline_banner, force_update_gate, widgets.dart (barrel)
│   │   ├── l10n/                  # arb/app_tr-TR.arb (+ app_<locale>.arb) · generated/ (gen-l10n output) · l10n.dart (context.l10n)
│   │   ├── analytics/             # analytics_service.dart · analytics_event.dart · consent_service.dart · collection_gate.dart · sinks/ (mobile.analytics)
│   │   ├── logging/               # app_logger.dart · redaction.dart · crash_reporter.dart
│   │   ├── platform/              # connectivity_service.dart · permission_service.dart · haptics.dart · app_lifecycle.dart · device_class.dart
│   │   │                          #   · pending_navigation.dart · device_identity.dart · pigeon/*.g.dart · deep_link_service.dart (mobile.deep_links)
│   │   │                          #   · push_service.dart, push_router.dart (mobile.push) · review_gate, feature_flags, share_links, permission_priming (mobile.profile=consumer)
│   │   │                          #   · managed_config (mobile.mdm) · device_mode (mobile.kiosk)
│   │   ├── sync/                  # (mobile.offline=offline-first, enterprise) sync_engine.dart · sync_policy.dart · attachment_uploader.dart
│   │   └── utils/                 # formatters.dart (AppFormat) · validators.dart · money.dart · window_class.dart · extensions/
│   └── features/
│       └── <feature>/             # snake_case plural noun, e.g. tasks/
│           ├── data/              # dto/<name>_dto.dart · sources/<entity>_remote_source.dart, <entity>_local_source.dart
│           │                      #   · repositories/<entity>_repository_impl.dart (the only DTO → entity mapping)
│           ├── domain/            # entities/<name>.dart · repositories/<entity>_repository.dart · usecases/<verb>_<noun>.dart
│           └── presentation/      # view models (providers/ or bloc/ per bloc) · screens/<name>_screen.dart · widgets/ · models/
├── pigeons/                       # Pigeon API definitions (<feature>.dart) → lib/core/platform/pigeon/ + native
├── assets/                        # images/ (2.0x, 3.0x) · fonts/ · textures/ · declared in pubspec.yaml
├── drift_schemas/                 # (mobile.local_db=drift) committed schema snapshots (one per schemaVersion)
├── test/                          # mirrors lib/ 1:1 · helpers/ (pump_screen.dart, a11y.dart) · fakes/ · fixtures/ · goldens/ci/
├── integration_test/              # Patrol flows · perf/*_perf_test.dart · screenshots_test.dart
├── android/                       # Kotlin DSL Gradle, product flavors, fastlane/
├── ios/                           # Runner (SwiftPM), schemes + xcconfig per flavor, PrivacyInfo.xcprivacy, fastlane/
├── tool/                          # ci.sh · run.sh <flavor> · release.sh · check_imports.dart · check_manifest.sh · check_plist.sh · coverage_gate.sh
│                                  #   · l10n_check.sh · release_links.sh · release_notes.dart (mobile.profile=consumer) · check_managed_config.dart (mobile.mdm)
├── store/metadata/<locale>/       # store listing text uploaded by CI
├── docs/                          # data-inventory.md · release/review-notes.md
└── .github/workflows/             # ci, release (or codemagic.yaml / bitrise.yml per github-actions)
```

`AnalyticsService` always exists in `lib/core/analytics/` — with a `NoopAnalyticsSink` when analytics is off — so `AnalyticsRouteObserver` and `track()` calls compile in every build. A `(key)` in a comment marks a conditional file or folder: delete the row when that key is false.

## Entry points

| Entry | Starts | Notes |
|---|---|---|
| `lib/main.dart` → `lib/app/bootstrap.dart` | bindings, `AppEnv`, logger, crash reporter, stores, DI, then `runApp(App)` | order: [architecture/app-startup.md](architecture/app-startup.md) |
| `lib/app/app.dart` | `MaterialApp.router` with `AppTheme.build()`, `AppLocalizations`, `builder` wrappers | theme: [standards/design-tokens.md](standards/design-tokens.md) |
| `lib/app/router/app_router.dart` | the single `GoRouter`: typed routes, `RouteGuard.onEnter`, `onException`, observers | [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) |
| `lib/core/platform/pending_navigation.dart` | cold-start deep links and push taps, flushed after navigation-ready | [architecture/app-startup.md](architecture/app-startup.md) |
| `android/app/src/main/kotlin/…/MainActivity.kt` · `ios/Runner/AppDelegate.swift` | native hosts (UIScene lifecycle on iOS), Pigeon host APIs | [operations/platform-config.md](operations/platform-config.md) |
| `config/<flavor>.json` | compile-time values read by `AppEnv` via `--dart-define-from-file` | [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) |

## Tech stack (locked)

Versions are the kit's 2026-10 baseline, unverified until `pubspec.lock` exists; the scaffold task pins them from the lock.

| Slot | Choice · version (date) | Owner doc |
|---|---|---|
| Flutter · Dart | Flutter 3.47 stable via `.fvmrc` (3.47.6, 2026-10) · Dart 3.13 (3.13.5, 2026-10) | [standards/coding-style.md](standards/coding-style.md) |
| Design library | `material_ui` 1.5.0 (2026-09) + `cupertino_ui` 1.1.1 (2026-09); Impeller renderer | [standards/design-tokens.md](standards/design-tokens.md) |
| State + DI | flutter_bloc 9.1.1 (2025-05) · bloc_concurrency 0.3.0 · get_it 9.3.0 (2026-09) · injectable 3.0.0 (2026-05) | [architecture/state-management.md](architecture/state-management.md) |
| Routing | go_router 18.0.2 (2026-09) · go_router_builder 4.5.0 (2026-09; go_router 18 constraint unverified) | [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) |
| HTTP | dio 5.11.1 (2026-09) · dio_smart_retry 7.0.1 (2024-11); backend `rest` | [standards/networking.md](standards/networking.md) |
| Models · codegen | freezed 4.0.2 (2026-09) · json_serializable 6.14.1 (2026-08) · build_runner 2.16.1 (2026-09) | [standards/models-and-serialization.md](standards/models-and-serialization.md) |
| Local DB | drift 2.35.1 (2026-10) + drift_flutter + sqlite3_flutter_libs (`drift`) | [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) |
| Prefs · secure storage | shared_preferences 2.5.6 (2026-10, `SharedPreferencesWithCache`) · flutter_secure_storage 11.2.0 (2026-09) | [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) |
| Images | cached_network_image 4.0 (2026) · flutter_cache_manager 3.4 (2026) | [standards/images-and-assets.md](standards/images-and-assets.md) |
| i18n | gen-l10n (SDK) · intl 0.20.3 (2026-07); primary locale `tr-TR` | [standards/i18n-and-formatting.md](standards/i18n-and-formatting.md) |
| Lints · format | very_good_analysis 11.0.0 (2026-09) + strict analyzer modes · `dart format` page width 80 | [standards/coding-style.md](standards/coding-style.md) |
| Tests | flutter_test · mocktail 1.0.5 (2026-05) · alchemist 0.14.0 (2026-04) · patrol 4.10.0 (2026-09; patrol_cli pairing unverified) | [development/testing.md](development/testing.md) |
| Crash reporter | sentry_flutter 9.30.1 (2026-09) + sentry_dart_plugin (version unverified) — `sentry` | [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md) |
| Permissions · native | permission_handler 13.0.2 (2026) · pigeon 29.0.6 (2026-10) | [standards/platform-integration.md](standards/platform-integration.md) |
| CI | `github-actions`; flavors `dev,prod`; `--dart-define-from-file=config/<flavor>.json` | [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) |
| Release tooling | fastlane + match (versions unverified) · Play App Signing · `--obfuscate --split-debug-info` · versioning `x.y.z+N` | [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) |

Flutter 3.47 (2026-08) moved the Material and Cupertino widget libraries into the `material_ui` and `cupertino_ui`
packages: every widget file imports `package:material_ui/material_ui.dart`. `package:flutter/material.dart` still
compiles on 3.47 and is scheduled for formal deprecation in the Nov 2026 stable (unverified until shipped); migrate
old code with `dart fix --apply --code=migrate_design_widgets`. This is the one place that fact is recorded.

## Platform folders

| Folder | Holds | Rules |
|---|---|---|
| `android/` | Kotlin DSL Gradle (AGP 9.1.0 · Gradle 9.3.1 · Kotlin 2.4.0 built-in, 2026-08), `minSdk 26` · `targetSdk 36`, product flavors, `network_security_config.xml`, `app_restrictions.xml` (enterprise), `fastlane/` | [operations/platform-config.md](operations/platform-config.md) |
| `ios/` | Xcode 26 / iOS 26 SDK, `IPHONEOS_DEPLOYMENT_TARGET 15.0`, SwiftPM, one scheme + xcconfig per flavor, `Runner/PrivacyInfo.xcprivacy`, entitlements (associated domains, push), `fastlane/` | [operations/platform-config.md](operations/platform-config.md) |
| `config/` | `dev.json` · `staging.json` · `example.json` committed; `prod.json` gitignored; no `.env`, no `assets:` entry | [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) |
| `tool/` | CI gates (`check_imports.dart`, `check_manifest.sh`, `check_plist.sh`, `coverage_gate.sh`, `l10n_check.sh`, `release_links.sh`), `run.sh <flavor>`, `ci.sh`, `release.sh` | [development/dev-workflow.md](development/dev-workflow.md) |

## Commands

| Purpose | Command |
|---|---|
| Run a flavor | `tool/run.sh dev` = `flutter run --flavor dev --dart-define-from-file=config/dev.json` |
| Codegen (freezed, json, state-management generator, routes, pigeon) | `dart run build_runner build --delete-conflicting-outputs`; CI adds `--only-check` |
| Localizations | `flutter gen-l10n` (output `lib/core/l10n/generated/`) |
| Static gates | `dart format --set-exit-if-changed .` · `flutter analyze --fatal-infos --fatal-warnings` · `dart run tool/check_imports.dart` |
| Tests | `flutter test --coverage` → `tool/coverage_gate.sh` · goldens `flutter test --tags golden` · Patrol `patrol test` |
| Release build | `flutter build appbundle|ipa --release --flavor prod --obfuscate --split-debug-info=build/symbols/<version> --dart-define-from-file=config/prod.json` |

Gate order and flags: [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md); PR gate: [development/dev-workflow.md](development/dev-workflow.md).

## Anti-patterns

- A fifth entry under `lib/` (`lib/utils/`, `lib/services/`, `lib/models/`, `lib/widgets/`, `lib/screens/`, `lib/shared/`).
- `import 'package:flutter/material.dart'` in new code; `Dio(` or `FlutterSecureStorage(` outside `lib/core/`.
- A `.env` file, a `flutter_dotenv` asset or a committed `config/prod.json`.
- Hand-edited `*.g.dart` / `*.freezed.dart`, or generated files missing from the commit.

See also: [architecture/project-structure.md](architecture/project-structure.md) · [architecture/app-startup.md](architecture/app-startup.md) ·
[operations/platform-config.md](operations/platform-config.md) · [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md)
