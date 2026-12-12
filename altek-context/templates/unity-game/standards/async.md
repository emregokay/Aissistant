# Async, cancellation and threading

How runtime code waits, cancels and changes threads on Unity 6.3 LTS: the `Awaitable`/UniTask choice, tokens,
`async void`, thread affinity and where coroutines may remain. It is NOT scene-load sequencing
([architecture/scene-flow.md](architecture/scene-flow.md)), Jobs/Burst
([architecture/ecs-decision.md](architecture/ecs-decision.md)) or async tests
([development/testing.md](development/testing.md)).

## Library decision

| Need | Use | Note |
|---|---|---|
| Wait frames, seconds, a physics step, end of frame | `Awaitable.NextFrameAsync` / `WaitForSecondsAsync` / `FixedUpdateAsync` / `EndOfFrameAsync` | default; first-party since 6.0 |
| Await a Unity `AsyncOperation` (scene, bundle, `UnityWebRequest`) | `await op` or `Awaitable.FromAsyncOperation(op, ct)` | pass the token |
| Managed CPU work off the main thread (parse, compress, plan) | `Awaitable.BackgroundThreadAsync()` … `MainThreadAsync()` | plain C# data only |
| Bulk numeric work over arrays | Jobs + Burst | [architecture/ecs-decision.md](architecture/ecs-decision.md) |
| Await a one-shot callback | `AwaitableCompletionSource<T>` | completed exactly once |
| Third-party `Task` API (service SDKs, HTTP clients) | `await` the `Task` | never `.Result` |
| `WhenAll` / `WhenAny`, custom PlayerLoop timing, 0 B per-frame async loops | UniTask ≥ 2.5.11 (2026-05-19) | whole-project switch |
| Value streams over time (throttle, combine) | R3 | [standards/events-and-messaging.md](standards/events-and-messaging.md) |
| Existing coroutine code in View | coroutine — maintained, not extended | §Coroutines |

HARD RULE: one async library per project — project code declares `async Awaitable` methods or `async UniTask`
methods, never both; the library and its version are recorded in the package table of
[PROJECT_MAP.md](PROJECT_MAP.md).

- `Awaitable` is the default (first-party, no dependency). Adopt UniTask only when a UniTask row above is
  needed or MessagePipe is adopted (its Unity package requires UniTask). UniTask shipped nothing for 19 months
  between 2.5.10 (2024-10-03) and 2.5.11: pin the exact version.
- Under UniTask: `async UniTaskVoid` + `.Forget()` replaces `async void`, Unity async operations are awaited
  through its adapters (`ToUniTask`), and the UniTask Tracker window lists no task from an unloaded scene.

## Contract

```csharp
public sealed class ChestView : MonoBehaviour
{
    [SerializeField] private float _openSeconds = 0.4f;
    private CancellationToken _ct;

    private void Awake() => _ct = destroyCancellationToken;      // cached: unreadable once destroyed

    public void OnOpenClicked() => PlayOpenAsync(_ct).Forget();   // sync handler starts the flow

    private async Awaitable PlayOpenAsync(CancellationToken ct)   // `Async` suffix, token last
    {
        await Awaitable.WaitForSecondsAsync(_openSeconds, ct);
        // presentation only: the Sim has already applied the result
    }
}

public static class AwaitableExtensions
{
    // The only fire-and-forget path: awaits once, logs everything except cancellation.
    public static async void Forget(this Awaitable awaitable)
    {
        try { await awaitable; }
        catch (OperationCanceledException) { /* cancellation is not an error */ }
        catch (Exception e) { Debug.LogException(e); }
    }
}
```

## Awaitable rules

HARD RULE: an `Awaitable` is awaited exactly once, by its caller or by `Forget()` — instances are pooled and
not safe to await twice, so an `Awaitable` is never stored in a field, collection or variable awaited later.

- Every `Awaitable`/`Task`-returning method takes `CancellationToken ct` as its last parameter, forwards it to
  every call that accepts one, and ends its name in `Async`.
- Unity-facing async methods return `Awaitable` / `Awaitable<T>` (UniTask types when UniTask is the library);
  `Task` appears only where a .NET or SDK signature forces it.
- After awaiting anything that took no token (a `Task`, a callback bridge), call
  `ct.ThrowIfCancellationRequested()` before touching `this`, `transform` or scene objects.
- Cancellation is not an error: `OperationCanceledException` propagates through intermediate methods and is
  caught only by the outermost handler, which never logs it as an error.

HARD RULE: `async void` appears only in the `Forget()` helper and in outermost handlers (Unity messages, UI
and input callbacks), and such a body catches every exception — cancellation silently, the rest through
`Debug.LogException`. A synchronous handler calling `FooAsync(_ct).Forget()` is the preferred form.

## Cancellation sources

| Owner of the work | Token | Released by |
|---|---|---|
| MonoBehaviour | `destroyCancellationToken`, cached in `Awake` | Unity, on destroy |
| Plain C# service or presenter | its own `CancellationTokenSource` | `Cancel()` + `Dispose()` in its `Dispose()` |
| App-lifetime work (boot, persistent-scene services) | `Application.exitCancellationToken` | Unity, on quit or leaving Play Mode |
| One call with a deadline (network) | `CancellationTokenSource.CreateLinkedTokenSource(ct)` + `CancelAfter` | `using var` |

