# Memory and Pooling

Governs managed and native allocation at runtime: the 0 B per-frame target, garbage-collector settings, object
and collection pools, per-frame allocation bans, Update fan-out and behaviour LOD. Frame-time and peak-memory
budgets live in [standards/performance-budgets.md](standards/performance-budgets.md), import-time memory
settings in [standards/asset-pipeline.md](standards/asset-pipeline.md), the measuring procedure in
[development/profiling-workflow.md](development/profiling-workflow.md).

## Why allocation is the budget

- Unity 6.3 LTS (and 6.6) runs Mono or IL2CPP with the Boehm collector — non-generational, non-compacting;
  CoreCLR has not shipped in any 6.x release. Every managed allocation is paid for later by a collection.
- Memory has three layers: managed (C# heap), C# unmanaged (NativeContainers) and native (textures, meshes,
  audio). Memory Profiler 1.1 snapshots show all three.
- Incremental GC (on by default; unavailable on Web, where every collection is one full pause) spreads a
  collection across frames in 3 ms slices; mutating many references mid-collection forces a full one.

## Targets

| Metric | Target | Checked with |
|---|---|---|
| Managed allocation per gameplay frame | **0 B** in the Profiler GC.Alloc column | Development build on the target device |
| Allocation while loading or changing scenes | allowed; one `GC.Collect()` when the load ends | Profiler capture of the load |
| Texture memory | ≤ 40 % of the platform's peak-memory budget † | Memory Profiler snapshot on min-spec hardware |
| Leaks | no growth between snapshots taken before and after one full load–unload cycle of the same scene | Memory Profiler compare |

† kit heuristic, calibrated per project in [PROJECT_MAP.md](PROJECT_MAP.md); the peak-memory ceilings are rows
of [standards/performance-budgets.md](standards/performance-budgets.md).

- A gameplay frame is any frame outside a loading screen. Per-frame code is `Update`, `LateUpdate`,
  `FixedUpdate`, Sim `Tick`, per-frame UI callbacks and input handlers.

HARD RULE: a gameplay frame allocates 0 B of managed memory; a PR adding a per-frame allocation is not merged.

<!-- IF:unity.platform.mobile -->
- Mobile OS limits (iOS per-device app limit, Android low-memory killer) and their checks:
  [platforms/mobile.md](platforms/mobile.md).
<!-- /IF -->

## Garbage collector settings

| Setting | Value | Rule |
|---|---|---|
| Player Settings › Configuration › Use Incremental GC | on | never switched off — insurance, not permission to allocate |
| `GarbageCollector.incrementalTimeSliceNanoseconds` | 3,000,000 (3 ms, default) | ≤ 20 % of the frame (1000 / {{TARGET_FPS}} ms); with VSync or `targetFrameRate` set, Unity uses the frame's leftover time instead |
| `GarbageCollector.GCMode` | `Enabled` | `Disabled` only around a bounded section proven to allocate 0 B, restored in a `finally` |
| `System.GC.Collect()` | loading only | once, after the previous content is unloaded (step 5 of [architecture/scene-flow.md](architecture/scene-flow.md)), behind the loading screen |

HARD RULE: `GC.Collect(` appears only in loading and scene-transition code.

## Per-frame allocation bans

