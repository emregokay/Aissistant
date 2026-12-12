# Game Architecture — Layers and Patterns

Governs the layer model (Sim, Data, Core, View, UI, Net), the direction of every dependency, the service
budget and composition root, and the catalog of sanctioned design patterns. It is NOT the Sim/View contract
([architecture/sim-view-separation.md](architecture/sim-view-separation.md)), the asmdef mechanics
([standards/assemblies.md](standards/assemblies.md)) or injection wiring
([architecture/dependency-injection.md](architecture/dependency-injection.md)).

## Layers

| Layer | Assembly | Holds | May reference |
|---|---|---|---|
| Sim | `{{ROOT_NAMESPACE}}.Sim` | game rules, economy, state machines, AI decisions, session state — plain C# | no project assembly (engine-free, see sim-view-separation) |
| Data | `{{ROOT_NAMESPACE}}.Data` | ScriptableObject definition classes, their assets, definition → Sim conversion | Sim |
| Core | `{{ROOT_NAMESPACE}}.Core` | services (save, audio, scene flow, input), `SimDriver`, the interfaces the root binds | Sim, Data |
| View | `{{ROOT_NAMESPACE}}.View` | MonoBehaviours: presentation, animation/VFX/audio bridges, input forwarding | Sim, Data, Core |
| UI | `{{ROOT_NAMESPACE}}.UI` | screens, presenters, view-models | Sim, Data, Core |
| Net | `{{ROOT_NAMESPACE}}.Net` | netcode adapters — multiplayer projects only | Sim, Data, Core |
| App | `{{ROOT_NAMESPACE}}.App` | the composition root only (`GameBootstrap` / `RootLifetimeScope`) | every project assembly; referenced by none |

HARD RULE: every dependency points toward Sim, and the Sim assembly references no other project assembly. A
reference that is not in the table above is a PR reject.

- This table is the single source of the layer graph; [standards/assemblies.md](standards/assemblies.md) turns
  it into asmdef references and adds the Editor and test assemblies, which sit outside the stack.
- Sim never references Data: definitions derive from `ScriptableObject`, which the engine-free Sim cannot
  compile against. Data either converts each definition into a Sim-declared POCO or implements a Sim-declared
  interface — one of the two per project, recorded in [PROJECT_MAP.md](PROJECT_MAP.md) and governed by
  [standards/scriptable-object-data.md](standards/scriptable-object-data.md).
- Core never references View, UI or Net: it reaches scene content through interfaces it declares
  (`ISceneRoot`, see [architecture/dependency-injection.md](architecture/dependency-injection.md)). App is
  the only assembly that sees every layer; it binds View, UI, Net and `Platform.<X>` implementations to
  Core and Sim interfaces, and no assembly references it.
- View, UI and Net are siblings: they never reference each other and meet only through Sim events, Sim
  interfaces and Core services.
- GameObjects or Entities: [architecture/ecs-decision.md](architecture/ecs-decision.md) decides; the layer
  split holds in both worlds.
- Sub-assemblies sit inside a row: `{{ROOT_NAMESPACE}}.Sim.Jobs` (Burst jobs behind Sim interfaces) and the
  adapter asmdefs `.Platform.<X>`, `.Net.<X>`, `.Net.Server` (Net-row references, reached only through the
  Core or Sim interfaces they implement). Their references and `defineConstraints`:
  [standards/assemblies.md](standards/assemblies.md).

## Where code goes

| The code… | Layer |
|---|---|
| decides an outcome or changes game state (damage, price, win/lose, AI choice, unlock) | Sim |
| is a tuning number, a content definition or a list a designer edits | Data asset |
| calls a Unity or platform API on behalf of ≥ 2 features (file IO, scene loading, audio mixer, SDK) | Core service |
| renders, animates, plays audio or reads raw input for one object | View |
| builds or operates a screen | UI |
| serializes, sends or receives game state over the network | Net |

HARD RULE: every line that decides a game outcome lives in Sim. A branch in View, UI, Net or Core that decides
an outcome ("just a small check") moves to Sim in the same PR.

- Tuning numbers are never literals in gameplay code; they are fields of a Data asset.
- "Cannot be tested without a scene" is a layer-violation signal: Sim rules run as EditMode `[Test]`s in
  milliseconds ([development/testing.md](development/testing.md)).

## Services and the composition root

- A service is a long-lived capability wrapping Unity or platform APIs for ≥ 2 features (kit heuristic):
  `ISaveService`, `ISceneFlowService`, `IAudioService`, `IInputService`; one consumer means a feature class.
- Consumers depend on the service interface; the implementation is chosen once, in the composition root.
- Services execute, they never decide: a service method that chooses an outcome moves to Sim.
- Budget: ≤ 15 services (kit heuristic). The 16th service re-runs the container decision in
  [architecture/dependency-injection.md](architecture/dependency-injection.md).

HARD RULE: exactly one composition root per process — `GameBootstrap` (no container) or `RootLifetimeScope`
(container) in the `{{ROOT_NAMESPACE}}.App` assembly and the `S_Persistent` scene. No other code constructs a service.

- The root builds in one written order: config assets → platform adapters → services → Sim session → first
  content scene. Boot and scene order: [architecture/scene-flow.md](architecture/scene-flow.md).
- Sim state has one root per play session, `GameSession`, which owns every Sim system; state changes only
  through its intent methods ([architecture/sim-view-separation.md](architecture/sim-view-separation.md)).
- "Every manager is a singleton" is banned; the ban and its greps live in
  [architecture/dependency-injection.md](architecture/dependency-injection.md).

## Pattern catalog

