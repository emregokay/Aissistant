# Project Map ({{PROJECT_NAME}})

> Unity project root `{{REPO_ROOT}}` · Unity {{UNITY_VERSION}} · {{RENDER_PIPELINE}} · {{PLATFORMS}} at
> {{TARGET_FPS}} fps · UI {{UI_SYSTEM}} · DI container {{DI_CONTAINER}} · root namespace `{{ROOT_NAMESPACE}}`.
> Records what EXISTS and every choice; placement: [architecture/folder-structure.md](architecture/folder-structure.md).
> A new asmdef, scene, `SceneSet`, service, entry point or package, or a changed choice, updates it in the
> same change ([development/ai-rules.md](development/ai-rules.md) §Context sync).

## Repository tree
<!-- fill from discovery: real names only; delete absent entries, add project ones; flag empty or legacy folders -->
```text
<repo>/
├── .github/workflows/build.yml · ci/log-fail-patterns.txt · .githooks/pre-commit · .gitattributes · .gitignore
├── art-source/ · docs/ (GDD, build-size-baseline.json) · ai-context/
└── {{REPO_ROOT}}/                   # Unity project root ("." when it is the repo root)
    ├── Assets/_Project/Scripts/     # App/ Sim/ Data/ Core/ View/ UI/ Net/ Platform/<X>/ Editor/ — asmdefs below
    ├── Assets/_Project/Tests/       # EditMode/ (Fakes/) · PlayMode/
    ├── Assets/_Project/Data/        # SO assets per category; Build/Current_BuildInfoConfig.asset
    ├── Assets/_Project/             # Scenes/ · Prefabs/ · Art/ · Audio/ · UI/ · Presets/
    ├── Assets/Analyzers/ · Plugins/ · Settings/   # analyzer DLLs · vendor SDKs · RP assets, Build Profiles
    └── Packages/ · ProjectSettings/ # manifest.json, packages-lock.json, embedded packages · ProjectVersion.txt
```

## Assemblies
<!-- fill from discovery: one row per .asmdef under Assets/_Project/; packages read from each file's references -->
| Assembly | Folder | May reference ([standards/assemblies.md](standards/assemblies.md)) | Packages referenced |
|---|---|---|---|
| `{{ROOT_NAMESPACE}}.Sim` | `Scripts/Sim/` | no project assembly (`noEngineReferences: true`) | `Unity.Mathematics`, engine-free libraries (§Recorded choices) |
| `{{ROOT_NAMESPACE}}.Data` · `.Core` | `Scripts/Data/` · `Scripts/Core/` | Sim · Sim, Data | … |
| `{{ROOT_NAMESPACE}}.View` · `.UI` | `Scripts/View/` · `Scripts/UI/` | Sim, Data, Core | … |
| `{{ROOT_NAMESPACE}}.App` | `Scripts/App/` | every runtime project assembly; referenced only by `Tests.PlayMode` | the DI container, if any |
| `{{ROOT_NAMESPACE}}.Editor` | `Scripts/Editor/` | runtime assemblies; `includePlatforms: Editor` | … |
| `{{ROOT_NAMESPACE}}.Tests.EditMode` · `.PlayMode` | `Tests/EditMode/` · `Tests/PlayMode/` | assemblies under test + test runner | NUnit |
<!-- IF:unity.dots -->
| `{{ROOT_NAMESPACE}}.Sim.Jobs` | `Scripts/Sim/Jobs/` | Sim | Burst, Collections, Mathematics |
<!-- /IF -->
<!-- IF:unity.multiplayer -->
| `{{ROOT_NAMESPACE}}.Net` | `Scripts/Net/` | Sim, Data, Core | {{NETCODE}} |
| `{{ROOT_NAMESPACE}}.Net.Server` (dedicated server) · `.Net.<X>` (Steam transport) | `Scripts/Net/Server/` · `Scripts/Net/<X>/` | Sim, Data, Core; `defineConstraints` `UNITY_SERVER` · `PLATFORM_STEAM` | vendor transport |
<!-- /IF -->
<!-- IF:unity.steam or unity.platform.steam or unity.platform.console -->
| `{{ROOT_NAMESPACE}}.Platform.<X>` (Steam, console) | `Scripts/Platform/<X>/` | Sim, Data, Core; `defineConstraints`: the platform symbol (`PLATFORM_STEAM`) | vendor SDK |
<!-- /IF -->

