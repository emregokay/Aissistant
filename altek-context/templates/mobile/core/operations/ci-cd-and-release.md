# CI/CD and Release

Every push runs the same gate chain; tags `v*` build signed store artifacts from a clean runner and hand them
to fastlane. This doc owns pipeline stages, caching, provider wiring (`{{CI_PROVIDER}}`), signing, lanes,
versioning `x.y.z+N`, changelog, release build flags + symbol upload, rollout and the release checklist.
Thresholds stay with their owners (coverage: [development/testing.md](development/testing.md); perf budgets:
[standards/performance-budgets.md](standards/performance-budgets.md)).

## 1. Pipeline stages

| # | Stage | Command | Fails when | Runs on |
|---|---|---|---|---|
| 1 | setup | Flutter pinned from `pubspec.yaml` `environment.flutter`; pub cache restored | `flutter --version` minor ≠ pinned minor | every push |
| 2 | deps | `flutter pub get` | advisory line not covered by `ignored_advisories` (security doc) | every push |
| 3 | format | `dart format --set-exit-if-changed .` | any diff | every push |
| 4 | analyze | `flutter analyze --fatal-infos --fatal-warnings`, then `dart run custom_lint` when a dependency ships lints ([standards/coding-style.md](standards/coding-style.md)) | any diagnostic (very_good_analysis 11.0.0 (2026-09)) | every push |
| 5 | codegen | `dart run build_runner build --delete-conflicting-outputs && git diff --exit-code` | generated file drift | every push |
| 6 | l10n | `flutter gen-l10n` → `untranslated-messages-file` must be `{}` | untranslated key ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)) | every push |
| 7 | unit + widget | `flutter test --coverage --test-randomize-ordering-seed random --reporter expanded` | failure; any test > 5 s | every push |
| 8 | golden | `flutter test --tags golden` (alchemist CI goldens, Linux runner only) | pixel diff | every push |
| 9 | coverage gate | `tool/coverage_gate.sh coverage/lcov.info` (removes `*.g.dart`, `*.freezed.dart`, `lib/core/l10n/generated/`) | below the testing-doc thresholds | every push |
| 10 | build | `flutter build appbundle` + `flutter build ipa` with §6 flags; `--analyze-size` diff vs last tag | size budget ([standards/performance-budgets.md](standards/performance-budgets.md)); 16 KB alignment | `main`, tags |
| 11 | integration + perf | Patrol 4.10.0 (2026-09) on one API 36 emulator + one iOS 26 simulator, app uninstalled first; `flutter drive … --profile` perf test | red flow; perf p99 over budget | release branches, tags |
| 12 | distribute | fastlane lanes (§4) | upload error | tags (`internal`/TestFlight), manual promote |

HARD RULE: stages 3–9 are required status checks on `main`; a soft-fail flag, a path filter, a label
condition or `|| true` on any of them is forbidden, and no direct push to `main`.

| Rule | Value |
|---|---|
| Runners | Linux runner for 1–9 and the Android build; macOS runner with Xcode 26 (required since 2026-04-28) for `ipa` and iOS Patrol |
| Timeouts | check 25 min · Android build 40 · iOS build 60 · integration 45; never the default |
| Concurrency | PR workflow: one live run per ref (a newer push cancels the older run); release workflow: never cancelled |
| Caches | pub cache, Gradle caches, SwiftPM `ios/.build` keyed on `Package.resolved`, Pods keyed on `ios/Podfile.lock` (CocoaPods fallback only); never `build/` or `.dart_tool/` |
| Fork PRs | run 1–9 only; secrets are unavailable to forks, so build/distribute jobs are gated on protected refs |

## 2. Provider wiring

