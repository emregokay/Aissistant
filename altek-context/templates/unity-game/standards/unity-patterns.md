# Unity patterns and ban list

How MonoBehaviours are shaped, ordered and wired, plus the greppable list of Unity calls runtime code never
makes. Not here: naming and layout ([standards/csharp-style.md](standards/csharp-style.md)), allocations and
pooling ([standards/memory-and-pooling.md](standards/memory-and-pooling.md)), async
([standards/async.md](standards/async.md)), the Sim/View split
([architecture/sim-view-separation.md](architecture/sim-view-separation.md)).

## Lifecycle roles

Per object: `Awake` → `OnEnable` → `Start` → per frame (`FixedUpdate` → `Update` → `LateUpdate`) →
`OnDisable` → `OnDestroy`. Between objects, the order of the same callback is undefined.

| Callback | Runs | Does | Never |
|---|---|---|---|
| `Awake` | once, inside `Instantiate` or scene load, even when the component is disabled | cache own components; assert serialized references | read other objects' state or `Initialize` data |
| `OnEnable` | on every enable; inside `Instantiate` for active objects | subscribe (undone in `OnDisable`) | read `Initialize` data without a null guard |
| `Start` | once, before the component's first `Update` | first reads of other objects; start behaviour | subscribe (a disable/enable cycle loses it) |
| `FixedUpdate` | 0–n times per frame at the fixed step | forces and `Rigidbody` moves | visuals, one-shot input reads |
| `Update` | once per frame | forward input and intent to Sim; drive visuals | gameplay rules (Sim owns them) |
| `LateUpdate` | after every `Update` | camera follow, post-animation fix-ups | gameplay rules |
| `OnDisable` / `OnDestroy` | on each disable / once | undo `OnEnable` / undo `Awake`, release native resources | touch other Unity objects (may be destroyed already) |

- Code never depends on the cross-object order of one callback. When order matters, the composition root
  calls `Initialize(...)` in sequence; `[DefaultExecutionOrder]` appears only on Core bootstrap types.
