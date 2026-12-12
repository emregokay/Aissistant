# State Machines and Behavior

How stateful game flow is modelled: the hand-written FSM contract in the Sim, when a Unity Behavior graph
takes over, and AI Navigation 2.x rules for moving agents. The Sim/View boundary is owned by
[architecture/sim-view-separation.md](architecture/sim-view-separation.md); Animator setup by
[standards/physics-and-animation.md](standards/physics-and-animation.md).

## Pick the mechanism

| Need | Mechanism | Lives in |
|---|---|---|
| Game phases, session/turn flow, match rules, phase-driven screen flow | hand-written FSM | Sim assembly |
| State that must replay, sync over the network or be covered by EditMode tests | hand-written FSM | Sim assembly |
| NPC decision logic that designers author and tune in the editor | Unity Behavior graph | View assembly + graph assets |
| Level and ambient scripting (patrols, idle crowds, reactive props) | Unity Behavior graph | View assembly + graph assets |
| Pose and clip blending | Animator Controller | View |
| Moving an agent along a path | `NavMeshAgent` behind the navigation adapter (§AI Navigation) | View |

- Unity Behavior ships behavior graphs only — no first-party FSM asset exists in the 1.0 line — so the
  contract below is the project's single FSM implementation; no second FSM library is added.
- Mixed flows split by authority: the Sim FSM decides the mode (`Patrol`, `Combat`, `Flee`); a graph or the
  Animator only presents it. Presentation-only flows (menu navigation) may reuse `StateMachine<,>` from the
  View assembly and hold no game rules.

HARD RULE: game rules live in Sim FSMs. Animator states, `StateMachineBehaviour` scripts and Behavior graph
nodes never decide an outcome the Sim owns (damage, score, economy, win/lose, unlocks).

## FSM contract

```csharp
// {{ROOT_NAMESPACE}}.Sim — the asmdef has noEngineReferences: true
public interface IState
{
    void Enter();
    void Tick(float dt);   // dt = the fixed Sim step, never Time.deltaTime
    void Exit();
}

public readonly struct Transition<TState, TTrigger> where TState : struct, Enum where TTrigger : struct, Enum
{
    public readonly TState From; public readonly TTrigger Trigger; public readonly TState To;
    public readonly Func<bool> Guard;   // pure predicate; null = unconditional
    public Transition(TState from, TTrigger trigger, TState to, Func<bool> guard = null)
    { From = from; Trigger = trigger; To = to; Guard = guard; }
}

public interface IStateMachine<TState, TTrigger> where TState : struct, Enum where TTrigger : struct, Enum
{
    TState Current { get; }
    IReadOnlyList<TransitionRecord<TState, TTrigger>> History { get; }  // ring, oldest first
    event Action<TransitionRecord<TState, TTrigger>> Changed;           // raised after Enter
    event Action<TransitionRecord<TState, TTrigger>> Rejected;
    bool TryTransition(TTrigger trigger);  // the only state-changing call
    void Tick(float dt);                   // forwards to the current state
}
```

`TransitionRecord` = readonly struct `(long Step, TState From, TTrigger Trigger, TState To, bool Accepted)`;
the sealed `StateMachine<TState, TTrigger>(initial, states, table, historySize = 32)` implements the interface.

- One table per machine, built in one static factory (`<Flow>Table.Create()`). `(From, Trigger)` is unique:
  the constructor throws `ArgumentException` on a duplicate pair or a state without an `IState`, so a bad
  table fails at boot. Conditional outcomes use distinct triggers chosen by the Sim caller.
- Order of an accepted transition: guard → `Exit()` of the old state → `Current` updated → `Enter()` of the
  new state → `Changed` raised. Side effects live in `Enter`/`Exit` only; transitions carry no actions.
