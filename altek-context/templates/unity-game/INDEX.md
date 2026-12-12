# {{PROJECT_NAME}} — Unity Game AI Context

{{ONE_LINE_DESCRIPTION}} · Unity {{UNITY_VERSION}} · {{RENDER_PIPELINE}} · {{PLATFORMS}} at {{TARGET_FPS}} fps.
UI {{UI_SYSTEM}} · DI container {{DI_CONTAINER}} · root namespace `{{ROOT_NAMESPACE}}`.
<!-- IF:unity.multiplayer -->
Netcode: {{NETCODE}}.
<!-- /IF -->

## Reading order

Read in order before generating code.

> Template note (delete on generation): *(conditional: …)* entries are pruned when false; renumber, no gaps.

1. [PROJECT_MAP.md](PROJECT_MAP.md) — real tree, asmdefs, scenes, packages, recorded choices, devices, commands

### Architecture
2. [architecture/game-architecture.md](architecture/game-architecture.md) — layers, dependency direction, patterns
3. [architecture/sim-view-separation.md](architecture/sim-view-separation.md) — intents in, events out, `Tick(dt)`
4. [architecture/dependency-injection.md](architecture/dependency-injection.md) — container decision, singleton ban
5. [architecture/scene-flow.md](architecture/scene-flow.md) — `S_Persistent` boot, the one scene loader, statics reset
6. [architecture/folder-structure.md](architecture/folder-structure.md) — `Assets/_Project/` layout, no `Resources/`
7. [architecture/ecs-decision.md](architecture/ecs-decision.md) — GameObjects vs Burst/Jobs vs Entities, per system
8. [architecture/netcode-architecture.md](architecture/netcode-architecture.md) — authority, adapters, single-player parity *(conditional: unity.multiplayer)*

### Code standards
9. [standards/csharp-style.md](standards/csharp-style.md) — C# 9 limits, naming, `[SerializeField] private`, null rules
10. [standards/assemblies.md](standards/assemblies.md) — asmdef set and reference graph; Sim `noEngineReferences: true`
11. [standards/unity-patterns.md](standards/unity-patterns.md) — MonoBehaviour lifecycle and shape; the ban list
12. [standards/async.md](standards/async.md) — `Awaitable` vs UniTask, cancellation, `async void`, main thread
13. [standards/events-and-messaging.md](standards/events-and-messaging.md) — C# events, SO channels at boundaries
14. [standards/state-machines-and-behavior.md](standards/state-machines-and-behavior.md) — Sim FSMs, Behavior graphs

### Data & content
15. [standards/scriptable-object-data.md](standards/scriptable-object-data.md) — SO definitions, ids, Sim hand-off
16. [standards/asset-pipeline.md](standards/asset-pipeline.md) — name prefixes, import Presets, formats, art style
17. [standards/prefab-conventions.md](standards/prefab-conventions.md) — prefab-first scenes, root (1,1,1), validation
18. [standards/addressables-and-content.md](standards/addressables-and-content.md) — groups, labels, release owners *(conditional: unity.addressables)*
19. [standards/save-system.md](standards/save-system.md) — DTO snapshot, migrations, atomic write, cloud ownership
20. [standards/localization.md](standards/localization.md) — String Tables, Smart Strings, fonts *(conditional: unity.localization)*

### Presentation
21. [standards/ui.md](standards/ui.md) — UI system per screen, MVP/MVVM, theme tokens, panel and Canvas rules
22. [standards/input.md](standards/input.md) — Input System actions, `IInputService` contexts, rebinding
23. [standards/accessibility.md](standards/accessibility.md) — text and contrast floors, remapping, subtitles, GAG tier

### Performance & build
24. [standards/performance-budgets.md](standards/performance-budgets.md) — frame budgets per platform, proof rule
25. [standards/memory-and-pooling.md](standards/memory-and-pooling.md) — 0 B per-frame GC.Alloc, pools, allocation bans
26. [standards/rendering-urp.md](standards/rendering-urp.md) — pipeline, URP settings, draw-call ladder, materials
27. [standards/physics-and-animation.md](standards/physics-and-animation.md) — timestep, colliders, queries, Animator
28. [standards/build-size-and-startup.md](standards/build-size-and-startup.md) — size budgets, `BuildSizeGate`, startup
29. [standards/project-settings.md](standards/project-settings.md) — pins, Play Mode options, IL2CPP, Build Profiles

