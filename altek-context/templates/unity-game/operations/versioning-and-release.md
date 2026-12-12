# Versioning and release

Version numbers, build codes, the build label, channels and promotion, release inputs, the changelog and
hotfixes. CI mechanics are [operations/ci-pipeline.md](operations/ci-pipeline.md); daily branch and merge
conventions are [standards/version-control.md](standards/version-control.md).

## 1. Version number and build flavours

The version is `MAJOR.MINOR.PATCH` per SemVer 2.0.0. Build metadata (`+…`) never affects precedence, and
neither a pre-release suffix nor build metadata ever appears in a store version field.

| Part | Bumps when | Checked by |
|---|---|---|
| MAJOR | 1.0.0 at launch; later only by owner decision (a new product generation) | changelog entry |
| MINOR | new content or features, a save `schemaVersion` bump, a network protocol change, a new analytics event | release diff review |
| PATCH | fixes only | the diff changes no save schema, protocol, content catalog or analytics catalog |

| Flavour | Built from | `bundleVersion` | Build label | Reaches |
|---|---|---|---|---|
| Development | every merge to `main` | core of the nearest `v*` tag | `<core>-dev+<build>.<sha7>` | `dev` only |
| Release candidate | annotated tag `vX.Y.Z-rc.N` | `X.Y.Z` | `X.Y.Z+<build>.<sha7>` | `internal` → `beta` → `production` |

- The candidate promoted to `production` also gets the tag `vX.Y.Z` on the same commit. Release tags are never
  moved or deleted; a broken candidate is superseded by `-rc.N+1`.
- CI derives the version from the tag ([operations/ci-pipeline.md](operations/ci-pipeline.md)); editing the
  version fields of `ProjectSettings.asset` by hand is never a release step.

## 2. Build codes

HARD RULE: every platform build code comes from one CI counter, `BUILD_NUMBER`, that only increases and is
never reset — never from a date, a commit count or version parts, which repeat across candidates or branches.

| Field | Value |
|---|---|
| `PlayerSettings.bundleVersion` (= `Application.version`) | `MAJOR.MINOR.PATCH` only — iOS accepts three period-separated integers |
| `PlayerSettings.Android.bundleVersionCode` | `BUILD_NUMBER` (Google Play maximum 2,100,000,000) |
| `PlayerSettings.iOS.buildNumber` (`CFBundleVersion`) | `BUILD_NUMBER` |
| `BuildInfoConfig` build number | `BUILD_NUMBER` — identical on every target built by one pipeline run |

- The builder receives `BUILD_NUMBER` as its explicit Android version code: a code derived from the version
  repeats across candidates of one version, and the store rejects the second upload.

## 3. Build label and BuildInfoConfig

- Label: `MAJOR.MINOR.PATCH[-dev]+<build>.<sha7>`, e.g. `1.4.2+5821.a1b2c3d`; an unstamped local build reads
  `0.0.0-dev+0.local`.
- The label shows in the main-menu corner and in Settings → About, is attached to every in-game bug report, is
  the crash reporter's release ([operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md)
  §2) and names every artifact: `<product>-<X.Y.Z>-<build>-<target>.<ext>`.
- `Current_BuildInfoConfig.asset` (`Assets/_Project/Data/Build/`) is committed with the defaults below; the
  `BuildInfoStamper` preprocess callback stamps it at build start in the CI workspace; CI never commits it.

```csharp
using UnityEngine;

namespace {{ROOT_NAMESPACE}}.Data
{
    [CreateAssetMenu(menuName = "{{ROOT_NAMESPACE}}/Data/BuildInfoConfig")]
    public sealed class BuildInfoConfig : ScriptableObject
    {
        [SerializeField] private string _version = "0.0.0";    // MAJOR.MINOR.PATCH == Application.version
        [SerializeField] private bool _isDevelopment = true;     // false only in release candidates
        [SerializeField, Min(0), Tooltip("CI BUILD_NUMBER (count)")] private int _buildNumber;
        [SerializeField] private string _commit = "local";      // git commit, first 7 hex characters

        public string Version => _version;
        public bool IsDevelopment => _isDevelopment;
        public int BuildNumber => _buildNumber;
        public string Label => $"{_version}{(_isDevelopment ? "-dev" : "")}+{_buildNumber}.{_commit}";
    }
}

namespace {{ROOT_NAMESPACE}}.Editor    // Editor assembly, own file
{
    // Reads BUILD_VERSION, BUILD_NUMBER, GIT_SHA, BUILD_FLAVOUR; writes BuildInfoConfig and the §2 fields.
    // Without BUILD_NUMBER (a local build) it leaves the committed defaults untouched.
    public sealed class BuildInfoStamper : UnityEditor.Build.IPreprocessBuildWithReport
    {
        public int callbackOrder => 0;
        public void OnPreprocessBuild(UnityEditor.Build.Reporting.BuildReport report) { }
    }
}
```

## 4. Channels and promotion

| Channel | Audience | Entry gate |
|---|---|---|
| `dev` | team | green CI on `main` (development flavour) |
| `internal` | team and QA | release candidate; symbols uploaded; smoke test passed |
| `beta` | external testers | ≥ 1 full QA pass on `internal`; zero open blocker bugs |
| `production` | all players | ≥ 48 h on `beta` and crash-free sessions ≥ 99.5 % (kit heuristic); changelog section final |

HARD RULE: promotion moves the byte-identical artifact that passed the previous channel — never a rebuild; a
fix is a new release candidate with a new build number.

