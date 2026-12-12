# Scene flow

Governs the runtime scene set, the one scene loader, loading screens and how Play Mode enters a scene.
Not covered here: prefab and hierarchy layout
([standards/prefab-conventions.md](standards/prefab-conventions.md)) and the Enter Play Mode setting itself
([standards/project-settings.md](standards/project-settings.md)).

## 1. Scene set

| Scene | Build Profile list | Holds | Loaded | Unloaded |
|---|---|---|---|---|
| `S_Persistent` | index 0 | `GameBootstrap` (composition root), services, `SceneFlowService`, loading screen, NetworkManager (multiplayer) | first, by the player | never |
| `S_MainMenu` | listed | title and menu screens | after boot; on return from a session | when a session starts |
| `S_<Area>_Environment` | listed or Addressable | static geometry, baked lighting, light probes, NavMesh data | additive, per area | when the area is left |
| `S_<Area>_Gameplay` | listed or Addressable | dynamic objects, spawn points, triggers | additive, with its environment | with its environment |
| `S_UI` | listed | HUD and in-session UI roots | additive, at session start | at session end |

- Scene files are `S_` + PascalCase in `Assets/_Project/Scenes/`. A destination is a `SceneSet` asset
  (ScriptableObject, Data layer): an ordered scene list plus the scene to activate. Code holds `SceneSet`
  references; scene-name and build-index literals (other than 0) never appear at call sites, and an editor
  check fails when a `SceneSet` names a missing scene.
- After loading a set, `SetActiveScene` activates its designated scene (`S_<Area>_Environment` for an
  area): the active scene supplies lighting settings (skybox, ambient) and receives objects instantiated
  without a parent. `S_Persistent` is never the active scene after boot.
- A scene never references objects in another scene (Unity does not serialize cross-scene references);
  scenes talk through services and events.

HARD RULE: `DontDestroyOnLoad(` appears in zero project files — persistence is `S_Persistent`, which is never
unloaded. A netcode `NetworkManager` that calls it internally is exempt; project code adds no call.

## 2. Boot

1. `SubsystemRegistration` resets run first (§6).
2. The player opens `S_Persistent`; `GameBootstrap.Awake` builds every service in one method — the
   composition root ([architecture/dependency-injection.md](architecture/dependency-injection.md); with a
   container, the root `LifetimeScope`).
3. Initialisation order is the statement order in `GameBootstrap`; Script Execution Order settings never
   order services.
4. `GameBootstrap` starts the app-flow state machine (`AppFlow`, Core). `AppFlow` holds its consent state
   while `IConsentService.HasAnswered` is false
   ([operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) §4), then requests the
   main-menu `SceneSet` — or, in the Editor, the scenes that were open (§5).

The startup-time budget lives in [standards/build-size-and-startup.md](standards/build-size-and-startup.md).

## 3. The one loader

`SceneFlowService` (Core, in `S_Persistent`) is the only type that touches scene APIs. Its only caller is
`AppFlow`, which follows the FSM contract in
[standards/state-machines-and-behavior.md](standards/state-machines-and-behavior.md); Views, presenters and
the Sim raise intents or events that `AppFlow` turns into transitions.

```csharp
namespace {{ROOT_NAMESPACE}}.Core
{
    public interface ISceneFlowService
    {
        bool IsTransitioning { get; }
        event Action<SceneSet> TransitionStarted;
        event Action<SceneSet> TransitionCompleted;

        // false (reason logged) while a transition runs: no queue, no overlap.
        Awaitable<bool> GoToAsync(SceneSet destination, CancellationToken ct);
    }
}
```

HARD RULE: only `SceneFlowService` calls `SceneManager.LoadSceneAsync`, `UnloadSceneAsync`, `SetActiveScene`,
Addressables scene APIs or a netcode scene manager; Views and the Sim never load scenes.

HARD RULE: `SceneManager.LoadScene(` and `LoadSceneMode.Single` never appear in runtime assemblies —
`Single` closes every open scene, `S_Persistent` included.