The sanctioned set follows Unity's *Design Patterns (Unity 6)* course. Use a pattern when its trigger holds,
place it in the listed layer, and follow its owner doc.

| Pattern | Use when | Lives in · artifact | Owner |
|---|---|---|---|
| Observer | a Sim change must reach listeners the Sim must not know (View, UI, audio, telemetry) | Sim `event Action<T>`; ScriptableObject event channel only at scene/system boundaries | [standards/events-and-messaging.md](standards/events-and-messaging.md) |
| State | an object has modes that allow different actions or react differently to the same input | Sim `IState` (`Enter`/`Tick`/`Exit`) + one transition table; Unity Behavior graph for designer-authored AI | [standards/state-machines-and-behavior.md](standards/state-machines-and-behavior.md) |
| Command | an action must be queued, logged, replayed, undone or sent over the network | Sim intent method with value arguments; `(tick, intent)` log | [architecture/sim-view-separation.md](architecture/sim-view-separation.md) |
| Object pool | a View object is spawned and despawned during gameplay (projectiles, VFX, damage numbers) | `UnityEngine.Pool.ObjectPool<T>` owned by the spawning factory | [standards/memory-and-pooling.md](standards/memory-and-pooling.md) |
| MVP / MVVM | every screen: uGUI → MVP presenter; UI Toolkit → MVVM with runtime data binding | one `…Presenter` or `…ViewModel` per screen in UI; this project: {{UI_SYSTEM}} | [standards/ui.md](standards/ui.md) |
| Factory | creation needs a definition, dependencies and wiring (definition → Sim object + View prefab) | `…Factory` in Core or View; the only code that pairs `Instantiate` with `Initialize` | this doc |
| Strategy | ≥ 2 interchangeable algorithms serve one decision (targeting, damage, pricing) and content picks one | Sim interface + one class per variant; the definition asset names the variant | this doc |
| Flyweight | many instances share one immutable definition (item, enemy type, tile) | definition asset or Sim POCO shared by reference; per-instance state in Sim | [standards/scriptable-object-data.md](standards/scriptable-object-data.md) |
| Dirty flag | a derived value costs more to recompute than to check and is read more often than its inputs change | `_isDirty` set by the mutating method, cleared by the single recompute point (once per tick or frame) | this doc |

- Name the role in the type: `…State`, `…Presenter`, `…ViewModel`, `…Factory`, `…Pool`.
- `Instantiate(` appears only inside factories and pools; spawn-in-loop bans live in
  [standards/unity-patterns.md](standards/unity-patterns.md).
- Strategy selection is data: the definition asset stores the variant; no `switch` over content type in
  View or UI code.
- A pattern outside this catalog needs a PR note that names the problem and why no catalog entry fits.
- Banned patterns: Singleton and static service locator
  ([architecture/dependency-injection.md](architecture/dependency-injection.md)), a global "publish
  everything" event bus ([standards/events-and-messaging.md](standards/events-and-messaging.md)), and a
  `GameManager` that mixes rules, scene references and UI calls.

## Why the split is enforced

- Tests: Sim rules are EditMode tests that need no scene, no Play mode and no frame loop.
- Multiplayer: the authoritative Sim runs where authority lives; without the split, netcode cannot be added
  later. Single-player is the same Sim with no network layer loaded.
<!-- IF:unity.multiplayer -->
- Authority model and adapter rules:
  [architecture/netcode-architecture.md](architecture/netcode-architecture.md).
<!-- /IF -->

## Anti-patterns

- `using UnityEngine;` in a Sim file — put the engine call behind a Sim-declared port.
- The Sim asmdef `"references"` naming `{{ROOT_NAMESPACE}}.Data`, `.Core`, `.View` or `.UI` — invert the
  dependency (Data implements or fills Sim types).
- Outcome checks such as `if (gold >= price)` in `*View.cs`, `*Presenter.cs`, `*ViewModel.cs` or `*Adapter.cs`
  — move the rule to Sim; the View reacts to the Sim event.
- A `GameManager` / `*Manager` MonoBehaviour holding rules, scene references and UI calls — split it into a
  Sim system, a service and Views.
- Balance numbers as `const` or literals in gameplay code — a Data asset field.
- `Instantiate(` outside a `…Factory` or pool — route the spawn through the factory.
- A service with one consumer, or one that decides outcomes — fold it into the feature; move the rule to Sim.
- A `switch` over item or enemy type in View code to pick behaviour — a Strategy the definition names.
- `public static … Instance` — [architecture/dependency-injection.md](architecture/dependency-injection.md).

## Sources

- Unity Learn — Design Patterns (Unity 6): https://learn.unity.com/course/design-patterns-unity-6
- Unity — Level up your code with game programming patterns (e-book): https://unity.com/resources/level-up-your-code-with-game-programming-patterns
- Unity — Architect game code with ScriptableObjects: https://unity.com/how-to/architect-game-code-scriptable-objects
- Unity Manual 6.3 — Assembly definitions: https://docs.unity3d.com/6000.3/Documentation/Manual/assembly-definition-files.html
- Meszaros, xUnit Test Patterns — Humble Object: http://xunitpatterns.com/Humble%20Object.html
- Unity Manual 6.3 — Edit Mode vs Play Mode tests: https://docs.unity3d.com/6000.3/Documentation/Manual/test-framework/edit-mode-vs-play-mode-tests.html

See also: [architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[architecture/dependency-injection.md](architecture/dependency-injection.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md) ·
[architecture/folder-structure.md](architecture/folder-structure.md) ·
[standards/assemblies.md](standards/assemblies.md) ·
[standards/unity-patterns.md](standards/unity-patterns.md)
