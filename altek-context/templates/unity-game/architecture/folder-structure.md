# Folder structure

Where every file of the Unity project at `{{REPO_ROOT}}` lives: the `Assets/_Project/` layout, layer and
feature folders, naming, and Unity's special folders. Asset name prefixes are
[standards/asset-pipeline.md](standards/asset-pipeline.md), assembly references are
[standards/assemblies.md](standards/assemblies.md), and the discovered tree is recorded in
[PROJECT_MAP.md](PROJECT_MAP.md).

## 1. Tree

```text
<repo>/
├── {{REPO_ROOT}}/                Unity project root ("." when the repo root is the project)
│   ├── Assets/
│   │   ├── _Project/             every project-owned asset and script
│   │   │   ├── Scripts/          one folder = one asmdef {{ROOT_NAMESPACE}}.<Layer>
│   │   │   │   ├── App/          composition root only (GameBootstrap / RootLifetimeScope)
│   │   │   │   ├── Core/         services, SceneFlowService, interfaces the root binds
│   │   │   │   ├── Sim/          game rules in plain C#, no UnityEngine
│   │   │   │   ├── Data/         ScriptableObject definition classes
│   │   │   │   ├── View/         presentation MonoBehaviours
│   │   │   │   ├── UI/           screens, presenters, view-models
│   │   │   │   ├── Net/          netcode adapters (multiplayer only)
│   │   │   │   ├── Platform/     <X>/ per platform SDK adapter (Steam, console)
│   │   │   │   └── Editor/       editor tooling, includePlatforms: Editor
│   │   │   ├── Tests/
│   │   │   │   ├── EditMode/     {{ROOT_NAMESPACE}}.Tests.EditMode
│   │   │   │   └── PlayMode/     {{ROOT_NAMESPACE}}.Tests.PlayMode
│   │   │   ├── Data/             ScriptableObject assets, one folder per category
│   │   │   ├── Prefabs/
│   │   │   ├── Scenes/           S_Persistent, S_MainMenu, S_<Area>_*, S_UI
│   │   │   ├── Art/ Audio/ UI/   imported assets; subfolders per asset-pipeline.md
│   │   │   └── Presets/          import Presets
│   │   ├── Analyzers/            Roslyn analyzer DLLs, asset label RoslynAnalyzer
│   │   ├── Plugins/              native libraries and vendor SDK DLLs
│   │   └── Settings/             render pipeline assets, Volume profiles
│   ├── Packages/                 manifest.json, packages-lock.json, embedded packages
│   ├── ProjectSettings/
│   └── Library/ Temp/ Logs/ obj/ UserSettings/     generated, never committed
├── art-source/                   .blend, .psd, audio sessions; mirrors _Project/Art and _Project/Audio
├── docs/
└── ai-context/
```

## 2. Placement rules

HARD RULE: every project-owned asset and script lives under `Assets/_Project/`. The only other folders at the
`Assets/` root are `Analyzers/`, `Plugins/`, `Settings/`, the special folders of §3 a tool requires, and
folders a package creates there itself (`AddressableAssetsData/`, `TextMesh Pro/`).

- Third-party code arrives through UPM (`Packages/manifest.json`) whenever the vendor ships a package; a
  `.unitypackage` import keeps the root folder its installer chose.

HARD RULE: third-party code is never edited in place — a required patch turns it into an embedded package
under `Packages/`, and PROJECT_MAP.md records the upstream version and the reason.

- `Scripts/` holds one folder per layer and each layer folder holds exactly one asmdef
  (`{{ROOT_NAMESPACE}}.<Layer>`). An extra assembly inside a layer is a subfolder with its own asmdef
  (`Sim/Jobs/` → `{{ROOT_NAMESPACE}}.Sim.Jobs`, `Net/Server/` → `{{ROOT_NAMESPACE}}.Net.Server`).
  `Scripts/Platform/` holds no asmdef itself: each `Platform/<X>/` is `{{ROOT_NAMESPACE}}.Platform.<X>`.
  `Scripts/App/` holds only the composition root (`{{ROOT_NAMESPACE}}.App`).
  Allowed references: [standards/assemblies.md](standards/assemblies.md).
- Every `.cs` file under `Assets/_Project/` sits in `Scripts/` or `Tests/`, never beside a prefab or scene.
- From the second feature on, a layer splits into feature folders that carry the same name in every layer
  (`Sim/<Feature>/`, `View/<Feature>/`, `UI/<Feature>/`); namespaces follow folders
  ([standards/csharp-style.md](standards/csharp-style.md)).
- Imported assets group by type at the top (`Art/`, `Audio/`, `UI/`, `Prefabs/`, `Data/`) and by content
  purpose below; the subfolder names are set by [standards/asset-pipeline.md](standards/asset-pipeline.md).
- ScriptableObject assets live in `Assets/_Project/Data/<Category>/`; import Presets in
  `Assets/_Project/Presets/`; scenes in `Assets/_Project/Scenes/`
  ([architecture/scene-flow.md](architecture/scene-flow.md)).