<!-- IF:mobile.ci=github-actions -->
```yaml
# .github/workflows/ci.yml — stages 1–9; release.yml adds build + distribute on tags v*
name: ci
on: { pull_request: {}, push: { branches: [main] } }
permissions: { contents: read }
jobs:
  check:
    runs-on: ubuntu-latest
    timeout-minutes: 25
    steps:
      - uses: actions/checkout@v6
      - uses: subosito/flutter-action@v2
        with: { channel: stable, flutter-version-file: pubspec.yaml, cache: true }
      - run: flutter pub get
      - run: dart format --set-exit-if-changed .
      - run: flutter analyze --fatal-infos --fatal-warnings
      - run: dart run build_runner build --delete-conflicting-outputs && git diff --exit-code
      - run: flutter gen-l10n && test "$(cat untranslated.json)" = "{}"
      - run: flutter test --coverage --test-randomize-ordering-seed random --reporter expanded
      - run: tool/coverage_gate.sh coverage/lcov.info
```
- Runners `ubuntu-latest` / `macos-latest`; setup via `subosito/flutter-action@v2` (`flutter-version-file: pubspec.yaml`,
  `cache: true`) and `gradle/actions/setup-gradle`; PR workflow `concurrency: { group: ci-${{ github.ref }}, cancel-in-progress: true }`;
  third-party actions pinned to a full commit SHA with the tag in a comment (`uses: subosito/flutter-action@<40-char-sha> # v2`).
- `release.yml`: `on: push: tags: ['v*']`, jobs `build-android` (ubuntu) and `build-ios` (macos) → `distribute`,
  environment `production` with required reviewers, no `cancel-in-progress`; `GITHUB_RUN_NUMBER` is the build number (§5).
<!-- /IF -->
<!-- IF:mobile.ci=codemagic -->
- `codemagic.yaml` at the repo root: workflow `check` (stages 1–9, `instance_type: linux_x2`) and `release`
  (`mac_mini_m2`, Xcode 26, triggered by tag pattern `v*`); `flutter:` pinned to the `pubspec.yaml` minimum.
- Signing through Codemagic code-signing identities (App Store Connect API key, Android keystore reference);
  `publishing:` sections call the same fastlane lanes as §4 so behaviour matches a local `bundle exec fastlane`.
- `BUILD_NUMBER` env var is the build number (§5); `cache: cache_paths: [$FLUTTER_ROOT/.pub-cache, $HOME/.gradle/caches]`.
<!-- /IF -->
<!-- IF:mobile.ci=bitrise -->
- `bitrise.yml` workflows `check` (Linux stack) and `release` (Xcode 26 stack, trigger map on tag `v*`); steps
  `flutter-installer` (version from `pubspec.yaml`), then `script` steps running stages 3–9 verbatim, then
  `flutter-build` with §6 flags and `fastlane` steps for §4 lanes.
- Secrets in Bitrise Secrets (not Env Vars); `BITRISE_BUILD_NUMBER` is the build number (§5); key caching via
  `restore-cache`/`save-cache` keyed on `pubspec.lock`, `android/**/*.gradle.kts`, `ios/Package.resolved`.
<!-- /IF -->
<!-- IF:mobile.ci=none -->
- Without hosted CI, `tool/ci.sh` runs stages 2–9 as a pre-push hook; `tool/release.sh <version>` runs §6 on one
  designated clean machine and uses `git rev-list --count HEAD` (monotonic on `main`) as the build number.
<!-- /IF -->

## 3. Signing and secrets

| Platform | Mechanism | Rule |
|---|---|---|
| Android | Play App Signing holds the app key; CI owns an upload keystore | keystore from `ANDROID_KEYSTORE_B64` → `android/upload.jks`, `android/key.properties` written at build time; both gitignored |
| iOS | fastlane match (version unverified), `type: appstore`, `readonly: true` in CI | certificates in a private git/S3 repo encrypted with `MATCH_PASSWORD`; App Store Connect API key (`ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`) replaces Apple ID login |
| Play API | service account JSON in `PLAY_JSON_KEY` | passed as `json_key_data`, never written to disk |
| Symbols | `SENTRY_AUTH_TOKEN` or Firebase CLI token | same job as the build (§6) |
| Config | `PROD_CONFIG_JSON` → `config/prod.json` | [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) |

HARD RULE: signing material (`*.jks`, `*.keystore`, `*.p12`, `*.mobileprovision`, `key.properties`, `*.p8`)
exists only as CI secrets and files generated inside the release job; none is committed, attached to an issue
or echoed to a log, and distribute jobs run only on protected refs.

## 4. fastlane lanes (`android/fastlane`, `ios/fastlane`, Gemfile + `bundle exec`)