## Scenes and entry points
<!-- fill from discovery: Build Profile scene lists, Addressable scenes, every SceneSet asset and every entry point -->
| Scene or entry | Holds or starts | Rules |
|---|---|---|
| scenes (build list order) · `SceneSet` assets | `S_Persistent` (index 0), `S_MainMenu`, `S_UI`, `S_<Area>_Environment` / `_Gameplay` … · … | [architecture/scene-flow.md](architecture/scene-flow.md) |
| `GameBootstrap.Awake` in `S_Persistent` (App; container: `RootLifetimeScope`) | every service in written order, then `AppFlow` | [architecture/dependency-injection.md](architecture/dependency-injection.md) |
| `AppFlow` · `SceneFlowService` (Core) | boot → consent → main menu → session; every scene load, awaiting `ISceneRoot.InitializeAsync(SceneContext, ct)` | [architecture/scene-flow.md](architecture/scene-flow.md) |
| `SimDriver` (Core; container: `SimTicker`) | the only caller of `GameSession.Tick(dt)` | [architecture/sim-view-separation.md](architecture/sim-view-separation.md) |
| `{{ROOT_NAMESPACE}}.Editor.CiBuild.Build` | batchmode player builds with `BuildInfoStamper` and `BuildSizeGate` | [operations/ci-pipeline.md](operations/ci-pipeline.md) |
<!-- IF:unity.dedicated_server -->
| server boot (`{{ROOT_NAMESPACE}}.Net.Server`) | `IServerConfigReader` → `ServerConfig`; exit 1 on `SERVER_CONFIG_*` | [multiplayer/dedicated-server-and-anticheat.md](multiplayer/dedicated-server-and-anticheat.md) |
<!-- /IF -->