- Guards are pure: no RNG draw, no field write, no event. Randomness (injected `IRandom`) is used in `Enter`.
- Rejected = unknown pair, guard false, or a re-entrant call from `Enter`/`Exit`/a `Changed` handler:
  `TryTransition` returns `false`, `History` records `Accepted = false`, `Rejected` fires. A state that must
  leave at once does so on its next `Tick`.
- Timers count Sim time: a state accumulates `dt` in `Tick`; coroutines, `Invoke`, `WaitForSeconds`,
  `Awaitable` delays and `Time.time` never drive a transition. `TryTransition` and `Tick` allocate 0 B
  after construction ([standards/memory-and-pooling.md](standards/memory-and-pooling.md)).
- Views react to `Changed`; a phase change that needs a new scene is executed by `SceneFlowService`
  ([architecture/scene-flow.md](architecture/scene-flow.md)) — no FSM calls scene APIs.
- State enums carry explicit values (`Idle = 0, Playing = 1`) that are never reused: saves and network
  messages store them.
- Hierarchy: stay flat until the table exceeds 12 states or 40 rows (kit heuristic); then a state may own one
  child machine, created in its `Enter` and reset in its `Exit` — one nesting level at most.
- Debugging: the debug overlay and bug-report capture dump `Current` + `History` (32 records) of every live
  machine, so "which state did it hang in" is answered from the report.
- The feature's design note shows the machine as a Mermaid `stateDiagram-v2` whose edges equal the table
  rows; a PR that changes the table updates the diagram.

HARD RULE: state changes only through `TryTransition` against the machine's single table — no settable
`Current`, no `switch (state)` / `if (state == …)` transition logic outside the table.

HARD RULE: a rejection is never silent — the composition root routes every machine's `Rejected` to the log
as warning `FSM_REJECTED` with state, trigger and step.

## Tests

- EditMode tests live in the Sim test assembly; naming and cadence follow
  [development/testing.md](development/testing.md).
- Row coverage is table-driven: `[TestCaseSource]` over the production table asserts, for every row, that
  `TryTransition` returns `true`, `Current == To` and fake states saw `Exit` before `Enter`.
- Rejections: ≥ 1 unknown `(state, trigger)` pair per machine, every guarded row with its guard false, and one
  re-entrant call from `Enter` — each leaves `Current` unchanged and raises `Rejected`.
- Allocation: a warmed-up A → B → A cycle passes `Is.Not.AllocatingGCMemory()`.

HARD RULE: no FSM merges without EditMode tests that fire every table row and at least one rejected trigger.

## Unity Behavior graphs

`com.unity.behavior` 1.0.16 (2026-05-26, requires Unity 6000.0.16f1+) — the released 1.0 line on 6000.3.

| Topic | Rule |
|---|---|
| Graph ↔ code | blackboard variables and Behavior event channels only; each name is a `const string` of one `<Archetype>Blackboard` static class |
| Writes | a View-side adapter writes Sim-derived values into the blackboard when a Sim event fires — never per frame |
| Agent API | `BehaviorGraphAgent`'s public variable API from that adapter; nodes never `GetComponent`/`Find*` other objects |
| Custom nodes | `Action`/`Condition` subclasses in the View assembly: one Sim intent call or one View command per node, no game-rule branch |
| Size | ≤ 40 nodes per graph (kit heuristic); larger logic is split into static subgraphs |
| Variation | per-archetype behaviour via dynamic subgraphs assigned through a blackboard variable — never copied graphs |
| Shared values | linked blackboard assets (1.0.15+) for squad/level values; prefab overrides for per-instance tuning |
| Authoring | by hand — generative branch creation is disabled since 1.0.10 |
| Debugging | graph breakpoints and the graph debugger; no `Debug.Log` in committed node code |
| Cost | graph ticks count in the AI + animation row of [standards/performance-budgets.md](standards/performance-budgets.md) |

HARD RULE: a graph changes game state only by calling a Sim intent, which validates it; graph and code
exchange data only through blackboard variables and event channels.

