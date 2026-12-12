# Dependency Injection

Governs how objects receive their dependencies: the container decision, manual composition, container scopes
and entry points, the ScriptableObject-reference alternative and the singleton / service-locator ban. Layers
and the one-composition-root rule: [architecture/game-architecture.md](architecture/game-architecture.md);
scene load order: [architecture/scene-flow.md](architecture/scene-flow.md).

## Decision

This project: `{{DI_CONTAINER}}`. Unity ships no first-party container; its own guidance is a ScriptableObject
reference instead of a singleton.

| Option | Status (verified 2026) | Pick when |
|---|---|---|
| None — manual composition root | kit default | fewer than 2 criteria below hold |
| VContainer | 1.19.0 (2026-07-01): `LifetimeScope` hierarchy, `IStartable`/`ITickable`/`IAsyncStartable` entry points, IL2CPP source generator; "5–10× faster than Zenject" and zero-allocation resolve are self-reported | ≥ 2 criteria hold — default container |
| Reflex | 14.3.1 (2026-06-18), tracks Unity 6.5+ | ≥ 2 criteria hold and the team prefers its API; every rule below applies |
| Zenject / Extenject | Extenject not archived (last push 2026-08-04, 37 open issues); no release cadence verified | existing projects only — no new adoption |

Adopt a container when ≥ 2 of these hold (kit heuristic):

| # | Criterion |
|---|---|
| 1 | > 15 services in the composition root |
| 2 | ≥ 2 scenes that need different service sets |
| 3 | multiplayer client/server composition (one codebase composes client, host and server) |
| 4 | entry points that need ordered `IStartable` / `ITickable` lifecycles |

- A change of choice updates the "This project" line above and the package table in
  [PROJECT_MAP.md](PROJECT_MAP.md); re-check the criteria in every PR that adds a service or a scene.
- A switch (none → container, or container → container) touches only composition roots, scene roots and
  factories. A switch that needs Sim or View edits exposes a violation of the rules below.

HARD RULE: no singletons and no static service locator in project code — no `static … Instance`, no static
registry such as `ServiceLocator.Get<T>()` — with or without a container.

HARD RULE: Sim code never references a container — no `VContainer`, `Reflex` or `Zenject` namespace and no
`[Inject]` in `{{ROOT_NAMESPACE}}.Sim`. Containers build Sim objects through their constructors.

## Injection styles

