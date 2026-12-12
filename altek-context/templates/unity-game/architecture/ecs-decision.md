# ECS decision: GameObjects, Burst/Jobs, Entities

Decides, per system, whether code stays on GameObjects, adds Burst-compiled jobs over GameObject data, or
moves to Entities, and fixes the rules of each tier. Every tier keeps the Sim/View contract of
[architecture/sim-view-separation.md](architecture/sim-view-separation.md); pooling and GC rules are
[standards/memory-and-pooling.md](standards/memory-and-pooling.md).

## 1. Decision table

| Signal (per system, measured on the target device) | Tier 0 · GameObjects (default) | Tier 1 · + Burst/Jobs | Tier 2 · Entities |
|---|---|---|---|
| Simulated instances updated per frame | < 10 000 | < 10 000, one data-parallel loop tops the CPU Profiler frame | ≥ 10 000 (kit heuristic — no vendor threshold exists) |
| Determinism tier (§3) | `none`, `same-binary` | `none`, `same-binary`, `cross-platform` math | `cross-platform` (Unity Physics + Burst `FloatMode.Deterministic`) |
| Netcode | GameObject netcodes | GameObject netcodes | Netcode for Entities; > 100 predicted entities per client (kit heuristic) |
| Team skills | Unity basics | Burst, Collections, job safety system | Entities, baking, system ordering |
| Packages added | none | Burst 1.8, Collections 2.6, Mathematics 1.3 | + Entities 1.4, Entities Graphics 1.4, Unity Physics 1.4 |

- Tier 0 is the default. Escalate in order: algorithm or data-layout fix → pooling and zero allocation →
  Tier 1 → Tier 2 (evidence rule: [standards/performance-budgets.md](standards/performance-budgets.md)).
- Tiers apply per system: a Tier 2 subsystem coexists with Tier 0 systems. Entities is rarely adopted
  alone — it arrives with Entities Graphics, Unity Physics and/or Netcode for Entities.

HARD RULE: no system moves up a tier without a target-device CPU Profiler capture in the PR and a tier entry
for that system in PROJECT_MAP.md (package table: tier, pinned versions).

<!-- IF:unity.multiplayer -->
- Netcode and ECS are decided together ([multiplayer/netcode-selection.md](multiplayer/netcode-selection.md)
  owns the version lines): Netcode for Entities makes every networked system Tier 2, and NGO 3.0 pulls
  Netcode for Entities — record the ECS tier before any NGO 3.0 upgrade.
<!-- /IF -->

## 2. Burst and jobs over GameObject data (Tier 1)

| Allocator | Lifetime | Allowed use | Disposal |
|---|---|---|---|
| `Allocator.Temp` | ≤ 1 frame | main-thread scratch in one scope; never a job field | automatic at frame end |
| `Allocator.TempJob` | ≤ 4 frames | job inputs and outputs | `Dispose(JobHandle)` chained to the consuming job |
| `Allocator.Persistent` | until disposed | long-lived buffers | one owner type disposes in `OnDestroy` / `Dispose` |

HARD RULE: every native container has exactly one owner that disposes it; `NativeLeakDetection.Mode` is
`NativeLeakDetectionMode.EnabledWithStackTrace` in Development builds and CI PlayMode runs, where any leak
message fails the run.

- `[BurstCompile]` sits on every job struct; `IJobEntity` is not Burst-compiled without it. CI fails when the
  Burst Inspector lists a Sim job as not compiled.
- Schedule early, complete late: `Schedule` where inputs are ready (`Update`), `Complete` where results are
  consumed (`LateUpdate`). `.Schedule(…).Complete()` in one statement is forbidden outside tests; a handle is
  completed or passed as a dependency before its data is scheduled again. `JobHandle.ScheduleBatchedJobs()`
  follows ≥ 4 schedules in one frame (kit heuristic).
- `innerloopBatchCount`: start at 1 and raise it until gains vanish. Starting points (kit heuristic): 1 when
  `Execute` takes > 10 µs, 32 for 100 ns–10 µs, 64–128 below 100 ns; a comment records the value and timing.
- `[ReadOnly]` marks every container a job does not write. `[NativeDisableParallelForRestriction]` carries a
  comment proving disjoint indices. `NativeDisableContainerSafetyRestriction` and `DisableSafetyChecks = true`
  never appear in Sim assemblies; in View assemblies only with a profiler capture in the PR. Nightly CI runs
  PlayMode tests with Burst safety checks set to Force On.