| Allocates | Replacement |
|---|---|
| string `+`, `$"…"`, `string.Format`, `ToString()` | set text only when the value changes; a cached `StringBuilder` per owner; TMP `SetText("{0}", value)` |
| LINQ (`System.Linq`) | `for` over an array or `List<T>` |
| a lambda capturing a local or `this` | a `static` lambda (C# 9) or a delegate cached in a field during `Awake` |
| `foreach` over `IEnumerable<T>` or `IList<T>` | `foreach` over the concrete `List<T>` or array (struct enumerator), or `for` |
| boxing: struct → `object` or interface, `params` arrays | a generic method with `where T : struct`; fixed-arity overloads |
| `new List<T>`, `new T[]`, `new Dictionary<,>` per call | `ListPool<T>` / `DictionaryPool<,>` in a `using` scope, or a field reused with `Clear()` |
| `GetComponents<T>()`, `GetComponentsInChildren<T>()`, `Mesh.vertices` | the `List<T>` overloads with a reused list: `GetComponents(list)`, `mesh.GetVertices(list)` |
| `Debug.Log(` | log on state change only |
| physics queries | non-allocating forms — [standards/physics-and-animation.md](standards/physics-and-animation.md) |
| `new WaitForSeconds(` in a loop | [standards/async.md](standards/async.md) |
| `Instantiate` / `Destroy` per spawn, `.tag ==` | a pool (next section); both bans: [standards/unity-patterns.md](standards/unity-patterns.md) |

HARD RULE: per-frame code contains no LINQ, no string building, no capturing lambda and no `new` collection.

## Object pools

`UnityEngine.Pool.ObjectPool<T>` defaults to `defaultCapacity` 10 and `maxSize` 10,000, destroys an instance
released beyond `maxSize` through `actionOnDestroy`, throws on a double release while `collectionCheck` is on,
and is not thread-safe.

- Pool every View object spawned and despawned during gameplay: projectiles, VFX, one-shot `AudioSource`s,
  list items, popups, damage numbers, temporary props. The spawning factory owns its pool
  ([architecture/game-architecture.md](architecture/game-architecture.md)).
- Pass `defaultCapacity` (measured typical concurrent count) and `maxSize` (measured peak) explicitly, never
  the 10,000 default. `defaultCapacity` creates nothing: prewarm behind the loading screen (`Get` capacity
  times, then `Release` each). `collectionCheck: Debug.isDebugBuild` keeps the check in Editor and
  Development builds only.
- `actionOnRelease` restores spawn state: `linearVelocity`/`angularVelocity` zeroed plus `Sleep()`, pending
  awaitables cancelled, event subscriptions removed, particles stopped with `StopEmittingAndClear`, trails
  cleared, parent reset to the pool root, `SetActive(false)`.
- Fixed rosters (a crowd of NPCs, an enemy wave cap) are instantiated once while loading and never destroyed;
  despawning releases them to a persistent pool.
- Pools are main-thread only; job code uses NativeContainers. The owner calls `Dispose()` in `OnDestroy`.
- Transient collections come from `ListPool<T>`, `HashSetPool<T>`, `DictionaryPool<TKey, TValue>` or
  `GenericPool<T>` inside a `using (ListPool<T>.Get(out List<T> list))` scope; a pooled collection is never
  stored in a field or returned.

HARD RULE: every `new ObjectPool<` passes `maxSize:` and an `actionOnRelease` that resets the object's state.

```csharp
// {{ROOT_NAMESPACE}}.View — created and owned by ProjectileFactory
public sealed class ProjectilePool : MonoBehaviour
{
    [SerializeField] private ProjectileView _prefab;
    [SerializeField] private int _defaultCapacity = 32;        // measured typical concurrent count
    [SerializeField] private int _maxSize = 128;               // measured peak, never the 10,000 default
    private ObjectPool<ProjectileView> _pool;

    private void Awake() => _pool = new ObjectPool<ProjectileView>(
        createFunc: () => Instantiate(_prefab, transform),
        actionOnGet: view => view.gameObject.SetActive(true),
        actionOnRelease: view => { view.ResetForPool(); view.gameObject.SetActive(false); },
        actionOnDestroy: view => Destroy(view.gameObject),
        collectionCheck: Debug.isDebugBuild,
        defaultCapacity: _defaultCapacity,
        maxSize: _maxSize);

    public ProjectileView Spawn() => _pool.Get();
    public void Despawn(ProjectileView view) => _pool.Release(view);
    private void OnDestroy() => _pool.Dispose();
}
```

## Native memory

| Allocator | Lifetime | Rule |
|---|---|---|
| `Allocator.Temp` | ≤ 1 frame | main-thread scratch; never stored in a job field |
| `Allocator.TempJob` | ≤ 4 frames | disposed with `Dispose(jobHandle)` chained to the consuming job |
| `Allocator.Persistent` | until disposed | exactly one owner type, which disposes it in `OnDestroy` or `Dispose` |

HARD RULE: every `Allocator.Persistent` container has one owner that disposes it; a native-leak line in a
Development build or CI log fails the build.

- `NativeLeakDetection.Mode = NativeLeakDetectionMode.EnabledWithStackTrace` in Development builds and CI
  PlayMode runs. Burst and job-scheduling rules: [architecture/ecs-decision.md](architecture/ecs-decision.md).
- Engine objects created from code that hold native or GPU memory (`CullingGroup`, `ComputeBuffer`,
  `GraphicsBuffer`, `RenderTexture`) are released by their creator in `OnDestroy`.
<!-- IF:unity.addressables -->
- Every Addressables load has its release in the same owner scope
  ([standards/addressables-and-content.md](standards/addressables-and-content.md)).
<!-- /IF -->

## Update fan-out

- A MonoBehaviour type with ≥ 100 active instances needing per-frame work (kit heuristic: 100–200 is where one
  managed loop beats per-object `Update` calls, each a native-to-managed transition) declares no `Update()`.
  Its instances register with the scene's `UpdateManager`, whose single `Update` walks a pre-sized list.
- Instances register in `OnEnable` and unregister in `OnDisable`; removals during the walk are applied after
  it; an instance with no work left unregisters at once.
- Plain C# services under a DI container use its tick entry point
  ([architecture/dependency-injection.md](architecture/dependency-injection.md)); the Sim is ticked only by
  `SimDriver` ([architecture/sim-view-separation.md](architecture/sim-view-separation.md)).

```csharp
public interface IManagedUpdate { void ManagedUpdate(float deltaTime); }
public sealed class UpdateManager : MonoBehaviour     // one per scene, built by the composition root
{
    public void Register(IManagedUpdate item) { }
    public void Unregister(IManagedUpdate item) { }             // deferred while the list is being walked
}
```

## Behaviour LOD

| Band | CullingGroup state | AI (Sim) | Animation (View) |
|---|---|---|---|
| Near | visible, distance band 0 | every tick | full rig |
| Mid | visible, distance band 1 | every 4th tick † | base layer only (other layers at weight 0) |
| Far / off-screen | distance band 2 or not visible | every 16th tick † | Animator culled ([standards/physics-and-animation.md](standards/physics-and-animation.md)) |

- One `CullingGroup` per agent population: bounding spheres allocated once, `SetBoundingDistances` with two
  thresholds from the population's config asset, band changes through `onStateChanged` — never a per-frame
  distance check.
- The CullingGroup adapter lives in the View and implements a Sim port (`IRelevanceBands`); the Sim reads each
  agent's band and applies the divisor. A divided tick passes the accumulated `dt` (divisor × `dt`).
- Agents of one band are split into groups ticked on different frames; no band ticks all its agents on the
  same frame. The owner calls `CullingGroup.Dispose()` in `OnDestroy`.

## Anti-patterns

- `GC.Collect(` outside loading or scene-transition code — one collection at the end of the load.
- `using System.Linq;` in a file that declares `Update`, `LateUpdate`, `FixedUpdate` or `Tick` — `for` loops.
- `$"` or `+ "` inside `Update(`, `Tick(` or a per-frame UI callback — text set on value change.
- `new List<`, `new Dictionary<`, `new HashSet<` in a per-frame method — `ListPool<T>.Get` or a reused field.
- `new ObjectPool<` without `maxSize:` — measured, explicit sizes.
- A `ListPool<T>.Get` result assigned to a field — `using` scope only.
- `GarbageCollector.GCMode = GarbageCollector.Mode.Disabled` without a `finally` that restores `Enabled`.
- `Allocator.Persistent` in a type that never calls `Dispose(` — one owner disposes it.
- `void Update()` on a type spawned in the hundreds — `UpdateManager`.
- `Vector3.Distance(` to the camera in `Update()` to pick a LOD — `CullingGroup` bands.

## Sources

Unity Manual — [Incremental garbage collection](https://docs.unity3d.com/6000.0/Documentation/Manual/performance-incremental-garbage-collection.html) · [Memory in Unity (6.3)](https://docs.unity3d.com/6000.3/Documentation/Manual/performance-memory-overview.html).
Scripting API — [GarbageCollector.incrementalTimeSliceNanoseconds](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Scripting.GarbageCollector-incrementalTimeSliceNanoseconds.html) · [Pool.ObjectPool](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Pool.ObjectPool_1.html).
Packages — [Memory Profiler 1.1](https://docs.unity3d.com/Packages/com.unity.memoryprofiler@1.1/manual/index.html) · [Collections 2.6 allocators](https://docs.unity3d.com/Packages/com.unity.collections@2.6/manual/allocator-overview.html) · e-book [Optimize for consoles and PCs (Unity 6)](https://unity.com/resources/console-pc-game-performance-optimization-unity-6).

See also: [standards/unity-patterns.md](standards/unity-patterns.md) ·
[standards/physics-and-animation.md](standards/physics-and-animation.md) ·
[architecture/game-architecture.md](architecture/game-architecture.md)