| Step | Transition sequence (normative order) |
|---|---|
| 1 | Refuse when `IsTransitioning`; otherwise raise `TransitionStarted` |
| 2 | Show the loading screen (in `S_Persistent`); switch input to the UI action map ([standards/input.md](standards/input.md)) |
| 3 | `Application.backgroundLoadingPriority = ThreadPriority.High` (up to 50 ms of main-thread integration per frame) |
| 4 | `UnloadSceneAsync` the outgoing set in reverse load order, awaiting each |
| 5 | `Resources.UnloadUnusedAssets()` once — unloading a scene does not free its assets |
| 6 | `LoadSceneAsync(name, LoadSceneMode.Additive)` per incoming scene in list order, then `SetActiveScene` |
| 7 | Await `ISceneRoot.InitializeAsync` of every loaded scene (§4) |
| 8 | `backgroundLoadingPriority = ThreadPriority.BelowNormal` (4 ms per frame) for in-session streaming; hide the loader; restore input; raise `TransitionCompleted` |

- Step 5 is the only point where [standards/memory-and-pooling.md](standards/memory-and-pooling.md) allows
  a forced `GC.Collect()`.
- `allowSceneActivation = false` stalls Unity's whole async-operation queue and freezes `progress` at 0.9:
  never hold it while another load or unload is issued; the loading bar shows `progress / 0.9`.
- Every scene the service loads is unloaded by the service; no additive scene outlives its `SceneSet`.

## 4. Scene entry points

- Every content scene has exactly one root-level component implementing `ISceneRoot` (Core);
  `SceneFlowService` finds it with `GetRootGameObjects()` + `TryGetComponent`, never with `Find*`.
- `InitializeAsync` receives the typed `SceneContext` built by the composition root (named properties, no
  `Get<T>()`, no `ISceneFlowService`). With a DI container the scene holds a child `LifetimeScope` parented
  to the root scope instead ([architecture/dependency-injection.md](architecture/dependency-injection.md)).
- Content scenes hold no services and no copies of persistent objects; "create it if missing" guards are
  forbidden.

```csharp
public interface ISceneRoot            // {{ROOT_NAMESPACE}}.Core; one MonoBehaviour per content scene
{
    Awaitable InitializeAsync(SceneContext context, CancellationToken ct);
}
```

## 5. Play any scene from the Editor

- Pressing Play in a content scene boots through `S_Persistent`: an editor script in
  `{{ROOT_NAMESPACE}}.Editor` sets `EditorSceneManager.playModeStartScene` to `S_Persistent` and stores the
  open scene paths in `SessionState`; `GameBootstrap` (inside `#if UNITY_EDITOR`) loads those scenes
  through `SceneFlowService` instead of the main menu.
- Every `SceneSet` has one PlayMode smoke test that loads it through `SceneFlowService` and fails on any
  error log or missing reference ([development/testing.md](development/testing.md)).

## 6. Play Mode without domain reload

Domain reload is recommended off since 2019.3 and is off by default for new projects from 6.6; 6.3 LTS
still reloads by default, so the project sets the option explicitly
([standards/project-settings.md](standards/project-settings.md)). Statics then survive between sessions.

HARD RULE: every static field that is not `const` or an immutable `static readonly` value, and every static
event, is reset in a `[RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]`
method of the same class.

```csharp
public static class TransitionLog
{
    static int s_count;
    public static event Action<string> Logged;

    [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
    static void ResetStatics() { s_count = 0; Logged = null; }
}
```

- `SubsystemRegistration` runs before `AfterAssembliesLoaded`, `BeforeSplashScreen`, `BeforeSceneLoad` and
  `AfterSceneLoad`; a reset never moves to a later load type.
- State that must survive a transition lives in an `S_Persistent` service instance, never in a static.

<!-- IF:unity.addressables -->
## 7. Addressable scenes

- `S_Persistent` is never Addressable. Content scenes become Addressable only under the adoption triggers of
  [standards/addressables-and-content.md](standards/addressables-and-content.md), which owns groups and labels.
