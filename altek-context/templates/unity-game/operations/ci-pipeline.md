# CI pipeline

How every change to {{PROJECT_NAME}} is built and checked by machines. Not here: which tests run on which
trigger ([development/testing.md](development/testing.md) §7), the version scheme
([operations/versioning-and-release.md](operations/versioning-and-release.md)) and symbol duties
([operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) §2).

## 1. Runner

| | GameCI on GitHub Actions (default) | Unity Build Automation (UBA) |
|---|---|---|
| Editor | `unityVersion: auto` reads `ProjectSettings/ProjectVersion.txt` (`{{UNITY_VERSION}}`) | LTS streams only — 6000.3, 6000.0 and 2022.3 are on its supported list; 6000.1 and 6000.2 are deprecated there |
| Steps | `game-ci/unity-builder@v4`, `game-ci/unity-test-runner@v4` | build targets configured in the Unity Cloud dashboard |
| Machines | GitHub-hosted or self-hosted, OS per target (§3) | Unity-hosted |
| Pick when | default; any editor stream | the team already works in Unity DevOps, the editor is an LTS and nobody maintains runners |

- PROJECT_MAP.md records the runner (`unity.ci`); a workflow never names an editor version.
- UBA runs its own build step: the §6 variables are UBA environment variables, the build callbacks of §3
  carry stamping and the size gate, `checks` and `device` run in a Git-host workflow, and PROJECT_MAP.md
  lists where each §7 gate runs.

## 2. Workflow and triggers

One workflow file, `.github/workflows/build.yml`, builds every player, so its `run_number` is the single
`BUILD_NUMBER` counter of [operations/versioning-and-release.md](operations/versioning-and-release.md) §2.

| Trigger | Jobs, in `needs` order | Build Profiles |
|---|---|---|
| pull request | `checks` → `test` → `build` | the lead target's `*-Dev` |
| push to `main` | `checks` → `test` → `build` | every `*-Dev` of `{{PLATFORMS}}`; a green run is the `dev` channel build |
| `schedule`, nightly on `main` | `test` → `build` → `device` | the lead target's `*-Dev` |
| tag `v[0-9]+.[0-9]+.[0-9]+-rc.[0-9]+` | `checks` → `test` → `build` → `device` → `publish` | every `*-Release` of `{{PLATFORMS}}` |

- The suites inside `test` and `device` per trigger are [development/testing.md](development/testing.md) §7;
  `device` runs on a self-hosted runner with the reference device of PROJECT_MAP.md attached.
- Pull-request runs cancel superseded runs of their ref (`concurrency` per ref); other triggers never cancel.
- `timeout-minutes` per job (kit heuristic): `checks` 10, `test` 60, `build` 120, `device` 90.

HARD RULE: a `vX.Y.Z` tag never triggers a build — promotion moves the artifacts of the candidate that
passed ([operations/versioning-and-release.md](operations/versioning-and-release.md) §4).

## 3. Build matrix

| Target | Runner OS | Note |
|---|---|---|
| Android, Linux, WebGL, Dedicated Server | Linux | GameCI image of `{{UNITY_VERSION}}` with the target's module |
| Windows | Windows | IL2CPP needs a Windows runner; a Linux runner produces only a Windows Mono player, which is a smoke build ([standards/project-settings.md](standards/project-settings.md) §3) |
| macOS, iOS | macOS | macOS IL2CPP; the iOS Xcode archive and signing |

- A matrix entry names a Build Profile (`Android-Dev`, `Windows-Release`), never the active platform
  ([standards/project-settings.md](standards/project-settings.md) §4).
- GameCI calls `buildMethod: {{ROOT_NAMESPACE}}.Editor.CiBuild.Build` with `customParameters: -ciProfile
  <profile> -ciOutput <dir>`. `CiBuild` (`Assets/_Project/Scripts/Editor/Build/CiBuild.cs`) finds exactly
  one Build Profile of that name under `Assets/Settings/`, calls `BuildPipeline.BuildPlayer` with
  `BuildPlayerWithProfileOptions` (the Unity 6 Build Profile overload; name unverified) and
  `BuildOptions.StrictMode`, and exits through `EditorApplication.Exit` with 0 only for
  `BuildResult.Succeeded`. A local batchmode build uses the same method; the callbacks `BuildInfoStamper`
  and `BuildSizeGate` run inside it.

HARD RULE: CI builds a player only through `CiBuild.Build`, from a clean checkout, with a committed Build
Profile; a build error or a non-zero exit code fails the job.

## 4. Licenses and secrets

