# Events and messaging

Which notification mechanism code uses and how every subscription is released; each event is an indirection,
so events stay few, owned and traceable. Event and handler naming belongs to
[standards/csharp-style.md](standards/csharp-style.md), UI Toolkit data binding to
[standards/ui.md](standards/ui.md).

## Mechanism decision

| Scope | Mechanism | Condition |
|---|---|---|
| Inside a feature or assembly; Sim → View notifications | C# `event Action<T>` | default |
| Across assemblies or scenes, designer-wired (gameplay → HUD, audio, analytics) | SO event channel | ≤ 20 channel assets per project (kit heuristic) |
| A current value several consumers observe; stream composition or time operators | R3 ≥ 1.3.1 (2026-05-19) | recorded in the [PROJECT_MAP.md](PROJECT_MAP.md) package table |
| Many-to-many pub/sub with DI scopes, filters or keyed topics | MessagePipe | a DI container is in use |
| UI Toolkit screen updates | runtime data binding | [standards/ui.md](standards/ui.md) |
| uGUI designer wiring (`Button.onClick`) | `UnityEvent` | uGUI View components only |

- A C# event is the default; every other row is adopted only when its condition holds.
- UniRx is superseded by R3, its declared successor — `using UniRx;` is forbidden.
- `UnityEvent` outside uGUI View components is forbidden; `SendMessage`/`BroadcastMessage` are on the ban list
  of [standards/unity-patterns.md](standards/unity-patterns.md).
<!-- IF:unity.multiplayer -->
- Sim events never cross the network themselves; the netcode adapter maps them to RPCs or synced state
  ([architecture/netcode-architecture.md](architecture/netcode-architecture.md)).
<!-- /IF -->

HARD RULE: no global bus — `static event`, a static `EventBus`/`Messenger` and `GlobalMessagePipe` are
forbidden in runtime code; every event belongs to an instance with a known owner.

## C# event contract

```csharp
public readonly struct CoinsChangedEvent                 // payload: immutable data, no behaviour
{
    public readonly int Total;
    public readonly int Delta;
    public CoinsChangedEvent(int total, int delta) { Total = total; Delta = delta; }
}

public sealed class Wallet                               // Sim: plain C#
{
    public event Action<CoinsChangedEvent> CoinsChanged;  // `event`: only Wallet can raise it
    private int _coins;

    public void Add(int delta)
    {
        _coins += delta;
        CoinsChanged?.Invoke(new CoinsChangedEvent(_coins, delta));   // `?.` is correct on delegates
    }
}

public sealed class WalletView : MonoBehaviour           // View: releases in the mirror method
{
    private Wallet _wallet;

    public void Initialize(Wallet wallet) { _wallet = wallet; _wallet.CoinsChanged += OnCoinsChanged; }
    private void OnDestroy() { if (_wallet != null) { _wallet.CoinsChanged -= OnCoinsChanged; } }
    private void OnCoinsChanged(CoinsChangedEvent e) { /* presentation only */ }
}
```

- Events use the `event` keyword; public delegate fields (`public Action<T> OnX;`) are forbidden — any caller
  could raise or overwrite them.
- Payloads are immutable: a `readonly struct` for anything raised per frame or per entity, otherwise a sealed
  class with get-only properties; no `EventArgs` subclasses, delegates or mutable collections in payloads, and
  no `UnityEngine` types in Sim payloads.
- Raising a per-frame event allocates 0 B: struct payload, handler bound once, no capturing lambda, no boxing
  ([standards/memory-and-pooling.md](standards/memory-and-pooling.md)).
- The `?.` ban covers `UnityEngine.Object` only ([standards/csharp-style.md](standards/csharp-style.md));
  `Event?.Invoke(...)` is the raise form.

## Subscription lifetime

| Subscribed in | Released in |
|---|---|
| `OnEnable` | `OnDisable` |
| `Awake`, `Start` or `Initialize(...)` | `OnDestroy` |
| constructor or container entry point (`IStartable.Start`) | `Dispose()`, called by the owning scope |
| R3 / MessagePipe `Subscribe(...)` | its handle: `AddTo(this)`, a `DisposableBag` or `RegisterTo(destroyCancellationToken)` |

HARD RULE: every subscription is released in the mirror method of this table — an unmatched `+=` or an
undisposed subscription handle is a defect.

- `+=` takes a method group or a stored delegate, never a lambda — a lambda cannot be removed with `-=`.
- Subscriptions to Unity's static events (`SceneManager.sceneLoaded`, `Application.logMessageReceived`) follow
  the same table; with domain reload off they otherwise survive Play sessions
  ([standards/project-settings.md](standards/project-settings.md)).
- Publishers that outlive a scene (services, channels) expose `ListenerCount` (`internal` for plain C#,
  visible to the test assembly). `SubscriptionLeakTests` (Play Mode) loads and unloads each content scene and
  asserts every such count is back at its baseline; with R3, `ObservableTracker` shows no subscription from
  the unloaded scene.

## Chains and ordering

HARD RULE: an event chain is at most 2 levels deep — a handler may raise one further event whose handlers
raise none; a deeper flow becomes an explicit sequence of method calls.