- `JobsUtility.JobWorkerCount` is never assigned by gameplay code; only a dedicated-server bootstrap may lower
  it, and it calls `JobsUtility.ResetJobWorkerCount()` on shutdown.
- The Sim core asmdef keeps `noEngineReferences: true` and may reference `Unity.Mathematics` only. Sim jobs
  live in `Scripts/Sim/Jobs/` → `{{ROOT_NAMESPACE}}.Sim.Jobs` (engine, Burst and Collections references;
  `allowUnsafeCode` only for a custom container); the graph is owned by
  [standards/assemblies.md](standards/assemblies.md).

| `[BurstCompile]` option | Sim assemblies | View / VFX assemblies |
|---|---|---|
| `FloatMode` | `Strict` (default); `Deterministic` for the `cross-platform` tier | `Fast` allowed |
| `FloatPrecision` | `Standard` (3.5 ulp); `High` (1.0 ulp) only with a measured need | `Low` allowed for cosmetics |
| `CompileSynchronously` | `true` only for ≤ 3 boot-critical jobs (kit heuristic) | `false` |
| `OptimizeFor` | `Default` | `Size` allowed on mobile and web (kit heuristic) |

```csharp
[BurstCompile]
public struct SeparationJob : IJobParallelFor
{
    [ReadOnly] public NativeArray<float3> Positions;
    public NativeArray<float3> Steering;      // written at [index] only
    public float RadiusSq;

    public void Execute(int index) { /* pure math: Positions -> Steering[index] */ }
}
// Driver: _handle = job.Schedule(count, 32) in Update; _handle.Complete() in LateUpdate;
// persistent arrays disposed in OnDestroy after _handle.Complete().
```

## 3. Determinism tiers

The tier table (`none`, `same-binary`, `cross-platform`, `fixed-point`) and the golden-replay test are owned
by [architecture/sim-view-separation.md](architecture/sim-view-separation.md); the tier is declared once in
PROJECT_MAP.md, its physics settings live in
[standards/physics-and-animation.md](standards/physics-and-animation.md). ECS consequences:

- `same-binary`: `FloatMode.Strict` in Sim assemblies, never `Fast` (§2 table).
- `cross-platform`: Unity Physics plus Burst `FloatMode.Deterministic` on 64-bit targets only; Mono/IL2CPP
  float math is outside the contract, so every Sim float operation is Burst-compiled (Tier 1 or 2) or
  fixed point.
- Snapshot-based prediction (Netcode for Entities) does not need a fully deterministic simulation;
  `cross-platform` serves input-only prediction or rollback designs, `fixed-point` serves lockstep.

<!-- IF:unity.dots -->
## 4. Entities (Tier 2)

Pins on 6000.3 LTS (registry, 2026-09): Entities 1.4.8, Entities Graphics 1.4.21, Unity Physics 1.4.7,
Collections 2.6.8, Burst 1.8.30, Mathematics 1.3.3, Netcode for Entities 1.14.3. On 6.6 the Entities family,
Collections and Netcode for Entities are core packages numbered after the editor, and Burst and Mathematics
are built in; the 6.7 / 7.0 lines need a 6000.7 editor, so a stream change is a planned migration.

HARD RULE: `Entities.ForEach`, `Job.WithCode`, `IAspect` (deprecated in Entities 1.4) and managed components
(`class … : IComponentData`, slated for removal (6.6)) are never written.

HARD RULE: structural changes (create, instantiate, add or remove a component, remove an entity) made while
iterating go through an `EntityCommandBuffer` played back at one sync point per world per frame.

- Systems are `partial struct … : ISystem` with `[BurstCompile]` on the struct and on `OnCreate`/`OnUpdate`;
  `SystemBase` only for bridges that must touch managed objects.
- Iterate with `IJobEntity` for parallel work and `foreach (… in SystemAPI.Query<…>())` for small
  main-thread sets.
- Components are unmanaged structs (`IComponentData`, `IBufferElementData`). Chunks are 16 KiB: keep hot
  components small and move cold data into separate components. State toggled at runtime uses
  `IEnableableComponent` instead of add/remove.
- Content enters through SubScenes baked by `Baker<TAuthoring>` classes in an authoring assembly with engine
  references; Entities 1.x has no runtime GameObject-to-entity conversion.