| License or key | CI secrets (names only) | Seat |
|---|---|---|
| Personal | `UNITY_LICENSE` (contents of the `.ulf` file), `UNITY_EMAIL`, `UNITY_PASSWORD` | — |
| Pro serial | `UNITY_SERIAL`, `UNITY_EMAIL`, `UNITY_PASSWORD` | returned with `-returnlicense` at job end |
| Floating | the Unity Licensing Server URL in the builder input `unityLicensingServer` | leased per job |
| Android signing | `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASS`, `ANDROID_KEYALIAS_NAME`, `ANDROID_KEYALIAS_PASS` | `*-Release` builds only |

HARD RULE: a job that activates a serial or named-user seat returns it with `-returnlicense` in a step that
runs on success, failure and cancellation.

HARD RULE: secrets live only in the CI secret store; `pull_request_target` is forbidden, and no step prints
a secret, writes it into an artifact or hands it to a job that runs code from a fork.

## 5. Checkout and caches

- Checkout with `lfs: true` and `fetch-depth: 0` (tags feed `BUILD_VERSION`); LFS routes are
  [standards/version-control.md](standards/version-control.md).
- `Library/` is cached per target with `actions/cache` (key `Library-<target>-<hash of packages-lock.json>`,
  restore key `Library-<target>-`): GameCI reports builds > 50 % faster, and per-target caches skip reimports.
- Self-hosted runners add Unity Accelerator: `-EnableCacheServer -cacheServerEndpoint <host>:<port>`, with
  the endpoint in the CI variable `UNITY_ACCELERATOR_ENDPOINT`.
- `allowDirtyBuild: true` is forbidden; `Temp/`, `Logs/` and build output are never cached.

## 6. Build variables

The first step of every build job exports these; `BuildInfoStamper`
([operations/versioning-and-release.md](operations/versioning-and-release.md) §3) reads them.

| Variable | Value |
|---|---|
| `BUILD_VERSION` | `X.Y.Z`: the nearest `v*` tag (`git describe --tags --match 'v[0-9]*' --abbrev=0`) without `v` and `-rc.N`; `0.0.0` before the first tag |
| `BUILD_NUMBER` | `github.run_number` of `build.yml` + `BUILD_NUMBER_OFFSET` (repository variable, 0 unless the counter moved to a new CI system) |
| `GIT_SHA` | the first 7 characters of the commit SHA |
| `BUILD_FLAVOUR` | `release-candidate` on a `vX.Y.Z-rc.N` tag, `development` otherwise |

- The builder receives `versioning: Custom` with `version: <BUILD_VERSION>`, so `Application.version` stays
  `X.Y.Z`, and `androidVersionCode: <BUILD_NUMBER>` explicitly — a version-derived code repeats across
  release candidates.

## 7. Gates

A red gate fails its job; gating jobs are required status checks on `main` and never `continue-on-error`.

| Gate | Rule owner | Job | Triggers |
|---|---|---|---|
| batchmode compile: warnings as errors, analyzers | [standards/csharp-style.md](standards/csharp-style.md) | `test` | all |
| NUnit XML result, Sim coverage | [development/testing.md](development/testing.md) §4–§5 | `test`, `device` | all |
| `AssemblyGraphTests` · `DataValidationTests` · `PrefabValidationTests` · `ProjectSettingsTests` | [standards/assemblies.md](standards/assemblies.md) · [standards/scriptable-object-data.md](standards/scriptable-object-data.md) · [standards/prefab-conventions.md](standards/prefab-conventions.md) · [standards/project-settings.md](standards/project-settings.md) | `test` | all |
| native-leak and error lines in Editor and player logs | [standards/memory-and-pooling.md](standards/memory-and-pooling.md) | `test`, `device` | all |
| `.meta` integrity (`DeNA/unity-meta-check@v4`), non-LFS blob ≥ 10 MB | [standards/version-control.md](standards/version-control.md) | `checks` | pull request |
| manifest pins (`-exp.`, `-pre.`, `-preview`, registry `unity` floor) | [standards/project-settings.md](standards/project-settings.md) | `checks` | pull request, tag |
| changelog line or `no-changelog` label | [operations/versioning-and-release.md](operations/versioning-and-release.md) §6 | `checks` | pull request |
| `BuildSizeGate` | [standards/build-size-and-startup.md](standards/build-size-and-startup.md) | `build` | all |
| compiled shader variant count | [standards/rendering-urp.md](standards/rendering-urp.md) | `build` | all |
| `StartupTimer` cold-start line recorded on the reference device | [standards/build-size-and-startup.md](standards/build-size-and-startup.md) | `device` | nightly, tag |
| Project Auditor baseline · `StrippingSmokeTest` | [standards/project-settings.md](standards/project-settings.md) | `build` · `device` | tag |
| Burst compilation, forced safety checks (DOTS projects) | [architecture/ecs-decision.md](architecture/ecs-decision.md) | `test` | nightly |
| symbols uploaded | [operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) §2 | `publish` | tag |

- The log scan greps every `-logFile` output against `ci/log-fail-patterns.txt`; a pattern lands in the
  PR that adds its owning rule.