- Load with `Addressables.LoadSceneAsync(key, LoadSceneMode.Additive)`; `SceneFlowService` keeps the
  `AsyncOperationHandle<SceneInstance>` and unloads with `Addressables.UnloadSceneAsync(handle)` — never
  `SceneManager.UnloadSceneAsync`, so the system that took the reference releases it.
- An Addressable scene is not in the Build Profile scene list: a scene ships one way.
- `activateOnLoad: false` stalls the queue exactly like `allowSceneActivation = false` (§3).
<!-- /IF -->

<!-- IF:unity.multiplayer -->
## 8. Scenes in a network session

HARD RULE: from session start to session end, scenes load and unload only through the netcode scene manager,
called by `SceneFlowService` on the server or host; plain `SceneManager` and Addressables scene loads are
forbidden because they do not synchronise to connected clients.

- NGO: `NetworkManager.SceneManager.LoadScene(name, LoadSceneMode.Additive)` and `UnloadScene(scene)`, server
  or host only. FishNet: `SceneManager.LoadGlobalScenes` / `LoadConnectionScenes` with `SceneLoadData`.
  Other netcodes: their scene manager, recorded in PROJECT_MAP.md.
- Clients never call scene APIs during a session; they follow the server's scene events and run each
  scene's `ISceneRoot.InitializeAsync` locally. Menus before and after a session use §3 unchanged.
- Late join into an additive scene set is part of the manual host + late-join Multiplayer Play Mode check
  ([architecture/netcode-architecture.md](architecture/netcode-architecture.md) §6).
<!-- /IF -->

## Anti-patterns

- `DontDestroyOnLoad(` — put the object in `S_Persistent`.
- `SceneManager.LoadScene(`, `LoadSceneMode.Single` — additive async load through `SceneFlowService`.
- `SceneManager.` scene calls or `Addressables.LoadSceneAsync(` outside `SceneFlowService` — raise an intent
  that `AppFlow` handles.
- `LoadSceneAsync(3` or a scene-name string at a call site — a `SceneSet` reference.
- `allowSceneActivation = false` held while another load or unload runs — activate first.
- `if (instance == null)` "create if missing" guards or manager prefabs copied into content scenes —
  `S_Persistent`.
- `GameObject.Find(` / `FindFirstObjectByType(` to reach another scene — `ISceneRoot` plus services.
- A `static` field or `static event` without a `SubsystemRegistration` reset — add the reset method.
- A transition without `Resources.UnloadUnusedAssets()` — memory grows with every area change.

## Sources

- Unity Scripting API 6.3 — Object.DontDestroyOnLoad — https://docs.unity3d.com/6000.3/Documentation/ScriptReference/Object.DontDestroyOnLoad.html
- Unity Manual 6.3 — Configurable Enter Play Mode — https://docs.unity3d.com/6000.3/Documentation/Manual/configurable-enter-play-mode.html
- Unity Manual 6.6 — Configurable Enter Play Mode — https://docs.unity3d.com/6000.6/Documentation/Manual/configurable-enter-play-mode.html
- Unity Manual 6.3 — Domain reloading — https://docs.unity3d.com/6000.3/Documentation/Manual/domain-reloading.html
- NGO 2.13 — Using NetworkSceneManager — https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@2.13/manual/basics/scenemanagement/using-networkscenemanager.html
- FishNet — SceneManager component — https://fish-networking.gitbook.io/docs/fishnet-building-blocks/components/managers/scenemanager
- Addressables 4.0 — Changelog — https://docs.unity3d.com/Packages/com.unity.addressables@4.0/changelog/CHANGELOG.html

See also: [architecture/folder-structure.md](architecture/folder-structure.md) ·
[architecture/dependency-injection.md](architecture/dependency-injection.md) ·
[standards/prefab-conventions.md](standards/prefab-conventions.md) ·
[standards/project-settings.md](standards/project-settings.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[standards/state-machines-and-behavior.md](standards/state-machines-and-behavior.md)