| Lane | Does | Called by |
|---|---|---|
| `android internal` | `upload_to_play_store(track: 'internal', aab: …, json_key_data: ENV['PLAY_JSON_KEY'], release_status: 'completed')` | tag build |
| `android promote track:closed\|production rollout:0.05` | `upload_to_play_store(track: from, track_promote_to: to, rollout: …, skip_upload_aab: true)` | manual, §7 |
| `ios beta` | `match(type: 'appstore', readonly: true)` → `build_app(skip_build_archive: true, archive_path: '../build/ios/archive/Runner.xcarchive')` → `upload_to_testflight(skip_waiting_for_build_processing: true)` | tag build |
| `ios release` | `deliver(submit_for_review: true, automatic_release: false, phased_release: true, submission_information: { export_compliance_uses_encryption: false })` | manual, §7 |

- `flutter build` produces the artifact; fastlane only signs/exports/uploads (`skip_build_archive: true`);
  `fastlane/metadata` and screenshots are versioned beside the lanes ([operations/store-compliance.md](operations/store-compliance.md)).

## 5. Versioning and changelog

| Rule | Value |
|---|---|
| `pubspec.yaml` | `version: MAJOR.MINOR.PATCH+BUILD`; the committed `+BUILD` is `+0` and is overridden by CI |
| BUILD | CI run number (`GITHUB_RUN_NUMBER` / `BUILD_NUMBER` / `BITRISE_BUILD_NUMBER`) via `--build-number`; strictly increasing, shared by both stores |
| MAJOR | breaking change for users or backend contract (removed feature, forced re-login, minimum OS raise) |
| MINOR | new feature, new screen, new permission |
| PATCH | fixes, dependency bumps, copy changes; hotfixes on `release/x.y` branches |
| Trigger | annotated tag `vX.Y.Z` on `main` or `release/x.y`; `--build-name` = tag without `v` |
| Changelog | `CHANGELOG.md` Keep a Changelog 1.1.0; `[Unreleased]` → `## [X.Y.Z] - YYYY-MM-DD` in the release PR |
| Store notes | derived from the changelog section, user-facing only, every supported locale; field limits: [operations/store-compliance.md](operations/store-compliance.md) §2; crash reporter `release` = `{{APP_ID}}@X.Y.Z+BUILD` |

HARD RULE: the build number is the CI run number passed with `--build-number`; it is never hand-edited in
`pubspec.yaml`, `project.pbxproj` or `build.gradle.kts`, never reused, and a tag is never moved or deleted — a
defective release is followed by `vX.Y.(Z+1)`.

## 6. Release build and symbols

```bash
V=${CI_TAG#v}; B=$CI_BUILD_NUMBER   # provider variables: GITHUB_REF_NAME/GITHUB_RUN_NUMBER · CM_TAG/BUILD_NUMBER · BITRISE_GIT_TAG/BITRISE_BUILD_NUMBER
flutter build appbundle --release --flavor prod --dart-define-from-file=config/prod.json \
  --obfuscate --split-debug-info=build/symbols/android/$B --build-name=$V --build-number=$B
flutter build ipa --release --flavor prod --dart-define-from-file=config/prod.json \
  --export-options-plist=ios/ExportOptions.plist \
  --obfuscate --split-debug-info=build/symbols/ios/$B --build-name=$V --build-number=$B
```

| Step | Rule |
|---|---|
| Symbol upload | same job, right after the build, by the `{{CRASH_REPORTER}}` tool: `dart run sentry_dart_plugin` (version unverified) for Sentry, or `firebase crashlytics:symbols:upload --app=<APP_ID> build/symbols/<platform>/$B` (syntax unverified) plus the dSYM run-script phase for Crashlytics; the job fails on a non-zero exit or an empty symbols dir |
| Retention | `build/symbols/**` uploaded as a CI artifact, retained ≥ 2 years; `flutter symbolize -i trace.txt -d build/symbols/…` is the recovery path |
| 16 KB check | `flutter build apk --release --flavor prod …` then `zipalign -v -c -P 16 4 app-prod-release.apk`; a misaligned third-party `.so` fails the job (Play: new apps/updates since 2025-11-01, all updates from 2027-02-01) |
| Size | `--analyze-size` JSON diffed against the last tag; budgets in [standards/performance-budgets.md](standards/performance-budgets.md) |
| Native hardening | `isMinifyEnabled`, `isShrinkResources`, `debuggable=false` — [operations/platform-config.md](operations/platform-config.md) |