## 8. Artifacts and retention

| Artifact | Name | Retention (kit heuristic) |
|---|---|---|
| Player | `<product>-<X.Y.Z>-<build>-<target>.<ext>` ([operations/versioning-and-release.md](operations/versioning-and-release.md) §3) | pull request 7 days; `main` and nightly 14 days |
| Symbols (`*_ButDontShipItWithYourGame`, `*_DoNotShip`, `*.symbols.zip`, `*.dSYM`) | the player name + `-symbols`, never inside the player artifact | as the player |
| NUnit XML, coverage, `perf.json`, profiler captures (`*.data`, `*.pdata`); Editor and player logs | `tests-<job>`, `profile-<build>-<target>`, `logs-<job>` | 30 days |
| Build Report summary, `BuildSizeGate` output, Project Auditor report, `BuildPlayerTEP.json` (6.6) | `buildreport-<build>-<target>` | 90 days |

- `publish` copies candidate players and symbols to the long-term build archive of PROJECT_MAP.md; they stay
  while their build label is live on a channel or installable from a store — workflow artifacts expire.

## 9. Conditional jobs

<!-- IF:unity.platform.mobile -->
- Android `*-Release` builds sign with the §4 keystore secrets and produce an AAB; `build` runs the 16 KB
  alignment check of [platforms/mobile.md](platforms/mobile.md) on the universal APK, and `test` runs its
  `MobileSettingsTests`. iOS archives and signs on macOS. `publish` uploads to the Play internal test track
  and TestFlight internal testing only.
<!-- /IF -->
<!-- IF:unity.steam -->
- `publish` uploads each candidate to the password-protected `internal` Steam branch with the build label
  as its description; setting a build live stays manual ([platforms/steam.md](platforms/steam.md) §7).
<!-- /IF -->
<!-- IF:unity.dedicated_server -->
- Every push to `main` also builds the Dedicated Server profile on Linux and runs its headless smoke test
  ([multiplayer/dedicated-server-and-anticheat.md](multiplayer/dedicated-server-and-anticheat.md)).
<!-- /IF -->
<!-- IF:unity.addressables -->
- A hotfix build compares its catalog and bundle hashes with the release build it patches; `publish`
  archives the content-update state per platform as
  [standards/addressables-and-content.md](standards/addressables-and-content.md) prescribes.
<!-- /IF -->
<!-- IF:unity.ugs.remote-config or unity.ugs.cloud-save or unity.ugs.analytics or unity.ugs.leaderboards or unity.ugs.economy -->
- `ugs deploy` ([operations/live-ops.md](operations/live-ops.md)) runs with the service-account secrets of
  [multiplayer/services-ugs.md](multiplayer/services-ugs.md): the development environment on every push to
  `main`; `production` only from a manually approved `production`-environment job at promotion.
<!-- /IF -->
<!-- IF:unity.platform.console -->
- Console builds run only on runners provisioned under the platform agreement; the SDK never enters an
  image, cache or artifact readable outside them ([platforms/console-notes.md](platforms/console-notes.md)).
<!-- /IF -->

## Anti-patterns

- A literal editor version in `unityVersion:`, or `allowDirtyBuild: true` — `auto` and the committed tree.
- `SwitchActiveBuildTarget(` or a `BuildPlayerOptions` scene list in a CI script — `CiBuild.Build` with a
  Build Profile (§3).
- `continue-on-error: true` on a gating job — fix the cause; gates are required checks (§7).
- `pull_request_target`, or `echo` of a `UNITY_*` or `ANDROID_*` value — §4 HARD RULE.
- A second workflow file that builds players, or `versioning: Semantic` — one `build.yml` and the §6 values.
- `_DoNotShip` or `_ButDontShipItWithYourGame` inside a player artifact — the `-symbols` artifact (§8).
- A tag filter `v*` that also matches `vX.Y.Z` — the release-candidate pattern only (§2).

## Sources

- GameCI — Builder — https://game.ci/docs/github/builder
- GameCI — Test runner — https://game.ci/docs/github/test-runner
- GameCI — Activation — https://game.ci/docs/github/activation
- Unity Manual — Editor command line arguments — https://docs.unity3d.com/6000.0/Documentation/Manual/EditorCommandLineArguments.html
- Unity — Build Automation supported Unity versions — https://docs.unity.com/en-us/build-automation/reference/supported-unity-versions
- Unity Manual — Unity Accelerator — https://docs.unity3d.com/6000.0/Documentation/Manual/UnityAccelerator.html
- DeNA — unity-meta-check — https://github.com/DeNA/unity-meta-check

See also: [development/testing.md](development/testing.md) ·
[operations/versioning-and-release.md](operations/versioning-and-release.md) ·
[standards/project-settings.md](standards/project-settings.md) ·
[standards/build-size-and-startup.md](standards/build-size-and-startup.md)
