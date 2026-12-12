# Version control

What enters the repository and how Unity assets are serialized, routed through Git LFS, merged and owned on
branches. Not here: the folder layout ([architecture/folder-structure.md](architecture/folder-structure.md)),
CI checkout and caches ([operations/ci-pipeline.md](operations/ci-pipeline.md)) and release branches and
tags ([operations/versioning-and-release.md](operations/versioning-and-release.md)).

## 1. What is committed

| Path | Committed | Note |
|---|---|---|
| `Assets/**` with every `.meta` | yes | one `.meta` per file and per folder (§4) |
| `Packages/manifest.json`, `Packages/packages-lock.json`, embedded packages | yes | pin rules: [standards/project-settings.md](standards/project-settings.md) |
| `ProjectSettings/**`, including `ProjectVersion.txt` | yes | changes are reviewed setting by setting |
| `art-source/**` | yes, through LFS (§3) | source files never enter `Assets/` ([architecture/folder-structure.md](architecture/folder-structure.md) §4) |
| `Library/`, `Temp/`, `Obj/`, `Build/`, `Builds/`, `Logs/`, `UserSettings/`, `MemoryCaptures/`, `Recordings/` | never | generated or per user |
| `*.csproj`, `*.sln`, `*.slnx`, IDE folders (`.vs/`, `.idea/`) | never | the Editor and IDE regenerate them |
| Player builds and packages (`*.apk`, `*.aab`, build folders) | never | CI artifacts ([operations/ci-pipeline.md](operations/ci-pipeline.md)) |

- `.gitignore` starts from GitHub's `Unity.gitignore` (the generated folders above, `*.csproj`, `*.sln`,
  `*.slnx`, `crashlytics-build.properties`); project additions go below a `# project` line.

HARD RULE: `git ls-files` lists nothing under `Library/`, `Temp/`, `Obj/`, `Logs/`, `UserSettings/` or a build
folder, and no `*.csproj`, `*.sln` or `*.slnx` file.

<!-- IF:unity.addressables -->
- `Unity.gitignore` excludes Addressables build output; the content-state file that content updates need is
  kept as [standards/addressables-and-content.md](standards/addressables-and-content.md) requires — the ignore
  rules must not drop it.
<!-- /IF -->

## 2. Serialization settings

| Editor setting | Value | Checked by |
|---|---|---|
| Asset Serialization Mode (`EditorSettings.serializationMode`) | Force Text | `ProjectSettingsTests` |
| Version Control Mode (`VersionControlSettings.mode`) | Visible Meta Files | `ProjectSettingsTests` |

HARD RULE: scenes, prefabs, ScriptableObjects and settings are serialized as text YAML (Force Text) with
visible `.meta` files; the only binary Unity assets in the repository are the ones Unity always writes in
binary (`LightingData.asset`), marked `binary` in §3.

- Text YAML keeps scenes, prefabs and assets diffable and mergeable; a binary asset turns every parallel edit
  into a lost edit. `ProjectSettingsTests` lives in
  [standards/project-settings.md](standards/project-settings.md) §7.

## 3. .gitattributes and LFS

The root `.gitattributes` starts from the community `Unity.gitattributes`: YAML assets use the `unity-yaml`
macro, `LightingData.asset` is `binary`, and every binary format below is an LFS route.

```gitattributes
[attr]lfs          filter=lfs diff=lfs merge=lfs -text
[attr]unity-yaml   merge=unityyamlmerge eol=lf
*.cs               text diff=csharp
*.unity            unity-yaml
*.prefab           unity-yaml
*.asset            unity-yaml
*.anim             unity-yaml
*.controller       unity-yaml
*.mat              unity-yaml
*.meta             unity-yaml
**/LightingData.asset  binary
*.fbx              lfs
*.psd              lfs lockable
```

| Category | LFS extensions | `lockable` |
|---|---|---|
| 3D models and DCC sources | `fbx`, `obj`, `blend`, `ma`, `max` | `blend`, `ma`, `max` |
| Images and texture sources | `png`, `jpg`, `tga`, `tif`, `exr`, `psd`, `kra`, `spp` | `psd`, `kra`, `spp` |
| Audio and video | `wav`, `mp3`, `ogg`, `mp4`, `mov` | — |
| Fonts, binaries, archives | `ttf`, `otf`, `dll`, `so`, `dylib`, `unitypackage`, `zip` | — |

HARD RULE: every file matching an LFS route is committed as an LFS pointer (`git lfs ls-files` lists it); CI
rejects a PR that adds a non-LFS blob of 10 MB or more (kit heuristic).

- Every clone runs `git lfs install` once. A `lockable` file is locked (`git lfs lock <path>`) before editing
  and unlocked after the merge — these formats cannot be merged, only overwritten.
- CI checks out with LFS enabled ([operations/ci-pipeline.md](operations/ci-pipeline.md)).

## 4. `.meta` hygiene

HARD RULE: every file and folder under `Assets/` and in embedded packages is committed in the same commit as
its `.meta`, and no `.meta` exists without its asset — a missing or dangling `.meta` fails the PR.

- Gate: `DeNA/unity-meta-check@v4` (v4.0.0, 2024-05-14) as a CI step, and `unity-meta-check -silent` in the
  pre-commit hook `.githooks/pre-commit` (enabled per clone with `git config core.hooksPath .githooks`);
  deliberate exceptions live in `.meta-check-ignore`.