HARD RULE: every store artifact is built by the release job from a tagged commit with `--release --obfuscate
--split-debug-info --dart-define-from-file=config/prod.json --flavor prod`, and its symbols are uploaded in the
same job; an artifact built on a developer machine or without uploaded symbols is never uploaded to a store.

## 7. Rollout

| Platform | Path | Gate to advance | Halt |
|---|---|---|---|
| Android | internal → closed (QA + stakeholders) → production staged **5 % → 20 % → 50 % → 100 %** | crash-free users ≥ 99.5 % and no new P0 for 24 h at each step; Play never auto-increments — a release owner bumps it | "Halt rollout" stops new installs; fix ships as `vX.Y.(Z+1)` at 5 % |
| iOS | TestFlight internal → external group → App Store phased release (7 days, 1/2/5/10/20/50/100 %) | same crash-free gate; "Release to All Users" only after day 3 with the gate green | pause ≤ 30 cumulative days; manual App Store downloads still get the new build |

The force-update minimum version is raised only for security fixes (guard: [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)). The server half is 426 `APP_UPDATE_REQUIRED` `{ platform, minSupportedVersion, storeUrl }`, answered before any credential is read, and an unauthenticated `GET public/app-config`.

<!-- IF:mobile.code_push=shorebird -->
## Code push (Shorebird, shorebird_code_push 2.0.7 (2026-08); CLI version unverified)

| Allowed in a patch | Never in a patch |
|---|---|
| Dart-only fixes: crash fix, copy fix, logic bug, flag default | native code, plugin add/upgrade, asset or font change, Flutter version change |
| Same `version+build` as the store release it targets | a feature, flow or purpose change (store policy); a permission change |

- `shorebird release android|ios` replaces `flutter build` in the release job (same §6 flags); `shorebird patch
  --release-version X.Y.Z+B` runs from a `hotfix/*` branch after stages 3–9 pass; patches go to `staging` first.
- Every patch is also merged and shipped as the next store build; the app checks on resume and applies a patch
  on the next launch, never mid-session.

HARD RULE: a Shorebird patch changes Dart code only, targets the exact store `version+build` it was built
from with the same Flutter version, and is followed by a store release containing the same change.
<!-- /IF -->

## 8. Release checklist (release PR template)

- [ ] Stages 1–11 green on the release commit; `--analyze-size` diff within budget; 16 KB check passed.
- [ ] `CHANGELOG.md` section + store notes in every supported locale; version bumped per §5.
- [ ] Symbols uploaded and visible in the crash reporter for `X.Y.Z+B`.
- [ ] `config/prod.json` secret reviewed when a key was added; no flavor banner in the prod build.
- [ ] Store compliance re-checked: review credentials, privacy labels / Data safety, target SDK, screenshots ([operations/store-compliance.md](operations/store-compliance.md)).
- [ ] Rollout owner named; crash-free alerts live ([standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)); deep links verified on both OSes with the release-signed build ([operations/platform-config.md](operations/platform-config.md)).

## Anti-patterns

- `flutter build … --release` without `--obfuscate --split-debug-info`; `--dart-define=` on a release command line.
- `version: 1.4.2+87` edited by hand; `CURRENT_PROJECT_VERSION`/`versionCode` set in native files.
- `continue-on-error: true`, `if: always()`, `paths-ignore:` on a gate; `flutter analyze` without `--fatal-infos`.
- `flutter test` without `--test-randomize-ordering-seed`; goldens updated on macOS and committed.
- `key.properties`, `*.jks`, `*.p12`, `*.p8` in git; `echo $PLAY_JSON_KEY`; `match(readonly: false)` in CI.
- A 5 % Play rollout left for a week; iOS "Release to All Users" on day 1.
<!-- IF:mobile.code_push=shorebird -->
- `shorebird patch` that adds a plugin, changes assets or ships a feature.
<!-- /IF -->

See also: [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) · [operations/store-compliance.md](operations/store-compliance.md) · [operations/platform-config.md](operations/platform-config.md) · [development/testing.md](development/testing.md) · [development/dev-workflow.md](development/dev-workflow.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md) · [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)