### Multiplayer & services
30. [multiplayer/netcode-selection.md](multiplayer/netcode-selection.md) — library, topology, tick table, netcode record *(conditional: unity.multiplayer)*
31. [multiplayer/ngo-rules.md](multiplayer/ngo-rules.md) — NGO 2.13 state vs RPCs, prefabs, tick, late join *(conditional: unity.netcode=ngo)*
32. [multiplayer/fishnet-conventions.md](multiplayer/fishnet-conventions.md) — FishNet 4.7 SyncTypes vs RPCs *(conditional: unity.netcode=fishnet)*
33. [multiplayer/services-ugs.md](multiplayer/services-ugs.md) — sign-in, free tiers, rate limits, Sessions, Vivox *(conditional: any unity.ugs.\*)*
34. [multiplayer/dedicated-server-and-anticheat.md](multiplayer/dedicated-server-and-anticheat.md) — server build, anti-cheat *(conditional: unity.dedicated_server)*

### Platforms
35. [platforms/steam.md](platforms/steam.md) — Steamworks, AppId, lobbies, Steam Cloud, Deck *(conditional: unity.steam or unity.platform.steam)*
36. [platforms/mobile.md](platforms/mobile.md) — device floor, thermal and memory, store policy *(conditional: unity.platform.mobile)*
37. [platforms/console-notes.md](platforms/console-notes.md) — suspend/resume, users, saves *(conditional: unity.platform.console)*

### Operations
38. [standards/version-control.md](standards/version-control.md) — Git + LFS routes, Force Text, `.meta` hygiene, merges
39. [operations/ci-pipeline.md](operations/ci-pipeline.md) — one `build.yml`, jobs per trigger, `CiBuild.Build`
40. [operations/versioning-and-release.md](operations/versioning-and-release.md) — `BUILD_NUMBER`, build label, channels
41. [operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) — crash reporter, symbols, consent
42. [operations/live-ops.md](operations/live-ops.md) — Remote Config, kill switches, Cloud Code authority *(conditional: unity.ugs.remote-config, cloud-save, analytics, leaderboards or economy)*

### Development
43. [development/ai-rules.md](development/ai-rules.md) — per-task agent contract: layer decision, greps, context sync
44. [development/feature-checklist.md](development/feature-checklist.md) — definition of done for every change
45. [development/testing.md](development/testing.md) — UTF 1.9: EditMode first, naming, coverage, cadence
46. [development/profiling-workflow.md](development/profiling-workflow.md) — captures, before/after routine, triage

### Examples
47. [examples/feature-example.md](examples/feature-example.md) — crafting slice: SO → Sim → UI → net seam → tests
48. [examples/ui-toolkit-mvvm-screen.md](examples/ui-toolkit-mvvm-screen.md) — MVVM screen, runtime binding *(conditional: unity.ui in (uitk, mixed))*
49. [examples/netcode-adapter.md](examples/netcode-adapter.md) — adapters over a Sim session, late join *(conditional: unity.multiplayer)*

## Rules (summary)

- **Sim/View:** game rules live in the plain C# Sim (`noEngineReferences: true`); Views send intents and react to
  Sim events, never write or poll its state ([architecture/sim-view-separation.md](architecture/sim-view-separation.md)).
- **Ban list:** no `Find*`, `GetComponent` in Update, string `Invoke`/`SendMessage`, `Resources.Load`, public
  fields or per-frame `Instantiate`/`Destroy` ([standards/unity-patterns.md](standards/unity-patterns.md)).
- **Composition:** no singletons, static service locators or `DontDestroyOnLoad(`: dependencies are given
  ([architecture/dependency-injection.md](architecture/dependency-injection.md)) and persistence is `S_Persistent`
  ([architecture/scene-flow.md](architecture/scene-flow.md)).
- **Memory:** a gameplay frame allocates 0 B — no LINQ, string building, capturing lambda or `new` collection
  per frame; spawns come from pools ([standards/memory-and-pooling.md](standards/memory-and-pooling.md)).
- **Content is data:** items, enemies and tuning values are ScriptableObject assets; runtime never writes an SO
  and saves reference content by id ([standards/scriptable-object-data.md](standards/scriptable-object-data.md)).
- **Scenes:** every scene object is a prefab with root scale (1,1,1)
  ([standards/prefab-conventions.md](standards/prefab-conventions.md)); scenes load additively through
  `SceneFlowService` only ([architecture/scene-flow.md](architecture/scene-flow.md)).
- **Assets:** import settings come only from Presets ([standards/asset-pipeline.md](standards/asset-pipeline.md));
  every shader is SRP Batcher-compatible and `MaterialPropertyBlock` never touches a batched renderer
  ([standards/rendering-urp.md](standards/rendering-urp.md)).