## Recorded choices
<!-- fill from discovery or the interview: one value per field; a changed value also updates its owner doc -->
| Record | Value | Allowed · default | Owner |
|---|---|---|---|
| editor · render pipeline · platforms (lead) | `{{UNITY_VERSION}}` · `{{RENDER_PIPELINE}}` · `{{PLATFORMS}}` (…) | a 6000.3 LTS patch · URP · — | [standards/project-settings.md](standards/project-settings.md) · [standards/performance-budgets.md](standards/performance-budgets.md) |
| UI system · DI container · async library | `{{UI_SYSTEM}}` · `{{DI_CONTAINER}}` · … | UI Toolkit, uGUI or mixed (screen list below) · none until ≥ 2 criteria hold · `Awaitable`, or UniTask for the whole project | [standards/ui.md](standards/ui.md) · [architecture/dependency-injection.md](architecture/dependency-injection.md) · [standards/async.md](standards/async.md) |
| Data → Sim hand-off · Sim engine-free libraries | … · … | converted POCO or implemented interface · none besides `Unity.Mathematics` | [architecture/game-architecture.md](architecture/game-architecture.md) · [architecture/sim-view-separation.md](architecture/sim-view-separation.md) |
| Sim tick mode · determinism tier · ECS tier per system | … · … · … | Update accumulator (default) or FixedUpdate · `none` (default), `same-binary`, `cross-platform`, `fixed-point` · Tier 0, each Tier 1/2 system with its capture and pins | [architecture/sim-view-separation.md](architecture/sim-view-separation.md) · [architecture/ecs-decision.md](architecture/ecs-decision.md) |
| art style | … | `pbr` (default) · `palette-atlas` (palette layout, exception materials) · `sprite-2d` | [standards/asset-pipeline.md](standards/asset-pipeline.md) |
| awake physics bodies · texture memory share | … per scene set · … | ceiling read from the capture · ≤ 40 % of peak memory (kit heuristic) | [standards/physics-and-animation.md](standards/physics-and-animation.md) · [standards/memory-and-pooling.md](standards/memory-and-pooling.md) |
| GAG tier | … | Basic (default) · Intermediate · Advanced | [standards/accessibility.md](standards/accessibility.md) |
| Addressables triggers | … | none (not adopted) · remote content or DLC · memory pressure · build splitting | [standards/build-size-and-startup.md](standards/build-size-and-startup.md) |
| VCS · CI runner (`unity.ci`) | … · … | Git + LFS (default) or UVCS · `gameci` (default), `unity-build-automation` (+ where each gate runs), `none` | [standards/version-control.md](standards/version-control.md) · [operations/ci-pipeline.md](operations/ci-pipeline.md) |
| `BUILD_NUMBER` source · channel → store · build archive | `github.run_number` of `build.yml` + `BUILD_NUMBER_OFFSET` (…) · … · … | one counter for every target · `dev`, `internal`, `beta`, `production` mapped to a branch or track per store · long-term home of candidate players and symbols | [operations/ci-pipeline.md](operations/ci-pipeline.md) · [operations/versioning-and-release.md](operations/versioning-and-release.md) |
| crash reporter | … | Cloud Diagnostics · Sentry · Backtrace | [operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) |
| consent flow | age screen … · ATT prompt … · privacy-policy version … | yes/no · yes/no · integer | [operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) |
| performance log · Project Auditor waivers | … · … | where the dated weekly rows live · finding, reason, ticket | [development/profiling-workflow.md](development/profiling-workflow.md) · [standards/project-settings.md](standards/project-settings.md) |
| embedded packages · `allowUnsafeCode` | … · … | package, upstream version, reason · assembly, reason | [architecture/folder-structure.md](architecture/folder-structure.md) · [standards/assemblies.md](standards/assemblies.md) |
<!-- IF:unity.localization -->
| locales | shipped … · source … | every other locale falls back to the source | [standards/localization.md](standards/localization.md) |
<!-- /IF -->
<!-- IF:unity.ugs.lobby or unity.ugs.relay or unity.ugs.vivox or unity.ugs.remote-config or unity.ugs.cloud-save or unity.ugs.analytics or unity.ugs.leaderboards or unity.ugs.economy -->
| UGS environments · cost model | `development` ← Development builds, `production` ← release candidates · peak CCU …, Relay egress per CCU-hour …, free tier ends … | cost model dated, before the first public playtest | [multiplayer/services-ugs.md](multiplayer/services-ugs.md) |
<!-- /IF -->
<!-- IF:unity.ui=mixed -->
| screen → UI system | one row per screen: … → UI Toolkit or uGUI | one system per screen, reason from the decision table | [standards/ui.md](standards/ui.md) |
<!-- /IF -->

## Packages
<!-- fill from discovery: every Packages/manifest.json entry and library under Assets/; drop unused defaults -->
| Package ([standards/project-settings.md](standards/project-settings.md) §1) | Pin (6000.3 default) | Referenced by |
|---|---|---|
| Test Framework · uGUI · URP · UI Test Framework | editor-provided core packages, never listed | tests · UI · RP assets |
| `com.unity.inputsystem` · `com.unity.mathematics` | 1.20.0 · 1.3.3 | … |
| `com.unity.testtools.codecoverage` · `com.unity.test-framework.performance` | 1.3.0 · 3.6.0 | tests |
| Behavior · AI Navigation · Cinemachine (when used) | 1.0.16 · 2.0.15 · 3.1.7 | … |
| Burst · Collections · Entities · Entities Graphics · Unity Physics (ECS tiers) | 1.8.30 · 2.6.8 · 1.4.8 · 1.4.21 · 1.4.7 | … |
| Addressables (Scriptable Build Pipeline) · Localization | 4.0.1 (4.0.0) · 1.5.13 | … |
| netcode library · Multiplayer Play Mode · Dedicated Server | exact version (NGO 2.13.3; FishNet an `R` release and how it is imported) · 2.0.2 · 2.0.2 | Net |
| UGS Authentication · Multiplayer Services · Vivox · live-ops services | 3.8.0 · 2.3.3 · 16.12.1 · … | … |
| Steamworks.NET or Facepunch.Steamworks | 2025.164.1 · 2.5.2 | `Platform.Steam`, `Net.Steam` |
| async, reactive, DI and crash-reporter libraries · Microsoft.Unity.Analyzers | exact version or git tag · 1.27.0 | … |

