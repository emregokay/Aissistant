# Sim / View Separation (Humble Object)

Governs the contract between the Sim (plain C# rules and state) and the Unity-facing side (Core, View, UI,
Net): what the Sim may reference, how intents go in and events come out, and how time, randomness and replay
work. Layer map and pattern catalog: [architecture/game-architecture.md](architecture/game-architecture.md);
asmdef flags: [standards/assemblies.md](standards/assemblies.md).

## Contract

| Direction | Channel | Carries | Never |
|---|---|---|---|
| View → Sim | public intent method on a Sim object (`Craft(actorId, recipeId)`), directly or via a command interface | values: ids, numbers, enums, structs | writing Sim fields or collections; Unity types or delegates as arguments |
| Sim → View | C# event with a `readonly struct` payload; read-only state interfaces | data only | the Sim holding View references or calling back into presentation |
| Driver → Sim | `Tick(float dt)` called by `SimDriver` in Core | the fixed step | `Update()` logic inside the Sim; `Time.*` reads |
| Sim → engine | port interface declared in Sim, implemented in Core or View (`IClock`, `INavPaths`) | queries and results as values | `UnityEngine.Physics`, `NavMesh` or `Time` calls from the Sim |

HARD RULE: the Sim assembly (`{{ROOT_NAMESPACE}}.Sim`, asmdef `"noEngineReferences": true`) compiles without
`UnityEngine`. Its only permitted references are `Unity.Mathematics` and engine-free .NET libraries listed in
[PROJECT_MAP.md](PROJECT_MAP.md).

HARD RULE: the View side reaches the Sim only through public intent methods and learns about changes only
through Sim events and read-only state; it never assigns a Sim field or mutates a Sim collection.

## Sim side

- Sim types are plain `sealed` C# classes built with `new`; every dependency (config POCO, `IRandom`,
  `IClock`, ports) arrives through the constructor, so an EditMode test builds one in one line.
- `Unity.Mathematics` (1.3 on 6000.3) is allowed without its `Vector3` conversion members;
  `Unity.Collections`, `Unity.Burst` and `Unity.Jobs` stay out — Burst jobs live in a sibling assembly
  ([architecture/ecs-decision.md](architecture/ecs-decision.md)).
- Read-only state is exposed as interfaces (`IReadOnlyList<T>`, `IReadOnlyInventory`), never as the mutable
  collection.
- Events are immutable data: a `readonly struct` payload named in the past tense (`ItemCrafted`) carrying the
  tick number and naming content by its string id
  ([standards/scriptable-object-data.md](standards/scriptable-object-data.md)) — no delegates, no Unity
  types, no reference to a mutable Sim object — that renders as one log line
  ([standards/events-and-messaging.md](standards/events-and-messaging.md) owns payload shapes).
- Every public mutating method is an intent whose arguments are values, so the call can be logged as
  `(tick, intent)` and replayed. It returns an `IntentResult`; a rejection carries a reject code, is logged
  and changes nothing.
- Engine capabilities the rules need (physics queries, nav paths, wall clock) are ports: an interface
  declared in Sim, implemented by an adapter in Core or View, injected through the constructor.
- A Sim feature is done when EditMode `[Test]`s build it with `new` and a seeded `IRandom` — no scene, no
  `[UnityTest]` ([development/testing.md](development/testing.md)).

HARD RULE: the Sim holds no static mutable state — only `const` and `static readonly` immutable values. Two
sessions (a test and a replay, or two server matches) must run side by side in one process.

HARD RULE: the Sim never waits for presentation. A decision is final at the tick it is made; when the design
needs a beat (an animation must finish first), the Sim models it as a state with a duration in ticks or as an
explicit intent such as `ConfirmResult()`.

## View side (the humble shell)

- A View collects input → calls one intent; receives a Sim event → animates, plays audio, updates UI. It
  holds no branch that decides a game outcome, and `Update` holds no gameplay arithmetic.
- Dependencies arrive through `Initialize(...)` or an `[Inject]` method; a View never pulls a Sim object with
  `Find*` or a static ([architecture/dependency-injection.md](architecture/dependency-injection.md)).
- A View reads Sim state only in `Initialize`, inside a Sim event handler, or per frame to interpolate a
  continuous value (position, fill bar). Per-frame polling of discrete state (score, inventory, flags) is
  forbidden — subscribe to the event.