HARD RULE: only CI release candidates reach a player-facing channel (`internal` or later); a local Editor
build is never uploaded to a store, a Steam branch or a test track.

<!-- IF:unity.steam -->
- Steam: `internal` = a password-protected branch, `beta` = branch `beta`, `production` = `default`; a build
  is set live manually per branch, its upload description is the build label, and rollback means setting the
  previous build live on `default` ([platforms/steam.md](platforms/steam.md)).
<!-- /IF -->
<!-- IF:unity.platform.mobile -->
- Google Play: `internal` = internal testing, `beta` = closed or open testing, `production` = production with
  a staged rollout of 5 % → 20 % → 50 % → 100 %, ≥ 24 h per step (kit heuristic).
- Apple: `internal` = TestFlight internal testers, `beta` = TestFlight external testers, `production` = App
  Store with phased release. Store deadlines: [platforms/mobile.md](platforms/mobile.md) §5; store size
  limits: [standards/build-size-and-startup.md](standards/build-size-and-startup.md) §1.
- Mobile stores have no rollback: halt the staged rollout or pause the phased release, then ship a PATCH.
<!-- /IF -->
<!-- IF:unity.platform.console -->
- Consoles: `production` passes platform certification, and content updates ship as platform patches
  ([platforms/console-notes.md](platforms/console-notes.md)).
<!-- /IF -->

## 5. Release inputs

- Editor and packages: the `{{UNITY_VERSION}}` patch and the exact package pins of
  [standards/project-settings.md](standards/project-settings.md) §1, with `packages-lock.json` committed; a
  stream change is a migration ticket, never a bump inside a feature PR, and the CI tag build fails on a pin
  that breaks the project-settings HARD RULE ([operations/ci-pipeline.md](operations/ci-pipeline.md) §7).
- Candidates build with the release Build Profile
  ([standards/project-settings.md](standards/project-settings.md)) and pass the size gate
  ([standards/build-size-and-startup.md](standards/build-size-and-startup.md)).
<!-- IF:unity.multiplayer -->
- A netcode major upgrade (NGO 2.13.x → 3.0) is a migration ticket
  ([multiplayer/netcode-selection.md](multiplayer/netcode-selection.md)).
<!-- /IF -->
<!-- IF:unity.addressables -->
- Each release archives its content-update state per platform as
  [standards/addressables-and-content.md](standards/addressables-and-content.md) prescribes.
<!-- /IF -->

## 6. Changelog

- `CHANGELOG.md` at the repository root, newest first: `## [Unreleased]` on top, then
  `## [X.Y.Z] - YYYY-MM-DD` per shipped version, grouped `Added`, `Changed`, `Fixed`, `Removed`, `Balance`,
  `Known issues`.
- Every merged PR with a player-visible, save, protocol or analytics effect adds one line under
  `[Unreleased]`; any other PR carries the `no-changelog` label, and CI requires one of the two.
- The `-rc.1` tag commit renames `[Unreleased]` to the version; later candidates of that version extend it.
- A save `schemaVersion` bump, a protocol change or removed content is always listed with its migration or
  compatibility impact ([standards/save-system.md](standards/save-system.md)).
- Store "what's new" text and platform patch notes are written from the version's section.

## 7. Hotfixes

- A MINOR release cuts `release/X.Y` from `main` at feature freeze. A hotfix lands on `main` first, is
  cherry-picked onto `release/X.Y` and ships as `vX.Y.(Z+1)-rc.1`; its `beta` hold is ≥ 4 h instead of 48 h
  (kit heuristic). Rollback per store: §4.
<!-- IF:unity.ugs.remote-config -->
- An exploit or crash inside a switchable feature is contained with its kill switch before the hotfix ships
  ([operations/live-ops.md](operations/live-ops.md) §3).
<!-- /IF -->

## Anti-patterns

- `PlayerSettings.bundleVersion = "1.4.0-beta"` or a `+sha` suffix — store fields take `X.Y.Z`; the label
  lives in `BuildInfoConfig`.
- `bundleVersionCode` from `git rev-list --count`, a date or `major * 10000 + …` — use `BUILD_NUMBER`.
- Rebuilding a tag for `production` — promote the tested artifact.
- A developer-machine build on a Steam branch, a test track or TestFlight — CI candidates only.
- `-pre.`, `-exp.` or `-preview` in `Packages/manifest.json` at a release tag; `ProjectVersion.txt` changed in
  a feature PR.
- `git tag -f` or a deleted release tag — tags are immutable; ship the next candidate.
- A changelog written from memory at release time — one line per PR under `[Unreleased]`.

## Sources

- Semantic Versioning 2.0.0 — https://semver.org/
- Unity — Unity 6 releases and support — https://unity.com/releases/unity-6
- Unity Manual 6.3 — Released packages — https://docs.unity3d.com/6000.3/Documentation/Manual/pack-safe.html
- GameCI — Builder (versioning, Android version code) — https://game.ci/docs/github/builder
- Steamworks — Branches (betas) — https://partner.steamgames.com/doc/store/application/branches
- Sentry — Unity SDK (release tagging) — https://docs.sentry.io/platforms/unity/

See also: [operations/ci-pipeline.md](operations/ci-pipeline.md) ·
[standards/version-control.md](standards/version-control.md) ·
[operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) ·
[standards/build-size-and-startup.md](standards/build-size-and-startup.md) ·
[standards/project-settings.md](standards/project-settings.md)