HARD RULE: every async flow that can outlive one frame is cancelled by its owner's lifetime — unlike
coroutines, `Awaitable` continuations keep running after the owning object is disabled or destroyed.

- Service start-up that awaits (asset preload, SDK initialisation) runs from the composition root with the
  app-lifetime token ([architecture/dependency-injection.md](architecture/dependency-injection.md)).
<!-- IF:unity.addressables -->
- Addressables handles are awaited with `await handle` or `handle.ToAwaitable(ct)` (Addressables 4.0); release
  rules live in [standards/addressables-and-content.md](standards/addressables-and-content.md).
<!-- /IF -->

## Thread affinity

HARD RULE: Unity APIs are called from the main thread only, and the main thread never blocks — `.Result`,
`.Wait()`, `GetAwaiter().GetResult()` and `Thread.Sleep` are forbidden in runtime code, and code run through
`Task.Run` never touches a Unity API.

- Leave with `await Awaitable.BackgroundThreadAsync()` and return with `await Awaitable.MainThreadAsync()`
  before the first Unity call; read main-thread-only values (`Application.persistentDataPath`, `Time.*`,
  transforms) before leaving.
- `ConfigureAwait(false)` is forbidden where Unity APIs follow the await — the continuation may resume off the
  main thread.
- Background code works on plain C# data and thread-safe calls (`Debug.Log*`, `Unity.Mathematics`);
  `UnityEngine.Pool` pools are main-thread only
  ([standards/memory-and-pooling.md](standards/memory-and-pooling.md)).
- Sim state has one writer, the main thread through `Tick(dt)`; background work receives copies and its result
  is applied on the main thread.

## Sim and presentation

HARD RULE: Sim code is synchronous — no `async`, `await`, `Awaitable` or `Task` in Sim assemblies; a wait is
Sim state advanced by `Tick(dt)` ([architecture/sim-view-separation.md](architecture/sim-view-separation.md)).

- View async flows (tweens, reveal sequences) are presentation only; the Sim never waits for them to finish.
- Scene loads are awaited by the scene-flow service only
  ([architecture/scene-flow.md](architecture/scene-flow.md)); save IO stays off the game loop
  ([standards/save-system.md](standards/save-system.md)).

## Coroutines

- New runtime code adds no `StartCoroutine(`; coroutines remain only in existing View code and in
  `[UnityTest]` Play Mode tests. A coroutine whose flow a change touches is rewritten as an `Awaitable` method
  in that change.
- A coroutine stops when its GameObject is deactivated or destroyed — never use one for work that must finish.
- Legacy coroutines cache yield instructions: a `WaitForSeconds` is created once, not per loop pass (UNT0038).
- Edit Mode tests cannot run coroutines ([development/testing.md](development/testing.md)).

## Anti-patterns

- `async void Update(` / `async void FixedUpdate(` — a new flow every frame → advance state in
  `Tick`/`Update`.
- `_ = LoadAsync(` or an `Awaitable` call whose result is dropped — exceptions vanish → `.Forget()`.
- An `Awaitable` in a field, list or dictionary → await it once where it is created.
- `.Result`, `.Wait()`, `GetAwaiter().GetResult()`, `Thread.Sleep(` in runtime code → `await`.
- `Task.Run(` around code touching `transform`, `GameObject` or `Application.*` → `BackgroundThreadAsync` on
  plain data.
- `ConfigureAwait(false)` in code that calls Unity APIs after the await → delete it.
- `WaitForSecondsAsync(1f)` without a token in a MonoBehaviour → pass the cached `_ct`.
- `destroyCancellationToken` read after an `await` → cache it in `Awake`.
- `catch (Exception)` in an intermediate method that swallows `OperationCanceledException` → let it propagate.
- `async`, `await` or `Task` in a Sim file → Sim state + `Tick(dt)`.
- `async Awaitable` and `async UniTask` in the same repository → one library.
- `StartCoroutine(` in new code; `yield return new WaitForSeconds(` inside a loop (UNT0038).

## Sources

- Unity Scripting API — Awaitable (6000.3) — https://docs.unity3d.com/6000.3/Documentation/ScriptReference/Awaitable.html
- Unity Scripting API — MonoBehaviour.destroyCancellationToken — https://docs.unity3d.com/6000.3/Documentation/ScriptReference/MonoBehaviour-destroyCancellationToken.html
- Unity Manual — Async/await support (6000.3) — https://docs.unity3d.com/6000.3/Documentation/Manual/async-await-support.html
- Cysharp/UniTask README and releases (2.5.11, 2026-05-19) — https://github.com/Cysharp/UniTask
- Cysharp/MessagePipe README (Unity package requires UniTask) — https://github.com/Cysharp/MessagePipe
- Microsoft.Unity.Analyzers rule index (UNT0038) — https://github.com/microsoft/Microsoft.Unity.Analyzers/blob/main/doc/index.md
- Unity Manual — Edit Mode vs Play Mode tests — https://docs.unity3d.com/6000.3/Documentation/Manual/test-framework/edit-mode-vs-play-mode-tests.html
- Addressables 4.0 changelog (`ToAwaitable`) — https://docs.unity3d.com/Packages/com.unity.addressables@4.0/changelog/CHANGELOG.html

See also: [standards/events-and-messaging.md](standards/events-and-messaging.md) ·
[architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[architecture/dependency-injection.md](architecture/dependency-injection.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[development/testing.md](development/testing.md)