- Handler order is subscription order and is not a contract: a handler that needs another one to have run
  first is an explicit call, not an event.
- A handler never re-raises the event it handles.
- Discrete changes are events; continuous values (positions, timers, fill bars) are readonly Sim state the
  View reads per frame — [architecture/sim-view-separation.md](architecture/sim-view-separation.md) owns that
  contract and the replay rules for Sim events.

## SO event channels

```csharp
public abstract class EventChannel<T> : ScriptableObject
{
    [SerializeField, TextArea] private string _raiserAndListeners;        // the documented wiring
    public event Action<T> Raised;
    public void Raise(T payload) => Raised?.Invoke(payload);
    public int ListenerCount => Raised?.GetInvocationList().Length ?? 0;  // Editor + leak tests
}

[CreateAssetMenu(menuName = "{{ROOT_NAMESPACE}}/Events/IntEventChannel")]
public sealed class IntEventChannel : EventChannel<int> { }   // concrete: SO assets cannot be generic
```

HARD RULE: a channel connects different assemblies or scenes — a channel whose raiser and listeners share one
assembly is replaced by a C# event.

- One raiser assembly per channel; beyond 20 channel assets (kit heuristic) the flow moves into a service that
  exposes C# events.
- Asset name `<EventName>_<ChannelClass>` (`LevelCompleted_VoidEventChannel`); `_raiserAndListeners` names the
  raiser and every listener. Payload-less channels derive from a non-generic `VoidEventChannel`.
- Every channel type has a custom inspector in the Editor assembly with a Play Mode Raise button and the live
  listener list.
- Channels are SO assets ([standards/scriptable-object-data.md](standards/scriptable-object-data.md)) and
  outlive scenes, so `SubscriptionLeakTests` covers every channel.

## R3 and MessagePipe

- R3: the owner exposes `ReadOnlyReactiveProperty<T>` and keeps `ReactiveProperty<T>` private;
  `SerializableReactiveProperty<T>` appears only on View components for Inspector tuning.
- R3 time and frame operators (`Debounce`, `ThrottleFirst`, `Observable.EveryUpdate`) are View-only — the Sim
  advances through `Tick(dt)`.
- R3 errors do not terminate a stream: every `Subscribe` passes an `onErrorResume` handler that logs, and no
  logic relies on termination after an error.
<!-- IF:unity.di -->
- MessagePipe: `IPublisher<T>` / `ISubscriber<T>` arrive by constructor injection from the container
  ([architecture/dependency-injection.md](architecture/dependency-injection.md)); subscriptions go into a
  `DisposableBag` disposed with the scope.
- Every message type is registered explicitly (IL2CPP needs closed generic registrations) and MessagePipe's
  leak analyzer is enabled.
- MessagePipe's Unity package requires UniTask, so adopting it makes UniTask the project's async library
  ([standards/async.md](standards/async.md)).
<!-- /IF -->

## Anti-patterns

- `public Action<` / `public UnityAction` fields used as events → `event` keyword.
- `+= (` or `+= x =>` — a lambda subscribed to a publisher that outlives the subscriber → method group +
  mirror `-=`.
- `+=` in `OnEnable` with `-=` in `OnDestroy` → a mirror pair from the lifetime table.
- `static event`, `EventBus.Publish`, `Messenger.Broadcast`, `GlobalMessagePipe` → instance events or injected
  MessagePipe.
- An SO channel raised and listened to inside one assembly → C# event.
- A `UnityEvent` field on a non-UI component → C# event.
- `using UniRx;` → R3.
- `: EventArgs` payload classes → `readonly struct`.
- `.Subscribe(` whose result is discarded → `AddTo(this)` or a bag.
- A handler raising an event whose handler raises another → explicit method sequence.
- UI `Update()` comparing Sim values to detect changes → subscribe ([standards/ui.md](standards/ui.md)).

## Sources

- Unity — Architect game code with ScriptableObjects (event channels, runtime sets) — https://unity.com/how-to/architect-game-code-scriptable-objects
- Unity Learn — Design Patterns (Unity 6), observer pattern — https://learn.unity.com/course/design-patterns-unity-6
- Unity — Level up your code with game programming patterns — https://unity.com/resources/level-up-your-code-with-game-programming-patterns
- Unity — Naming and code style tips for C# scripting — https://unity.com/how-to/naming-and-code-style-tips-c-scripting-unity
- Cysharp/R3 README and releases (1.3.1, 2026-05-19) — https://github.com/Cysharp/R3
- Cysharp/MessagePipe README — https://github.com/Cysharp/MessagePipe
- Unity Manual — Domain reloading (static event subscribers) — https://docs.unity3d.com/6000.3/Documentation/Manual/domain-reloading.html
- Ryan Hipple — Game Architecture with Scriptable Objects, Unite Austin 2017 — https://www.youtube.com/watch?v=raQ3iHhE_Kk

See also: [standards/scriptable-object-data.md](standards/scriptable-object-data.md) ·
[architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[standards/ui.md](standards/ui.md) · [standards/async.md](standards/async.md) ·
[architecture/dependency-injection.md](architecture/dependency-injection.md)
