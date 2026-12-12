# Dev workflow

Branches, commits, the local command loop, the PR gate, the definition of done, the review checklist and the
same-turn docs rule. Every row is enforced by a command or a reviewer, never advisory. CI stage order and release
mechanics are owned by [../operations/ci-cd-and-release.md](../operations/ci-cd-and-release.md); test content by
[testing.md](testing.md).

## 1. Branches and commits

| Item | Rule |
|---|---|
| Branch names | `feat/<feature>-<slug>` · `fix/<feature>-<slug>` · `chore/<slug>` · `release/x.y` and `hotfix/*` per [../operations/ci-cd-and-release.md](../operations/ci-cd-and-release.md) |
| Commits | Conventional Commits: `feat(tasks): add bulk archive`; scope = feature folder or `core`, `app`, `ci`, `docs` |
| Types | `feat` · `fix` · `refactor` · `perf` (carries profile numbers) · `test` · `docs` · `build` · `ci` · `chore` |
| Breaking | `!` after the type + `BREAKING CHANGE:` footer; drives the MAJOR bump ([../operations/ci-cd-and-release.md](../operations/ci-cd-and-release.md) §5) |
| Size | one PR = one feature-checklist list or one fix; > 600 changed lines (generated files excluded) is split |
| Merge | squash to `main`; the PR title becomes the commit; no direct push ([../operations/ci-cd-and-release.md](../operations/ci-cd-and-release.md) §1) |
| Language | identifiers, comments and commit messages in English ([../standards/coding-style.md](../standards/coding-style.md)) |

## 2. Local loop

| Task | Command |
|---|---|
| Run a flavor | `tool/run.sh dev` → `flutter run --flavor dev --dart-define-from-file=config/dev.json --dart-define-from-file=config/dev.local.json` ([../operations/build-flavors-and-environments.md](../operations/build-flavors-and-environments.md)) |
| Codegen (freezed, json_serializable, go_router_builder, state-management generator) | `dart run build_runner build`; watch: `dart run build_runner watch` (build_runner 2.16.1 dropped `--delete-conflicting-outputs`) |
| Codegen drift check | `dart run build_runner build --only-check` — the CI proof that committed files match ([../standards/models-and-serialization.md](../standards/models-and-serialization.md)) |
| Strings | `flutter gen-l10n` then `tool/l10n_check.sh` (untranslated, unused, literal grep) ([../standards/i18n-and-formatting.md](../standards/i18n-and-formatting.md)) |
| Format | `dart format .` (page width 80, `trailing_commas: automate`) ([../standards/coding-style.md](../standards/coding-style.md)) |
| Analyze | `flutter analyze --fatal-infos --fatal-warnings` (very_good_analysis 11.0.0, 2026-09) |
| Import ban | `dart run tool/check_imports.dart` — fails on `features/<a>` → `features/<b>`, `core/` → `features/`, any `../` import ([../architecture/architecture.md](../architecture/architecture.md)) |
| Tests | `flutter test --test-randomize-ordering-seed random`; round trip against a running backend: `DEV_API_KEY=… flutter test --tags integration`; coverage: `flutter test --coverage && tool/coverage_gate.sh coverage/lcov.info` |
| Goldens | `flutter test --tags golden`; update ONLY on the Linux CI image with `--update-goldens` ([testing.md](testing.md) §4) |
| Everything above | `tool/ci.sh` — stages 2–9 in CI order; also the `pre-push` hook |
| Device flows | `patrol test` on one Android API 36 emulator + one iOS 26 simulator (patrol 4.10.0, 2026-09) |
| Perf | `flutter drive --profile` on a physical low/mid-tier device ([../standards/performance-budgets.md](../standards/performance-budgets.md)) |

### Run on the owner's Mac (iOS simulator or Android emulator)

1. Install Flutter 3.47.9 (stable, from flutter.dev) and Xcode 26 with an iOS simulator runtime; for Android,
   Android Studio with an API 26+ emulator. Check with `flutter doctor`.
2. Start the backend from the repo root: `cd backend && docker compose -f compose.dev.yml up -d`, then
   `set -a && . ./.env && set +a && npm run dev` (Node 26; first run after a clone: `npm install`,
   `npx prisma generate`, `npm run db:deploy`, `npm run bootstrap:owner`, `npm run seed` — full list in
   `backend/ai-context/environments/dev.md`). Port 5432 taken by another project → `PG_HOST_PORT` in `.env`.
   Health: `curl http://127.0.0.1:3000/health` and `/ready` (root paths; the API is under `/api/v1`).
