# Maintenance notes

How this context stays true to the code: which change triggers which doc, every stand-in the scaffold left
behind, and known drift between the docs and the code. Cross-package contracts live in the root
`ai-context/contracts.md` (it wins over any doc here).

HARD RULE: code changed → the affected `ai-context/` doc changes in the same task; a stand-in is removed from
the table below in the same change that replaces it.

## Sync triggers

| Change in code | Update in the same task |
|---|---|
| New folder, entry file, dependency or `tool/` script | [PROJECT_MAP.md](PROJECT_MAP.md) tree, stack table or commands |
| New syncable entity or field | drift table in `lib/core/storage/tables/` + `AppDatabase.syncTables` + `SyncRegistry` + [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md); bump `schemaVersion` with a migration |
| New enum value | root `ai-context/contracts.md` §Enums + the matching Dart enum (`wire` string) |
| New error code the client branches on | `lib/core/errors/failure.dart` `messageKey` + `app_tr.arb` + [standards/error-handling.md](standards/error-handling.md) |
| New env field | `lib/app/env/app_env.dart` + `config/*.json` + [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) |
| New stand-in | a row in the table below + a `// STAND-IN(<id>)` comment at the code site |

## Stand-ins (scaffold, 2026-12-12)

| Id | Stand-in | Code site | Real implementation |
|---|---|---|---|
| MS1 | Biometric unlock: `BiometricLock.available` is always `false`; Settings shows "Yakında" | `lib/core/auth/biometric_lock.dart` | `local_auth` behind `BiometricLock`, app-lock policy from [standards/enterprise-auth-and-sso.md](standards/enterprise-auth-and-sso.md) |
| MS2 | No `ConnectivityService` or offline banner: a network error makes the sync engine back off (2^n s, max 300 s) | `lib/core/sync/sync_engine.dart` | connectivity contract from [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md); sync on reconnect |
| MS3 | No background sync; sync runs on start, resume, after local writes (2 s debounce) and pull-to-refresh | `lib/core/sync/sync_triggers.dart` | `workmanager` / BGTaskScheduler job |
| MS4 | Conflicts (`STALE_VERSION`) are stored in `sync_conflicts` and only counted in Settings; no review screen | `lib/core/sync/sync_engine.dart` | "Needs review" list per [standards/offline-first-sync.md](standards/offline-first-sync.md) |
| MS5 | Duplicate `week` / `daily_check_in` rows from two offline devices are not merged yet | `lib/features/week/` | show the oldest by `createdAt`, offer merge (contracts.md §Syncable entities) |
| MS6 | Tabs Bugün, Hafta, Spor are placeholders reading local drift data; Daha fazla holds only sync + sign-out | `lib/features/panel/`, `week/`, `workouts/`, `settings/` | real screens per the product plan |
| MS7 | Inter / brand fonts not bundled: the pack uses platform fonts | `lib/core/theme/style_pack.dart` | add `assets/fonts/` + `fontFamily` |
| MS8 | Default Flutter launcher icons and launch screens for both flavors | `android/app/src/main/res/`, `ios/Runner/Assets.xcassets` | flavor icons via `flutter_launcher_icons` |
| MS9 | Android release builds sign with the debug key | `android/app/build.gradle.kts` | release keystore + Play App Signing ([operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)) |
| MS10 | No `drift_schemas/` snapshot or migration test (schemaVersion 1) | `lib/core/storage/app_database.dart` | `drift_dev make-migrations` before the first schema change |
| MS11 | No CI, no `tool/ci.sh`, no `tool/check_imports.dart`, no coverage gate, no goldens, no Patrol | — | [development/dev-workflow.md](development/dev-workflow.md) §3 gates |
| MS12 | Prod `API_BASE_URL` is a placeholder (`config/example.json`); deploy target is open (D2) | `config/example.json` | CI writes `config/prod.json` once D2 is decided |
| MS13 | No `.fvmrc`; Flutter 3.47.9 is installed by hand | — | add `.fvmrc` when the owner adopts FVM |
| MS14 | If a plugin forces CocoaPods, the generated `ios/Podfile` must map `Debug-dev`/`Debug-prod` → `:debug`, `Release-*` → `:release`, `Profile-*` → `:release` | `ios/Podfile` (absent; SwiftPM today) | keep SwiftPM; add the mapping only if a Podfile appears |
| MS16 | Bugün targets are constants (`TodayTargets`: 3 gym days, 140 g protein, 2400 kcal, 2.5 kg step) until settings sync (backend DR6) | `lib/features/panel/data/mappers/today_board_mapper.dart` | read `UserSettings` once `PATCH /me/settings` exists |
| MS15 | No `PendingNavigation`, deep links off (D3), no analytics module | `lib/app/router/` | [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) |

## Known drift (doc text vs code)

- Standards written before the scaffold describe some folders that do not exist yet (analytics, `pigeons/`,
  `integration_test/`); [PROJECT_MAP.md](PROJECT_MAP.md) lists what is real.
- Lint `unnecessary_type_name_in_constructor` is off in `analysis_options.yaml`: Dart 3.13 `new` constructors
  clash with freezed-generated code.

See also: [PROJECT_MAP.md](PROJECT_MAP.md) · [standards/offline-first-sync.md](standards/offline-first-sync.md) · [development/dev-workflow.md](development/dev-workflow.md)