- A value that changes a few times per session is pushed (C# event, Sim callback), never polled from
  `Update` every frame.

## Component shape

- One responsibility per component. A MonoBehaviour above 200 lines (kit heuristic) is split along its
  seams: input, presentation, audio/VFX.
- `[RequireComponent(typeof(T))]` on a component that fetches a sibling in `Awake`;
  `[DisallowMultipleComponent]` where two copies on one GameObject would apply twice.
- Create components with `Instantiate(prefab)` or `AddComponent<T>()` and set them up in
  `Awake`/`Initialize(...)`, never in a constructor (Unity may construct off the main thread, and repeatedly
  in the Editor); ScriptableObject instances follow
  [standards/scriptable-object-data.md](standards/scriptable-object-data.md).
- Many MonoBehaviours with `Update` → one update loop; the threshold lives in
  [standards/memory-and-pooling.md](standards/memory-and-pooling.md).

HARD RULE: no empty Unity message (`void Update() { }` — Unity still calls it; UNT0001) and no constructor
or `new` on a MonoBehaviour or ScriptableObject type (UNT0010, UNT0011).

## Dependencies: given, never pulled

| Channel | For | Contract |
|---|---|---|
| Serialized reference | targets in the same prefab or scene at edit time | `[SerializeField] private`, asserted in `Awake`; gated by the missing-reference check in [standards/prefab-conventions.md](standards/prefab-conventions.md) |
| `Initialize(...)` | runtime objects: Sim models, spawned targets, services | the spawner or scene installer calls it right after `Instantiate` or pool `Get`, before the next frame |
| ScriptableObject reference | designer-wired shared data, runtime sets, event channels | [standards/scriptable-object-data.md](standards/scriptable-object-data.md) |

<!-- IF:unity.di -->
- With `{{DI_CONTAINER}}`, the container's method injection replaces `Initialize(...)` for scene objects;
  scopes and injection rules: [architecture/dependency-injection.md](architecture/dependency-injection.md).
<!-- /IF -->

HARD RULE: data passed through `Initialize(...)` is never read in `Awake` or in an unguarded `OnEnable` —
both run inside `Instantiate`, before the spawner's call.

```csharp
public sealed class EnemyView : MonoBehaviour
{
    private static readonly int s_dieHash = Animator.StringToHash("Die");

    [SerializeField] private Animator _animator;    // wired in the prefab
    private EnemyModel _model;                      // Sim object, given by the spawner

    private void OnEnable() => SetSubscribed(true);
    private void OnDisable() => SetSubscribed(false);

    /// <summary>Called by the spawner right after <c>Instantiate</c> or pool <c>Get</c>.</summary>
    public void Initialize(EnemyModel model)
    {
        SetSubscribed(false);                       // detach from the previous model (pooled reuse)
        _model = model;
        SetSubscribed(isActiveAndEnabled);
    }

    private void SetSubscribed(bool isSubscribed)
    {
        if (_model == null)
        {
            return;                                 // not initialized yet: Instantiate is still running
        }
        _model.Died -= OnDied;                      // remove-then-add never double-subscribes
        if (isSubscribed)
        {
            _model.Died += OnDied;
        }
    }

    private void OnDied() => _animator.SetTrigger(s_dieHash);
}
```

## Ban list (runtime assemblies; Editor tools and tests exempt)

| Grep | Why | Instead |
|---|---|---|
| `GameObject.Find`, `FindWithTag`, `FindGameObjectsWithTag`, `FindObjectOfType`, `FindFirstObjectByType`, `FindAnyObjectByType`, `FindObjectsByType`, `transform.Find(` | scans the scene; hidden coupling that breaks on a rename | serialized reference, `Initialize(...)`, runtime set |
| `GetComponent`, `GetComponentInChildren`, `GetComponentInParent` reachable from `Update`/`FixedUpdate`/`LateUpdate` | a lookup every frame | cache in `Awake`; `TryGetComponent` for optional parts |
| `Invoke(`, `InvokeRepeating(`, `SendMessage(`, `SendMessageUpwards(`, `BroadcastMessage(`, `StartCoroutine("` | method found by name at runtime; a rename fails silently | direct call, C# event, interface, `Awaitable` delay ([standards/async.md](standards/async.md)) |
| `Camera.main` in per-frame code | engine lookup on every access; hidden `MainCamera` tag dependency | cache once in `Start`, or receive the camera as a reference |
| `Instantiate(` / `Destroy(` on per-frame or per-projectile paths | native object churn and GC spikes | `ObjectPool<T>` ([standards/memory-and-pooling.md](standards/memory-and-pooling.md)) |
| `Resources.Load`, a `Resources/` folder | everything in it ships and lengthens startup | serialized reference or Addressables; rule in [architecture/folder-structure.md](architecture/folder-structure.md) |
| `public` non-`const` field on a MonoBehaviour or ScriptableObject | any caller can write Inspector data | `[SerializeField] private` + property ([standards/csharp-style.md](standards/csharp-style.md)) |
| `.tag ==`, `tag.Equals(` | string compare that allocates | `CompareTag("Enemy")` (UNT0002) |
| `Debug.Log` reachable from per-frame callbacks | string building and stack capture every frame | log on state change; Profiler markers ([development/profiling-workflow.md](development/profiling-workflow.md)) |

HARD RULE: runtime assemblies never call a `GameObject.Find*`, `Object.Find*ByType`/`FindObjectOfType` or
`Transform.Find` method.

HARD RULE: no `GetComponent*` call is reachable from `Update`, `FixedUpdate` or `LateUpdate`.

HARD RULE: no dispatch by method name — `Invoke`, `InvokeRepeating`, `SendMessage*`, `BroadcastMessage`,
`StartCoroutine(string)`.

Also banned, rule in the owner doc: `DontDestroyOnLoad(` ([architecture/scene-flow.md](architecture/scene-flow.md)),
`static … Instance` singletons and service locators
([architecture/dependency-injection.md](architecture/dependency-injection.md)), `Input.GetKey(` /
`Input.GetAxis(` ([standards/input.md](standards/input.md)), per-frame allocations
([standards/memory-and-pooling.md](standards/memory-and-pooling.md)), `async void`
([standards/async.md](standards/async.md)).

## Anti-patterns

- `[DefaultExecutionOrder(` on a View, UI or Net component — an explicit `Initialize(...)` order from the
  composition root.
- Reading another component's state in `Awake` — move the read to `Start` or `Initialize(...)`.
- `+=` in `Awake` or `Start` with no matching `-=` — subscribe in `OnEnable`, unsubscribe in `OnDisable`.
- An `Update` that only checks a flag that changes a few times per session — an event or a Sim callback.
- `GetComponent<T>() != null` — `TryGetComponent(out T component)` (UNT0026).
- `public EnemyView() { … }` or `new EnemyView()` — `Awake`/`Initialize(...)`; `Instantiate`/`AddComponent<T>()`.
- One MonoBehaviour handling input, UI and audio — three components.
- A pooled component that keeps its `Initialize` data after release — reset on release
  ([standards/memory-and-pooling.md](standards/memory-and-pooling.md)).

## Sources

Unity — [Optimize game performance for mobile, XR and the web (Unity 6 e-book)](https://unity.com/resources/mobile-xr-web-game-performance-optimization-unity-6) ·
[Optimize game performance for consoles and PCs (Unity 6 e-book)](https://unity.com/resources/console-pc-game-performance-optimization-unity-6) ·
[Introduction to the Resources system (6.3)](https://docs.unity3d.com/6000.3/Documentation/Manual/LoadingResourcesatRuntime.html) ·
[Pool.ObjectPool API](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Pool.ObjectPool_1.html) ·
[Architect game code with ScriptableObjects](https://unity.com/how-to/architect-game-code-scriptable-objects) ·
[Design Patterns (Unity 6) course](https://learn.unity.com/course/design-patterns-unity-6).
Tooling and pattern — [Microsoft.Unity.Analyzers rule index](https://github.com/microsoft/Microsoft.Unity.Analyzers/blob/main/doc/index.md) ·
[Humble Object (Meszaros)](http://xunitpatterns.com/Humble%20Object.html).

See also: [standards/csharp-style.md](standards/csharp-style.md) ·
[architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[architecture/dependency-injection.md](architecture/dependency-injection.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[standards/prefab-conventions.md](standards/prefab-conventions.md) · [standards/async.md](standards/async.md)