3. In `mobile/`: `cp config/dev.local.example.json config/dev.local.json` and paste the backend's `DEV_API_KEY`
   (the file is gitignored; with the key the dev flavor skips login, without it the login screen appears).
4. `flutter pub get`, then `open -a Simulator` and
   `flutter run --flavor dev --dart-define-from-file=config/dev.json --dart-define-from-file=config/dev.local.json`
   (same as `tool/run.sh dev`).
5. The iOS simulator reaches the Mac's `127.0.0.1` directly. The Android emulator does not: put
   `"API_BASE_URL": "http://10.0.2.2:3000"` in `config/dev.local.json` (a later file overrides `dev.json`).
   A physical device needs the Mac's LAN address and that host added to the dev network config.

## 3. PR gate

Run locally in this order before the PR is opened; CI repeats it ([../operations/ci-cd-and-release.md](../operations/ci-cd-and-release.md) §1).

| # | Gate | Passes when | Owner |
|---|---|---|---|
| 1 | `dart format --set-exit-if-changed .` | no diff | [../standards/coding-style.md](../standards/coding-style.md) |
| 2 | `flutter analyze --fatal-infos --fatal-warnings` | 0 diagnostics — a baseline of "pre-existing" issues is not accepted; new `// ignore:` carries `why:` | [../standards/coding-style.md](../standards/coding-style.md) |
| 3 | `dart run build_runner build --only-check` | no generated-file drift | [../standards/models-and-serialization.md](../standards/models-and-serialization.md) |
| 4 | `tool/l10n_check.sh` | untranslated `{}`; no unused key; string-literal grep 0 lines | [../standards/i18n-and-formatting.md](../standards/i18n-and-formatting.md) |
| 5 | `dart run tool/check_imports.dart` | 0 violations | [../architecture/architecture.md](../architecture/architecture.md) |
| 6 | owner greps | design-value grep ([../standards/design-tokens.md](../standards/design-tokens.md)), raw-widget grep ([../standards/component-system.md](../standards/component-system.md)), `Durations.`/`Curves.` grep ([../standards/motion-and-haptics.md](../standards/motion-and-haptics.md)), `Platform.is` grep ([../standards/responsive-and-adaptive.md](../standards/responsive-and-adaptive.md)), `Dio(` / `print(` greps — all 0 lines in `lib/features` and `lib/core/widgets` | each owner |
| 7 | `flutter test --coverage --test-randomize-ordering-seed random` | green; no test > 5 s; stale-race + closed-after-`await` tests present for every touched view model | [testing.md](testing.md) |
| 8 | `flutter test --tags golden` | no pixel diff (alchemist 0.14.0, 2026-04); intentional diffs show before/after in the PR | [testing.md](testing.md) |
| 9 | `tool/coverage_gate.sh` | ≥ the thresholds; never lowered | [testing.md](testing.md) §6 |
| 10 | a11y gates | `expectMeetsA11y` in every touched screen/catalog test; no `skip:` on an a11y assertion | [../standards/accessibility.md](../standards/accessibility.md) |
| 11 | perf gate (release branches) | p99 build/raster within budget on a physical device; `--analyze-size` diff within budget | [../standards/performance-budgets.md](../standards/performance-budgets.md) |
| 12 | native config (release branches) | `tool/check_manifest.sh`, `tool/check_plist.sh` pass | [../operations/platform-config.md](../operations/platform-config.md) |

HARD RULE: gates 1–10 pass locally (`tool/ci.sh`) before a PR is opened; CI is the second gate, never the first, and a gate is never muted (`continue-on-error`, `skip:`, `// ignore_for_file:` in hand-written code, lowered threshold) to turn a PR green.

HARD RULE: `tool/check_imports.dart` runs in CI on every push and fails on the first `features/<a>` → `features/<b>` or `core/` → `features/` import; a PR never adds an exception list to it.

## 4. Definition of done