- Coroutines, tweens and `Awaitable` in Views are presentation only; they never call an intent on a timer to
  advance a rule — rule timing is counted in Sim ticks.

## Time: Tick and SimDriver

- The Sim advances only in `Tick(float dt)`. `dt` is fixed: 0.02 s (50 Hz, Unity's default Fixed Timestep)
  unless a network tick applies.
- `SimDriver` (Core) is the only caller of `Tick`. It adds `Time.deltaTime` to an accumulator clamped to
  0.25 s (Unity's own `Time.maximumDeltaTime` default is 1/3 s), so one frame runs ≤ 12 ticks at 50 Hz;
  clamped-away time is dropped and logged as `SIM_SLOWDOWN` instead of spiralling.
- A project whose rules consume PhysX results every step drives `Tick` from `FixedUpdate` with
  `Time.fixedDeltaTime` instead. One mode per project, recorded in [PROJECT_MAP.md](PROJECT_MAP.md);
  timestep settings: [standards/physics-and-animation.md](standards/physics-and-animation.md).
- Continuous visuals interpolate between the last two ticked values with `SimDriver.Alpha`
  (accumulator / dt); camera and UI animation use unscaled real time.
- Wall-clock needs (offline progress, daily timers) read the injected `IClock`.

HARD RULE: `Time.*`, `DateTime.Now`, `DateTime.UtcNow`, `Stopwatch`, `UnityEngine.Random` and `System.Random`
never appear in Sim code.

```csharp
// {{ROOT_NAMESPACE}}.Sim — asmdef "noEngineReferences": true
public interface IRandom { int NextInt(int min, int maxExclusive); float NextFloat(); uint State { get; } }
public interface IClock { DateTime UtcNow { get; } }          // wall clock only; game time is ticks

public readonly struct IntentResult                            // returned by every intent method
{
    public IntentResult(bool accepted, string rejectCode) { Accepted = accepted; RejectCode = rejectCode; }
    public bool Accepted { get; }
    public string RejectCode { get; }                           // "CRAFT_…", "INTERACT_…"; null when accepted
}

public readonly struct ItemCrafted                             // event payload: data, no behaviour
{
    public readonly int Tick, ActorId, Count;
    public readonly string RecipeId;                            // content by string id, never an asset
    public ItemCrafted(int tick, int actorId, string recipeId, int count)
    { Tick = tick; ActorId = actorId; RecipeId = recipeId; Count = count; }
}

public sealed class CraftingSystem                             // owned by GameSession
{
    public event Action<ItemCrafted> Crafted;                   // Sim → View
    public CraftingSystem(IReadOnlyDictionary<string, RecipeData> recipes, IRandom random) { }
    public IntentResult Craft(int actorId, string recipeId) => default;   // intent; every rule lives here
    public void Tick(float dt) { }                              // called only through SimDriver
}

// {{ROOT_NAMESPACE}}.Core — the only caller of GameSession.Tick
public sealed class SimDriver
{
    public const float MaxAccumulated = 0.25f;                  // seconds
    public SimDriver(GameSession session, float dt) { }         // dt: 0.02f or 1 / network tick
    public float Alpha { get; }                                 // accumulator / dt, for interpolation
    public void Advance(float frameDt) { }                      // once per frame with Time.deltaTime
}
```

## Randomness

- Every Sim system receives its own `IRandom`. The default implementation, `SeededRandom`, wraps
  `Unity.Mathematics.Random` (xorshift; seed ≠ 0; its whole state is one `uint`, which snapshots store).
- Streams derive from one base seed, `Random.CreateFromIndex(baseSeed ^ systemId)` with `baseSeed ≠ 0`,
  kept in the save and match header ([standards/save-system.md](standards/save-system.md)).
- `System.Random` is rejected because it exposes no state to snapshot or restore mid-stream;
  `UnityEngine.Random` is one global stream shared by every caller.
- Tests pass a fixed seed (`new SeededRandom(42)`); a flaky test is a defect.

## Replay and determinism

- A replay is a header (build id, `Packages/packages-lock.json` hash, base seed, tick rate) plus the ordered
  `(tick, intent)` log. The Sim is re-driven from intents only — never from recorded events or state.
- The project declares one determinism tier in [PROJECT_MAP.md](PROJECT_MAP.md):

| Tier | Needed for | Sim obligations beyond this contract | Engine settings |
|---|---|---|---|
| `none` (default) | single-player; server-authoritative netcode whose prediction reconciles from server state | seeded `IRandom`, fixed `dt` | — |
| `same-binary` | replays and bug repro on one build and platform | no Burst `FloatMode.Fast`; PhysX Enhanced Determinism with a deterministic actor insertion order | [standards/physics-and-animation.md](standards/physics-and-animation.md) |
| `cross-platform` | input-only prediction or rollback across x64 and ARM64 | all Sim float math in Burst-compiled jobs or systems (sibling assembly) with `FloatMode.Deterministic`, 64-bit only; no managed float math; Unity Physics | [architecture/ecs-decision.md](architecture/ecs-decision.md) |
| `fixed-point` | lockstep | no `float` or `double` in Sim; int64 fixed-point or Quantum FP | — |

- Tier ≠ `none`: an EditMode golden-replay test re-drives the recorded log and compares a 64-bit hash of
  the final snapshot; CI runs it nightly.

<!-- IF:unity.multiplayer -->
## Multiplayer

- The Sim runs where authority lives and owns every seed; clients never roll outcomes. NetworkBehaviours are
  adapters that turn RPCs into intents and Sim events into network state; the Sim references no netcode
  assembly ([architecture/netcode-architecture.md](architecture/netcode-architecture.md),
  [examples/netcode-adapter.md](examples/netcode-adapter.md)).
- `dt` = 1 / the network tick chosen in [multiplayer/netcode-selection.md](multiplayer/netcode-selection.md).
<!-- /IF -->

## Anti-patterns

- `using UnityEngine;`, `Mathf.` or `Debug.Log(` in a Sim file — return a value, raise an event, use a port.
- `new System.Random(`, `UnityEngine.Random.`, `DateTime.Now` in Sim — `IRandom` / `IClock`.
- A non-readonly `static` field in a Sim file — instance state owned by `GameSession`.
- `session.Tick(Time.deltaTime)` in a View `Update()` — only `SimDriver` ticks, with the fixed `dt`.
- `state.Items.Add(` or a Sim property assigned from View, UI or Net code — call an intent method.
- A `Func<bool>` callback, `StartCoroutine(` or `WaitForSeconds` deciding when a rule fires — a Sim state
  with a duration in ticks.
- `Update()` reading score or inventory every frame — subscribe to the Sim event.
- `FindObjectOfType<GameSession>()` in a View — receive the session through `Initialize(...)`.

## Sources

- Meszaros, xUnit Test Patterns — Humble Object: http://xunitpatterns.com/Humble%20Object.html
- Gaffer On Games — Fix Your Timestep!: https://gafferongames.com/post/fix_your_timestep/
- Unity Manual 6.3 — Time settings (Fixed Timestep, Maximum Allowed Timestep): https://docs.unity3d.com/6000.3/Documentation/Manual/class-TimeManager.html
- Unity.Mathematics.Random 1.3: https://docs.unity3d.com/Packages/com.unity.mathematics@1.3/api/Unity.Mathematics.Random.html
- Unity.Mathematics asmdef (no dependencies): https://github.com/Unity-Technologies/Unity.Mathematics/blob/master/src/Unity.Mathematics/Unity.Mathematics.asmdef
- Unity Manual 6.3 — Assembly Definition reference: https://docs.unity3d.com/6000.3/Documentation/Manual/class-AssemblyDefinitionImporter.html
- Burst 1.8 — BurstCompile and FloatMode: https://docs.unity3d.com/Packages/com.unity.burst@1.8/manual/compilation-burstcompile.html
- Unity Physics 1.4 — Design philosophy: https://docs.unity3d.com/Packages/com.unity.physics@1.4/manual/design.html
- Unity Manual 6.3 — Physics settings (Enhanced Determinism): https://docs.unity3d.com/6000.3/Documentation/Manual/class-PhysicsManager.html
- Photon Quantum (input-only deterministic model): https://www.photonengine.com/quantum

See also: [architecture/game-architecture.md](architecture/game-architecture.md) ·
[architecture/dependency-injection.md](architecture/dependency-injection.md) ·
[standards/events-and-messaging.md](standards/events-and-messaging.md) ·
[standards/assemblies.md](standards/assemblies.md) · [development/testing.md](development/testing.md) ·
[examples/feature-example.md](examples/feature-example.md)