| Consumer | Receives dependencies through | Forbidden |
|---|---|---|
| Sim class, plain C# service | constructor parameters (interfaces, config POCOs) | property or field injection, attributes |
| MonoBehaviour (View, presenter) | `Initialize(...)` called by its scene root, or an `[Inject]` method (container) | `Find*` lookups, statics, `[Inject]` fields or properties |
| Prefab spawned at runtime | its `…Factory`: `Instantiate`, then `Initialize(...)` (or the container's instantiate) | a spawned object locating its services itself |
| Designer-tuned config | ScriptableObject reference assigned in the Inspector | runtime writes to the asset |

HARD RULE: dependencies are given, never pulled, and a View receives only the dependencies it uses — never
`GameServices`, an `IObjectResolver` or any other container handle.

## Without a container (default)

- `GameBootstrap` (assembly `{{ROOT_NAMESPACE}}.App`) in `S_Persistent` is the composition root: it builds every service once, in a written order,
  into a typed, immutable `GameServices` aggregate that is never stored in a static.
- Each content scene has exactly one `ISceneRoot` component on a root GameObject; `SceneFlowService` awaits
  its `InitializeAsync(SceneContext, ct)` before the loading screen hides
  ([architecture/scene-flow.md](architecture/scene-flow.md) §4). `SceneContext` is the typed, scene-facing
  subset of `GameServices` (no `ISceneFlowService`); the scene root hands each View only what it uses.
- `GameBootstrap.Update` is the one `Update` that drives game logic; it calls
  `SimDriver.Advance(Time.deltaTime)` as defined in
  [architecture/sim-view-separation.md](architecture/sim-view-separation.md).

```csharp
// {{ROOT_NAMESPACE}}.Core — manual composition
// ISceneRoot (one per content scene, awaited by SceneFlowService): architecture/scene-flow.md §4

public sealed class GameServices                   // typed aggregate: no Get<T>(), never static
{
    public GameServices(ISaveService save, ISceneFlowService sceneFlow, GameSession session, SimDriver driver)
    { Save = save; SceneFlow = sceneFlow; Session = session; Driver = driver; }
    public ISaveService Save { get; }
    public ISceneFlowService SceneFlow { get; }
    public GameSession Session { get; }
    public SimDriver Driver { get; }
}

public sealed class GameBootstrap : MonoBehaviour   // S_Persistent only
{
    [SerializeField] private GameConfig _config;    // ScriptableObject reference, not a singleton
    private GameServices _services;
    private void Awake() { /* build services in the written order, then load the first scene */ }
    private void Update() => _services.Driver.Advance(Time.deltaTime);
}
```

## With a container

- Scopes: one `RootLifetimeScope` in `S_Persistent` plus one child scope per content scene, parented to the
  root. A scene scope registers only that scene's objects (services stay in the root) and lives in the
  assembly of that scene's Views, so Core never references View or UI.
- Lifetimes: `Lifetime.Singleton` (one instance per container — not the banned static singleton) for services
  and the Sim session, `Lifetime.Scoped` for scene objects, `Lifetime.Transient` only for stateless helpers.
- Entry points are plain C# classes registered as `IStartable`, `ITickable` or `IAsyncStartable`, never
  MonoBehaviours; one `ITickable` entry point calls `SimDriver.Advance(Time.deltaTime)`.
- Constructor injection for plain C#; `[Inject]` method injection for MonoBehaviours; field and property
  injection are forbidden.
- Resolve at scope build time. `Resolve<` appears only in the composition root and in `…Factory` classes, with
  ≤ 5 call sites outside the root (kit heuristic).
- Async initialization (asset preload, `UnityServices.InitializeAsync()`) runs in `IAsyncStartable` and
  honours its `CancellationToken` ([standards/async.md](standards/async.md)).
<!-- IF:unity.di=vcontainer -->
- IL2CPP builds enable VContainer's source generator.

```csharp
// {{ROOT_NAMESPACE}}.Core — root scope in S_Persistent
public sealed class RootLifetimeScope : LifetimeScope
{
    [SerializeField] private GameConfig _config;
    protected override void Configure(IContainerBuilder builder)
    {
        builder.RegisterInstance(_config);
        builder.Register<ISaveService, SaveService>(Lifetime.Singleton);
        builder.Register<GameSession>(Lifetime.Singleton);
        builder.Register<SimDriver>(Lifetime.Singleton).WithParameter("dt", 0.02f); // or 1 / net tick
        builder.RegisterEntryPoint<SimTicker>();         // ITickable: driver.Advance(Time.deltaTime)
    }
}
```
<!-- /IF -->
<!-- IF:unity.di=zenject -->
- Zenject is legacy here: new code follows the injection-style table, `using Zenject;` stays inside installer
  classes, and a migration to VContainer is its own planned change — never mixed into a feature PR.
<!-- /IF -->

## ScriptableObject references, statics, tests

- Shared configuration and designer-wired event channels are ScriptableObject assets referenced in the
  Inspector — Unity's replacement for singletons; asset rules:
  [standards/scriptable-object-data.md](standards/scriptable-object-data.md).
- A ScriptableObject asset never holds a service instance or runtime state; a "system" asset (Hipple-style)
  complements the composition root and the container, it never replaces them.
- Third-party static entry points (netcode managers, platform SDK clients) are called only inside one adapter
  class that implements a project interface; consumers receive that interface by injection.
- A static that must exist (a native callback handle inside an adapter) is reset in
  `[RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]` because domain reload is
  off ([standards/project-settings.md](standards/project-settings.md)).
- EditMode tests build Sim objects and services with `new` and fakes — no container in unit tests. One
  PlayMode smoke test loads `S_Persistent` and asserts that the composition root completes without an
  exception ([development/testing.md](development/testing.md)).

## Anti-patterns

- `public static … Instance`, `static … _instance`, `ServiceLocator.`, `Services.Get<` — composition root plus
  injection.
- `FindObjectOfType<`, `FindFirstObjectByType<`, `FindAnyObjectByType<` used to obtain a dependency —
  `Initialize(...)` or an `[Inject]` method; the wider ban list lives in
  [standards/unity-patterns.md](standards/unity-patterns.md).
- `[Inject]` on a field or property — constructor or `[Inject]` method.
- `using VContainer;`, `using Reflex`, `using Zenject;` in a Sim file — Sim knows no container.
- `Resolve<` in View, UI or Sim code — constructor or method injection, or a `…Factory`.
- `using Zenject;` in a new project or a new feature — VContainer or Reflex per the decision table.
- `DontDestroyOnLoad(` on a service holder — services live in `S_Persistent`
  ([architecture/scene-flow.md](architecture/scene-flow.md)).
- `GameServices` passed into a View, or stored in a static field — pass the single dependencies.
- A ScriptableObject whose fields are assigned at runtime to share service instances — inject the interface.

## Sources

- VContainer README and releases (1.19.0): https://github.com/hadashiA/VContainer
- Reflex releases (14.3.1): https://github.com/gustavopsantos/Reflex/releases
- Extenject repository: https://github.com/Mathijs-Bakker/Extenject
- Unity — Architect game code with ScriptableObjects: https://unity.com/how-to/architect-game-code-scriptable-objects
- Ryan Hipple — Game Architecture with Scriptable Objects (Unite Austin 2017): https://www.youtube.com/watch?v=raQ3iHhE_Kk
- Unity Manual 6.3 — Domain reloading: https://docs.unity3d.com/6000.3/Documentation/Manual/domain-reloading.html
- Unity Manual 6.6 — Configurable Enter Play Mode: https://docs.unity3d.com/6000.6/Documentation/Manual/configurable-enter-play-mode.html

See also: [architecture/game-architecture.md](architecture/game-architecture.md) ·
[architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md) ·
[standards/scriptable-object-data.md](standards/scriptable-object-data.md) ·
[standards/async.md](standards/async.md) · [standards/project-settings.md](standards/project-settings.md)