- **UI:** one screen, one UI system; screen styles use theme tokens only, and only Presenters and ViewModels
  touch the Sim ([standards/ui.md](standards/ui.md)).
- **Evidence:** no performance claim, optimisation or budget change merges without before/after numbers on the
  reference device ([standards/performance-budgets.md](standards/performance-budgets.md)).
- **Multiplayer:** the server decides; a `NetworkBehaviour` is an adapter and clients send intents, never outcomes
  ([architecture/netcode-architecture.md](architecture/netcode-architecture.md)) *(conditional: unity.multiplayer)*

## Task routing (read-what-when)

Rows name file paths, never list numbers.

> Template note (delete on generation): a pruned doc's path leaves its row; a row with no path left is removed.

| Task | Read first (in order) |
|---|---|
| First task in this repo | [PROJECT_MAP.md](PROJECT_MAP.md) → [architecture/game-architecture.md](architecture/game-architecture.md) → [architecture/sim-view-separation.md](architecture/sim-view-separation.md) → [development/ai-rules.md](development/ai-rules.md) → [examples/feature-example.md](examples/feature-example.md) |
| New feature or gameplay system | [development/ai-rules.md](development/ai-rules.md) → [architecture/sim-view-separation.md](architecture/sim-view-separation.md) → [standards/state-machines-and-behavior.md](standards/state-machines-and-behavior.md) → [examples/feature-example.md](examples/feature-example.md) → [development/feature-checklist.md](development/feature-checklist.md) |
| New content type (ScriptableObject) | [standards/scriptable-object-data.md](standards/scriptable-object-data.md) → [standards/asset-pipeline.md](standards/asset-pipeline.md) → [standards/save-system.md](standards/save-system.md) |
| New UI screen | [standards/ui.md](standards/ui.md) → [standards/input.md](standards/input.md) → [standards/accessibility.md](standards/accessibility.md) → [standards/localization.md](standards/localization.md) → [examples/ui-toolkit-mvvm-screen.md](examples/ui-toolkit-mvvm-screen.md) |
| New scene or area | [architecture/scene-flow.md](architecture/scene-flow.md) → [standards/prefab-conventions.md](standards/prefab-conventions.md) → [standards/addressables-and-content.md](standards/addressables-and-content.md) → [standards/performance-budgets.md](standards/performance-budgets.md) |
| Multiplayer feature *(conditional: unity.multiplayer)* | [architecture/netcode-architecture.md](architecture/netcode-architecture.md) → [multiplayer/netcode-selection.md](multiplayer/netcode-selection.md) → [multiplayer/ngo-rules.md](multiplayer/ngo-rules.md) or [multiplayer/fishnet-conventions.md](multiplayer/fishnet-conventions.md) → [examples/netcode-adapter.md](examples/netcode-adapter.md) |
| Online service change *(conditional: any unity.ugs.\*)* | [multiplayer/services-ugs.md](multiplayer/services-ugs.md) → [operations/live-ops.md](operations/live-ops.md) → [operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) → [standards/save-system.md](standards/save-system.md) |
| Performance issue | [standards/performance-budgets.md](standards/performance-budgets.md) → [development/profiling-workflow.md](development/profiling-workflow.md) → [standards/memory-and-pooling.md](standards/memory-and-pooling.md) → [standards/rendering-urp.md](standards/rendering-urp.md) |
| Test gap | [development/testing.md](development/testing.md) → [architecture/sim-view-separation.md](architecture/sim-view-separation.md) → [development/feature-checklist.md](development/feature-checklist.md) |
| New platform or build target | [standards/project-settings.md](standards/project-settings.md) → [standards/build-size-and-startup.md](standards/build-size-and-startup.md) → [platforms/mobile.md](platforms/mobile.md), [platforms/console-notes.md](platforms/console-notes.md) or [platforms/steam.md](platforms/steam.md) → [operations/ci-pipeline.md](operations/ci-pipeline.md) |
| New package or editor upgrade | [standards/project-settings.md](standards/project-settings.md) → [standards/assemblies.md](standards/assemblies.md) → [PROJECT_MAP.md](PROJECT_MAP.md) |
| Release | [operations/versioning-and-release.md](operations/versioning-and-release.md) → [operations/ci-pipeline.md](operations/ci-pipeline.md) → [operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) → [standards/build-size-and-startup.md](standards/build-size-and-startup.md) |

---

Generated with altek-context v{{KIT_VERSION}} on {{GENERATED_DATE}}