<!-- IF:unity.multiplayer -->
- Graphs and FSMs that decide gameplay run only on the authority; clients run presentation-only graphs.
  The authority model is in [architecture/netcode-architecture.md](architecture/netcode-architecture.md).
<!-- /IF -->

## AI Navigation

`com.unity.ai.navigation` 2.0.15 (2026-09-24). 2.0.7 is the Unity 6 floor; 2.0.0–2.0.2 are forbidden
(NavMeshLink endpoint bug fixed in 2.0.3).

- Split: the Sim decides where to go (a destination intent); a View-side `NavAgentAdapter` owns the
  `NavMeshAgent`, moves, and reports `Arrived`/`PathFailed` back as Sim intents. Path queries the Sim needs
  go through a Sim-declared `INavQuery` port implemented in the View assembly.
- Bake with one `NavMeshSurface` per agent type; the baked `NavMeshData` asset is committed.
- Runtime changes use `NavMeshSurface.UpdateNavMesh(data)` (async) at most once per second per surface
  (kit heuristic); `BuildNavMesh()` runs only behind a loading screen.
- Gaps, drops and jumps use `NavMeshLink`; moving obstacles use `NavMeshObstacle` without carving, and
  carving obstacles set `carveOnlyStationary = true`.
- Crowds: beyond the 20 agents nearest the camera (kit heuristic), `obstacleAvoidanceType` is
  `LowQualityObstacleAvoidance` or `MedQualityObstacleAvoidance`.
- Re-path only when the target moved ≥ 1 m or 0.5 s passed (kit heuristic); each adapter reuses one cached
  `NavMeshPath`; area ids come from `NavMesh.GetAreaFromName` once at init.

## Anti-patterns

- `switch (_state)` / `if (state ==` transition logic spread across classes → a table row + `TryTransition`.
- `Current =` / `_state =` assigned outside `StateMachine<,>` → `TryTransition`.
- `StartCoroutine(`, `Invoke(`, `WaitForSeconds`, `Time.time` in a state class → accumulate `dt` in `Tick`.
- Game rules in a `: StateMachineBehaviour` or an Animator transition condition → Sim FSM; Animator presents.
- `TryTransition(` inside `Enter()`/`Exit()` → leave on the next `Tick`.
- A guard lambda that draws from `IRandom` or raises an event → pure predicate; side effects in `Enter`.
- Blackboard names as string literals, `SetVariableValue(` in `Update()` → constants; write on a Sim event.
- `GetComponent<`/`FindFirstObjectByType<` inside a custom node → blackboard variable.
- `SetDestination(` every frame, `new NavMeshPath()` per query, `BuildNavMesh()` in gameplay → rules above.
- `"com.unity.ai.navigation": "2.0.0"` (or `2.0.1`, `2.0.2`) → 2.0.15.

## Sources

Unity Learn — [Design Patterns (Unity 6)](https://learn.unity.com/course/design-patterns-unity-6) ·
[Level up your code with game programming patterns](https://unity.com/resources/level-up-your-code-with-game-programming-patterns).
Packages — [Unity Behavior 1.0 changelog](https://docs.unity3d.com/Packages/com.unity.behavior@1.0/changelog/CHANGELOG.html) ·
[AI Navigation 2.0 changelog](https://docs.unity3d.com/Packages/com.unity.ai.navigation@2.0/changelog/CHANGELOG.html) ·
[Unity 6.3 released packages](https://docs.unity3d.com/6000.3/Documentation/Manual/pack-safe.html).
Testing and time — [Edit Mode vs Play Mode tests](https://docs.unity3d.com/6000.3/Documentation/Manual/test-framework/edit-mode-vs-play-mode-tests.html) ·
[Fix Your Timestep!](https://gafferongames.com/post/fix_your_timestep/).

See also: [architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md) ·
[standards/events-and-messaging.md](standards/events-and-messaging.md) ·
[standards/physics-and-animation.md](standards/physics-and-animation.md) ·
[development/testing.md](development/testing.md)