- The matching list in [feature-checklist.md](feature-checklist.md) is ticked in the PR description.
- Every gate in §3 is green; a `perf` commit carries its before/after profile numbers.
- Tests cover the new behaviour per [testing.md](testing.md); generated files are regenerated.
- The docs named in §6 are updated in the same PR; a new rule propagated per [ai-rules.md](ai-rules.md) §5.
- Screens touched passed the shipping checklist of [../standards/design-craft.md](../standards/design-craft.md) §10 at text scale 2.0, light and dark.

## 5. Review checklist (reviewer)

| Look for | Reject when |
|---|---|
| Layer placement | a DTO, `ApiClient` or Drift call above `data/`; a `BuildContext` in a view model ([../architecture/architecture.md](../architecture/architecture.md)) |
| Concurrency | an `await` followed by a state write without a liveness check (`context.mounted` in widgets) ([../architecture/state-management.md](../architecture/state-management.md)) |
| Failure paths | a loading state with no terminal transition; `failure.toString()` in UI ([../standards/error-handling.md](../standards/error-handling.md)) |
| Catalog and tokens | a raw Material widget or literal design value in `features/` ([../standards/component-system.md](../standards/component-system.md), [../standards/design-tokens.md](../standards/design-tokens.md)) |
| Screen states | a swapped body for empty/error; a spinner as loading; `AppSkeleton` wrapping `AppRefresh` ([../standards/screen-anatomy-and-patterns.md](../standards/screen-anatomy-and-patterns.md)) |
| Navigation | a string path outside `app/router/`; `router.go` from a service or plugin callback ([../architecture/navigation-and-deep-links.md](../architecture/navigation-and-deep-links.md), [../architecture/app-startup.md](../architecture/app-startup.md)) |
| Security | a token outside `SecureStore`; PII in a log, event or header; a secret in `config/*.json` ([../standards/security-and-privacy.md](../standards/security-and-privacy.md)) |
| Tests | mocked repositories; wall-clock waits; `pumpAndSettle` with a shimmer; goldens from macOS ([testing.md](testing.md)) |
| Platform | a permission prompt at launch; a plugin imported by a feature; a hand-written channel > 2 methods ([../standards/platform-integration.md](../standards/platform-integration.md)) |
| Debug leftovers | `features/debug/` imported from `app/` in release; `#region debug`, `// TODO remove`, a loopback trace ([../standards/logging-and-monitoring.md](../standards/logging-and-monitoring.md)) |
| Docs | a contract changed with no doc diff; an example whose snippets no longer match its source files ([../examples/README.md](../examples/README.md)) |

## 6. Same-turn docs rule

| Change | Doc that moves in the same PR |
|---|---|
| new screen, route, feature folder | [../INDEX.md](../INDEX.md) routing row; [../PROJECT_MAP.md](../PROJECT_MAP.md) when a folder, entry point or `tool/` script is new |
| new `Failure` code, storage key, env field, permission, catalog widget | the registry in the owning standard ([ai-rules.md](ai-rules.md) §5) |
| a rule changed | owner doc → [ai-rules.md](ai-rules.md) → [feature-checklist.md](feature-checklist.md) → INDEX summary |
| a trap that cost a bug | a symptom → cause → rule entry in [pitfalls.md](pitfalls.md) linking the owner |
| an example touched by a feature change | the example re-verified against its source files ([../examples/README.md](../examples/README.md)) |
| a pinned version bumped | the version + date in the doc that cites it; `(unverified)` if the date is unknown |

HARD RULE: a PR that changes behaviour described in these docs includes the doc diff; "docs later" is a defect and the reviewer blocks on it.

## Anti-patterns

- `git commit -m "wip"`, `fix stuff`, a scope that is not a folder; a PR mixing two feature-checklist lists.
- `// ignore_for_file:` in a hand-written file; `--no-fatal-infos`; `analysis_options.yaml` excluding `lib/features/`.
- Goldens regenerated on a laptop and committed; `--update-goldens` outside the Linux CI image.
- `build_runner` output edited by hand to "fix" a diff; generated files left out of the commit.
- A `perf` commit with "should be faster" and no profile capture from a physical device.
- A gate made green by lowering a threshold, raising `redirectLimit`, or adding `skip:` to a test.

See also: [feature-checklist.md](feature-checklist.md) · [ai-rules.md](ai-rules.md) · [testing.md](testing.md) · [../operations/ci-cd-and-release.md](../operations/ci-cd-and-release.md) · [../standards/coding-style.md](../standards/coding-style.md) · [pitfalls.md](pitfalls.md)