- Move, rename and duplicate assets inside the Unity Editor, so the GUID in the `.meta` travels with the
  asset. Deleting and re-adding an asset, or a file-system move without its `.meta`, issues a new GUID and
  breaks every reference to it.
- A `.meta` is never copied onto another asset: a duplicate GUID makes Unity assign a new one to one of the
  two assets and silently re-point references.
- Empty folders are forbidden ([architecture/folder-structure.md](architecture/folder-structure.md)) — their
  `.meta` files churn between clones.

## 5. Merging Unity YAML

`UnityYAMLMerge` (Smart Merge) ships with every editor — `Editor/Data/Tools/` on Windows,
`Unity.app/Contents/Helpers/` on macOS. Every clone configures it as the merge tool:

```ini
[merge]
    tool = unityyamlmerge
[mergetool "unityyamlmerge"]
    trustExitCode = false
    cmd = '<UnityYAMLMerge path>' merge -p "$BASE" "$REMOTE" "$LOCAL" "$MERGED"
```

HARD RULE: conflict markers in `.unity`, `.prefab`, `.asset`, `.anim`, `.controller` or `.mat` files are never
edited by hand — resolve with `git mergetool` (UnityYAMLMerge); when it cannot, check out one side and
re-apply the other side's change in the Editor.

- A customised `mergerules.txt` is versioned in the repository beside the setup script that installs it.
- Before the merge commit, each resolved scene and prefab opens in the Editor with zero missing references
  and zero YAML errors in the Console.

## 6. Branches and pull requests

| Topic | Rule |
|---|---|
| Branch names | `feat/<ticket>-<slug>`, `fix/<ticket>-<slug>`; release branches: [operations/versioning-and-release.md](operations/versioning-and-release.md) |
| Branch lifetime | ≤ 5 working days to merge (kit heuristic) — every extra day widens YAML conflicts |
| Scene ownership | a PR edits at most one `S_*.unity` scene, except a PR that restructures a `SceneSet` (kit heuristic); the additive split of [architecture/scene-flow.md](architecture/scene-flow.md) lets art and gameplay edit different scenes |
| Prefab ownership | changes go into the prefab asset in Prefab Mode, not into scene overrides ([standards/prefab-conventions.md](standards/prefab-conventions.md)) |
| PR description | lists every scene, prefab and ScriptableObject asset the PR changes |
| Editor upgrade | its own PR: `ProjectVersion.txt`, package re-pins and the reserialized assets, no feature change |
| Mass reserialization | `AssetDatabase.ForceReserializeAssets()` runs only inside an editor-upgrade PR |
| Serialization churn | files the Editor rewrote without an intended change are reverted before commit |

## 7. Unity Version Control (alternative)

Applies only when [PROJECT_MAP.md](PROJECT_MAP.md) records Unity Version Control (UVCS) as the VCS.

- UVCS is the rebranded Plastic SCM (free tier: 3 seats and 5 GB). Choose it for art-heavy teams whose
  artists work in the Gluon workflow with exclusive checkouts (locks) on binary files.
- The ignore set of §1 goes into `ignore.conf`; §2, §4 and §6 apply unchanged, and Unity YAML conflicts are
  still never hand-edited (§5).

HARD RULE: a project lives in exactly one VCS — UVCS and Git never both hold the same `Assets/` tree.

## Anti-patterns

- `Library/`, `Temp/`, `UserSettings/` or `*.csproj` in `git ls-files` — remove from the index and ignore.
- Asset Serialization Mode Mixed or Force Binary, or Hidden Meta Files — Force Text and Visible Meta Files.
- `<<<<<<<` inside a `*.unity`, `*.prefab` or `*.asset` file — `git mergetool` with UnityYAMLMerge.
- A `*.psd` or `*.fbx` missing from `git lfs ls-files` — re-commit it through LFS.
- A lockable source edited without `git lfs lock` — lock first; unlocked binary edits collide.
- An asset moved or renamed in Finder or Explorer without its `.meta` — move it in the Editor.
- An editor upgrade, reserialization or package re-pin mixed into a feature PR — split it out.
- Two feature PRs editing the same `S_*.unity` in parallel — one owner per scene per PR.
- A Git mirror of a UVCS project — one VCS.

## Sources

- Unity Manual 6.3 — Smart Merge (UnityYAMLMerge) — https://docs.unity3d.com/6000.3/Documentation/Manual/SmartMerge.html
- gitattributes — Unity.gitattributes — https://github.com/gitattributes/gitattributes/blob/master/Unity.gitattributes
- GitHub — Unity.gitignore — https://github.com/github/gitignore/blob/main/Unity.gitignore
- DeNA — unity-meta-check (v4.0.0) — https://github.com/DeNA/unity-meta-check
- Unity — Unity Version Control (Plastic SCM; 3 free seats, 5 GB) — https://unity.com/solutions/version-control
- GameCI — Builder (LFS checkout, dirty builds) — https://game.ci/docs/github/builder

See also: [architecture/folder-structure.md](architecture/folder-structure.md) ·
[standards/project-settings.md](standards/project-settings.md) ·
[standards/prefab-conventions.md](standards/prefab-conventions.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md) ·
[operations/ci-pipeline.md](operations/ci-pipeline.md) ·
[operations/versioning-and-release.md](operations/versioning-and-release.md)