- A cross-cutting set (all interactables, one DLC's content, the analyzer DLLs) is an asset label, never a
  second folder or a copied asset: every asset exists once.

HARD RULE: folder names under `Assets/_Project/` match `^[A-Z][A-Za-z0-9]*$` (PascalCase ASCII: no spaces,
hyphens or non-ASCII letters) and no folder is empty — Unity writes a `.meta` per folder and git does not
track empty folders, so an empty folder churns orphan `.meta` files.

<!-- IF:unity.addressables -->
- `Assets/AddressableAssetsData/` stays where the package creates it; groups and labels follow
  [standards/addressables-and-content.md](standards/addressables-and-content.md).
<!-- /IF -->
<!-- IF:unity.localization -->
- Locales, String Tables and Asset Tables live in `Assets/_Project/Localization/`
  ([standards/localization.md](standards/localization.md)).
<!-- /IF -->

## 3. Unity special folders

| Folder name | Unity behaviour | Rule |
|---|---|---|
| `Resources/` | everything inside ships in the player and is indexed at startup | forbidden under `Assets/_Project/`; a package's own `Resources/` is left untouched |
| `Editor/` | editor-only outside an asmdef; inside an asmdef folder it compiles into that assembly | only `Scripts/Editor/` (and per-layer editor asmdefs) with `includePlatforms: Editor` |
| `StreamingAssets/` | copied verbatim into the build, read by file path | only for files the game reads by path (video, raw data); never for importable assets |
| `Plugins/` | scripts outside an asmdef compile into `Assembly-CSharp-firstpass` | native libraries and vendor SDKs only, no project scripts |
| names starting with `.` or ending with `~` | ignored by the importer | `Documentation~` / `Samples~` inside embedded packages only |
| `Gizmos/`, `Editor Default Resources/` | editor-only resources at the `Assets/` root | only when a tool requires them |

HARD RULE: no `Resources/` folder exists under `Assets/_Project/` and project code never calls
`Resources.Load(` — assets arrive through serialized references or Addressables.

## 4. Source art

HARD RULE: no source-art file (`*.blend`, `*.psd`, `*.kra`, `*.spp`, `*.ma`, `*.max`) is under `Assets/`.

- Unity imports everything under `Assets/`: `.blend`, `.ma` and `.max` only through a locally installed DCC
  application, so the same commit imports differently per machine, and layered sources bloat `Library/`.
- Sources live in `art-source/` at the repo root, mirroring `Assets/_Project/Art/` and `Audio/`; only exports
  enter `Assets/` (formats in [standards/asset-pipeline.md](standards/asset-pipeline.md), LFS routing in
  [standards/version-control.md](standards/version-control.md)).

## Anti-patterns

- `Assets/Scripts/`, `Assets/Prefabs/` or any project folder beside `_Project/` — move it under
  `Assets/_Project/`.
- A `.cs` file next to a prefab or scene — `Scripts/<Layer>/<Feature>/`.
- `Resources/` under `_Project/`, `Resources.Load(` — a serialized reference or Addressables.
- `Assets/**/*.blend`, `Assets/**/*.psd` — `art-source/`.
- Folder names such as `New Folder`, `Level 1`, `Café` — PascalCase ASCII.
- An edited file inside a vendor folder or `Library/PackageCache/` — an embedded package plus a PROJECT_MAP note.
- The same asset copied into a second folder — one asset plus an asset label.
- A script folder without an asmdef (its code falls into `Assembly-CSharp`) — one asmdef per layer folder.

## Sources

- Unity Manual 6.3 — Introduction to the Resources system — https://docs.unity3d.com/6000.3/Documentation/Manual/LoadingResourcesatRuntime.html
- Unity Manual — Reducing the file size of your build — https://docs.unity3d.com/6000.0/Documentation/Manual/ReducingFilesize.html
- Unity Manual 6.3 — Assembly definition files — https://docs.unity3d.com/6000.3/Documentation/Manual/assembly-definition-files.html
- Unity Manual 6.3 — Roslyn analyzers and source generators — https://docs.unity3d.com/6000.3/Documentation/Manual/roslyn-analyzers.html
- Unity Manual — Presets — https://docs.unity3d.com/6000.0/Documentation/Manual/Presets.html
- Addressables 4.0 — Choose a content build system — https://docs.unity3d.com/Packages/com.unity.addressables@4.0/manual/content-build-systems.html
- github/gitignore — Unity.gitignore — https://github.com/github/gitignore/blob/main/Unity.gitignore
- gitattributes — Unity.gitattributes — https://github.com/gitattributes/gitattributes/blob/master/Unity.gitattributes

See also: [standards/assemblies.md](standards/assemblies.md) ·
[standards/asset-pipeline.md](standards/asset-pipeline.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md) ·
[standards/prefab-conventions.md](standards/prefab-conventions.md) ·
[standards/version-control.md](standards/version-control.md) · [PROJECT_MAP.md](PROJECT_MAP.md)