<!-- IF:unity.multiplayer -->
## Netcode
<!-- fill at the netcode decision, before the first networked feature merges -->
| Field ([multiplayer/netcode-selection.md](multiplayer/netcode-selection.md) §6) | Value |
|---|---|
| library, exact version, Unity stream · `unity.netcode` | … · … |
| genre row and topology · client-side model | … · … |
| server tick · Sim `dt` · NGO pair `NetworkConfig.TickRate` / `Time.fixedDeltaTime` | … Hz · 1/… s · … |
| transports · relay, matchmaking, hosting | … · … |
| cost model (CCU- or cloud-priced library, dated) | … |
| other netcodes: scene manager · PurrNet or coherence mapping (state, intent, event, tick hook) | … · … |
| dedicated server: hosting provider, regions, health probe · anti-cheat and version | … · … |
<!-- /IF -->

## Devices, sizes and startup
<!-- fill from discovery: one column per target in {{PLATFORMS}} (delete the others); reference-device values -->
| Record ([standards/performance-budgets.md](standards/performance-budgets.md), [standards/build-size-and-startup.md](standards/build-size-and-startup.md)) | PC / Steam | Android | iOS | Console |
|---|---|---|---|---|
| reference device (min-spec) · min-spec list | … | … | … | … |
| minimum OS · graphics API | … · Direct3D12 | API 26 · Vulkan | … · Metal | … |
| size budget · last release size (per `*-Release` profile) | … · … | … · … | … · … | limit + ticket · … |
| startup: first frame · menu accepts input | … · … | … · … | … · … | … · … |
| limits and open deadlines (value + ticket or date) | — | … | … | memory, patch size, frame rate … |

## Commands
<!-- fill from discovery: `Unity` = the {{UNITY_VERSION}} editor binary, run from {{REPO_ROOT}}; keep the CI forms -->
| Purpose | Command ([development/testing.md](development/testing.md) §5 · [operations/ci-pipeline.md](operations/ci-pipeline.md) §3, §7) |
|---|---|
| build a player | `Unity -batchmode -nographics -projectPath . -executeMethod {{ROOT_NAMESPACE}}.Editor.CiBuild.Build -ciProfile <Target>-Dev -ciOutput out/<Target>` |
| EditMode · PlayMode tests | `Unity -batchmode -nographics -projectPath . -runTests -testPlatform EditMode -testResults out/editmode.xml` · the same with `-testPlatform PlayMode` |
| player tests (nightly) | `Unity -batchmode -projectPath . -runTests -testPlatform <BuildTarget> -testResults out/player.xml` |
| performance tests | a test run above plus `-perfTestResults out/perf.json` |
| lint gates | zero-warning compile; EditMode `ProjectSettingsTests`, `AssetNamingTests`, `PrefabValidationTests`, `AssemblyGraphTests`, `DataValidationTests`; Project Auditor |

## Counts
<!-- fill from discovery: COUNTED from the project, never guessed; refresh in the change that moves a number -->
| Item | Count | Counted from |
|---|---|---|
| C# files (runtime · Editor · tests) · asmdefs | … | `Assets/_Project/Scripts/`, `Assets/_Project/Tests/` · `*.asmdef` |
| scenes · `SceneSet` assets · prefabs · SO types · SO assets | … | `*.unity` · `t:SceneSet` · `*.prefab` · `: ScriptableObject` in Data · `Assets/_Project/Data/` |
| services in the composition root (≤ 15, kit heuristic) · MonoBehaviours with `Update` | … | `GameBootstrap` / `RootLifetimeScope` · `void Update(` |
| EditMode · PlayMode tests (multiplayer: network prefabs · RPCs) | … | Test Runner (the netcode prefab list · RPC attributes) |

## Known deviations
A knowingly violated rule keeps its text in the owning doc and gets a row in that doc's `## Known deviations`
table ([development/ai-rules.md](development/ai-rules.md) §Context sync). Docs with one: … <!-- fill: links, or none -->

See also: [architecture/folder-structure.md](architecture/folder-structure.md) ·
[standards/assemblies.md](standards/assemblies.md) · [architecture/scene-flow.md](architecture/scene-flow.md) ·
[standards/project-settings.md](standards/project-settings.md)