- Simulation runs in `SimulationSystemGroup` (fixed-rate work in `FixedStepSimulationSystemGroup`);
  presentation reads entity data in `PresentationSystemGroup` and never writes simulation components.

```csharp
public struct Velocity : IComponentData { public float3 Value; }

[BurstCompile]
public partial struct MoveSystem : ISystem
{
    [BurstCompile]
    public void OnUpdate(ref SystemState state) =>
        new MoveJob { DeltaTime = SystemAPI.Time.DeltaTime }.ScheduleParallel();
}

[BurstCompile]
public partial struct MoveJob : IJobEntity
{
    public float DeltaTime;
    void Execute(ref LocalTransform transform, in Velocity velocity)
    {
        transform.Position += velocity.Value * DeltaTime;
    }
}
```
<!-- /IF -->

<!-- IF:unity.netcode=netcode-entities -->
## 5. Netcode for Entities settings

- `ClientServerTickRate`: keep `SimulationTickRate` 60; set `NetworkTickRate` 30 above 16 players; keep
  `MaxSimulationStepsPerFrame` 1 and `MaxSimulationStepBatchSize` 4 unless profiling shows server
  starvation — batching ticks loses accuracy.
- Predicted physics runs in `PredictedFixedStepSimulationSystemGroup`.
- Prediction rolls back only ghosts that received a snapshot update, and partial ticks re-run: one-shot
  effects (audio, VFX, UI events) fire only when `NetworkTime.IsFirstTimeFullyPredictingTick` is true.
<!-- /IF -->

## Anti-patterns

- `Entities.ForEach(`, `Job.WithCode(`, `: IAspect` — `IJobEntity` or `SystemAPI.Query`.
- `class … : IComponentData` — an unmanaged `struct`.
- `.Schedule(…).Complete()` in one statement — schedule in `Update`, complete in `LateUpdate`.
- `Allocator.Temp` in a job field; `new NativeArray<` without a matching `Dispose` — `TempJob` with
  `Dispose(handle)`, or a persistent owner.
- `DisableSafetyChecks = true`, `NativeDisableContainerSafetyRestriction` in a Sim assembly — remove.
- `FloatMode.Fast` in a Sim assembly — `Strict`, or `Deterministic` for the `cross-platform` tier.
- `EntityManager.AddComponent(` or an entity removal call inside a `SystemAPI.Query` loop — an
  `EntityCommandBuffer`.
- `JobsUtility.JobWorkerCount =` in gameplay code — leave the OS default.
- An Entities, Burst or Collections entry in `Packages/manifest.json` with no tier record in PROJECT_MAP.md.

## Sources

- Entities 1.4 — Upgrade guide — https://docs.unity3d.com/Packages/com.unity.entities@1.4/manual/upgrade-guide.html
- Entities 1.4 — Changelog — https://docs.unity3d.com/Packages/com.unity.entities@1.4/changelog/CHANGELOG.html
- Entities — Archetype concepts (16 KiB chunks) — https://docs.unity3d.com/Packages/com.unity.entities@6.7/manual/concepts-archetypes.html
- Entities — What's new (deprecations) — https://docs.unity3d.com/Packages/com.unity.entities@6.7/manual/whats-new.html
- Burst 1.8 — BurstCompile — https://docs.unity3d.com/Packages/com.unity.burst@1.8/manual/compilation-burstcompile.html
- Unity Manual 6.3 — Create and run a job — https://docs.unity3d.com/6000.3/Documentation/Manual/job-system-creating-jobs.html
- Collections 2.6 — Allocator overview — https://docs.unity3d.com/Packages/com.unity.collections@2.6/manual/allocator-overview.html
- Unity Physics 1.4 — Design philosophy — https://docs.unity3d.com/Packages/com.unity.physics@1.4/manual/design.html
- Netcode for Entities 1.14 — Introduction to prediction — https://docs.unity3d.com/Packages/com.unity.netcode@1.14/manual/intro-to-prediction.html
- Unity — DOTS overview — https://unity.com/dots
- Unity — Megacity Metro demo — https://unity.com/demos/megacity-competitive-action-sample

See also: [architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[standards/performance-budgets.md](standards/performance-budgets.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[standards/physics-and-animation.md](standards/physics-and-animation.md) ·
[standards/assemblies.md](standards/assemblies.md) ·
[development/profiling-workflow.md](development/profiling-workflow.md)
