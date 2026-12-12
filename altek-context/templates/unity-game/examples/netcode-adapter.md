# Netcode adapter example — replicated interactables with late join

Reference adapter for `{{NETCODE}}`: scene-placed `NetworkBehaviour`s wrap the Sim's interaction authority,
replicate persistent state as a SyncVar / `NetworkVariable`, send momentary effects as RPCs, and pass a
late-join test. Authority and adapter rules:
[architecture/netcode-architecture.md](architecture/netcode-architecture.md). C# snippets show the type
only; the namespace follows the folder.

## 1. What travels how

| Data | Example | Carrier | A late joiner |
|---|---|---|---|
| Persistent state | door `Closed` / `Open` / `Locked` | one SyncVar / `NetworkVariable<byte>` per interactable | receives the current value on spawn |
| Momentary effect | creak sound, dust VFX | event RPC to observers | never receives it — correct |
| Client intent | "interact with this door" | server RPC without payload; the actor comes from the caller connection | — |
| Private result | reject code | RPC to the caller only | — |

## 2. Sim contract additions

Next to `IInteractionCommands`, `IInteractionAuthority` and `IntentResult` in `{{ROOT_NAMESPACE}}.Sim`:

```csharp
public enum InteractableState : byte { Closed = 0, Open = 1, Locked = 2 }   // values are never reused
public readonly struct InteractionEvent
{
    public readonly int Tick, ActorId, TargetId;
    public readonly InteractableState State;
    public InteractionEvent(int tick, int actorId, int targetId, InteractableState state)
    { Tick = tick; ActorId = actorId; TargetId = targetId; State = state; }
}
public readonly struct InteractionRejected
{
    public readonly int TargetId;
    public readonly string Code;                          // INTERACT_NO_ACTOR, INTERACT_OUT_OF_RANGE, …
    public InteractionRejected(int targetId, string code) { TargetId = targetId; Code = code; }
}
public interface IInteractionFeed                         // what Views read and hear
{
    InteractableState StateOf(int targetId);
    event Action<int> StateChanged;                       // target id; also raised when a snapshot arrives
    event Action<InteractionEvent> EventRaised;           // momentary effects only
    event Action<InteractionRejected> Rejected;           // reaches the requester only
}
```

The Sim's `InteractionSystem` implements `IInteractionAuthority` and `IInteractionFeed`: single-player Views
read it directly; every networked peer, host included, gives its Views an `InteractionMirror`.

## 3. Engine-free pieces

```csharp
// Scripts/Net/Interaction/InteractionMirror.cs — plain C#: replicated values → IInteractionFeed
public sealed class InteractionMirror : IInteractionFeed
{
    private readonly Dictionary<int, InteractableState> _states = new Dictionary<int, InteractableState>();
    public event Action<int> StateChanged;
    public event Action<InteractionEvent> EventRaised;
    public event Action<InteractionRejected> Rejected;
    public InteractableState StateOf(int targetId) =>
        _states.TryGetValue(targetId, out InteractableState state) ? state : InteractableState.Closed;
    public void ApplyState(int targetId, byte value)      // snapshot and every change; idempotent
    {
        var state = (InteractableState)value;
        if (_states.TryGetValue(targetId, out InteractableState current) && current == state) return;
        _states[targetId] = state;
        StateChanged?.Invoke(targetId);
    }
    public void RaiseEffect(in InteractionEvent e) => EventRaised?.Invoke(e);
    public void RaiseRejected(in InteractionRejected e) => Rejected?.Invoke(e);
}
// Scripts/Net/Interaction/ActorRoster.cs — server only: connection id → Sim actor id
public sealed class ActorRoster
{
    public const int k_NoActor = -1;                      // the Sim answers INTERACT_NO_ACTOR
    private readonly Dictionary<long, int> _actors = new Dictionary<long, int>();
    public void Bind(long connectionId, int actorId) => _actors[connectionId] = actorId;
    public void Unbind(long connectionId) => _actors.Remove(connectionId);
    public int ActorOf(long connectionId) => _actors.TryGetValue(connectionId, out int id) ? id : k_NoActor;
}
```

`InteractionCommands` (Net, plain C#) implements `IInteractionCommands` on every networked peer: it finds the
adapter by target id and calls its `RequestInteract()`.

## 4. The adapter

One `InteractableNetAdapter` sits on each scene-placed, server-owned door or chest. Spawn and the scene root's
`Initialize(...)` arrive in either order, so both call `TryStart…`, which starts each side once; the stop
hooks remove exactly what the start added. Each adapter filters Sim events by `_targetId` (kit heuristic:
above 200 interactables per scene, route events through one dictionary instead). Library member names
(FishNet `SyncVar<T>.OnChange`, `IsServerInitialized`, `TimeManager.OnTick`; NGO `RpcParams`,
`RpcTarget.Single(…, RpcTargetUse.Temp)`, `NetworkTickSystem`) are unverified against the kit research —
check them in the pinned package's API reference before copying.

<!-- IF:unity.netcode=fishnet -->
```csharp
// Scripts/Net/Interaction/InteractableNetAdapter.cs — FishNet 4.7
public sealed class InteractableNetAdapter : NetworkBehaviour
{
    [SerializeField] private int _targetId;                         // the Sim target this object shows
    private readonly SyncVar<byte> _state = new SyncVar<byte>();    // default settings: the server writes
    private InteractionSystem _sim;                                  // server only; null on a client
    private ActorRoster _roster;                                     // server only
    private InteractionMirror _mirror;                               // every peer
    private bool _isServing, _isListening;                          // server half / client half started
    public int TargetId => _targetId;
    public void Initialize(InteractionSystem sim, ActorRoster roster, InteractionMirror mirror)
    { _sim = sim; _roster = roster; _mirror = mirror; TryStartServer(); TryStartClient(); }
    public override void OnStartServer() { base.OnStartServer(); TryStartServer(); }
    public override void OnStartClient() { base.OnStartClient(); TryStartClient(); }
    public override void OnStopServer()
    { if (_isServing) _sim.EventRaised -= OnSimEvent; _isServing = false; base.OnStopServer(); }
    public override void OnStopClient()
    { if (_isListening) _state.OnChange -= OnStateChanged; _isListening = false; base.OnStopClient(); }
    public void RequestInteract() => InteractServerRpc();           // via InteractionCommands

    // spectator-safe: any client may call it — the actor comes from the caller connection, a connection
    // without an actor gets INTERACT_NO_ACTOR, and the Sim re-validates range and cooldown.
    [ServerRpc(RequireOwnership = false)]
    private void InteractServerRpc(NetworkConnection caller = null)
    {
        int client = caller.ClientId;
        IntentResult result = _sim.Interact(_roster.ActorOf(client), _targetId);
        if (result.Accepted) return;
        Debug.LogWarning($"INTERACT_REJECTED {result.RejectCode} client={client} target={_targetId}");
        RejectedTargetRpc(caller, result.RejectCode);
    }
    private void TryStartServer()
    {
        if (_isServing || !IsServerInitialized || _sim == null) return;
        _isServing = true;
        _sim.EventRaised += OnSimEvent;
        _state.Value = (byte)_sim.StateOf(_targetId);               // loaded saves replicate from the start
    }
    private void TryStartClient()
    {
        if (_isListening || !IsClientInitialized || _mirror == null) return;
        _isListening = true;
        _state.OnChange += OnStateChanged;
        _mirror.ApplyState(_targetId, _state.Value);                // snapshot first: late joiners start here
    }
    private void OnSimEvent(InteractionEvent e)
    {
        if (e.TargetId != _targetId) return;
        _state.Value = (byte)e.State;                               // persistent → SyncVar
        EffectObserversRpc(e.Tick, e.ActorId, (byte)e.State);        // momentary → not buffered
    }
    private void OnStateChanged(byte previous, byte next, bool asServer)
    { if (!asServer) _mirror.ApplyState(_targetId, next); }         // a host also gets the server-side call
    [ObserversRpc]
    private void EffectObserversRpc(int tick, int actorId, byte state) =>
        _mirror.RaiseEffect(new InteractionEvent(tick, actorId, _targetId, (InteractableState)state));
    [TargetRpc]
    private void RejectedTargetRpc(NetworkConnection target, string code) =>
        _mirror.RaiseRejected(new InteractionRejected(_targetId, code));
}
```

The server advances `SimDriver` from `TimeManager.OnTick` by `(float)TimeManager.TickDelta`
([multiplayer/fishnet-conventions.md](multiplayer/fishnet-conventions.md) §5).
<!-- /IF -->
<!-- IF:unity.netcode=ngo -->
```csharp
// Scripts/Net/Interaction/InteractableNetAdapter.cs — Netcode for GameObjects 2.13
public sealed class InteractableNetAdapter : NetworkBehaviour
{
    [SerializeField] private int _targetId;                         // the Sim target this object shows
    private readonly NetworkVariable<byte> _state = new NetworkVariable<byte>(
        0, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);
    private InteractionSystem _sim;                                  // server only; null on a client
    private ActorRoster _roster;                                     // server only
    private InteractionMirror _mirror;                               // every peer
    private bool _isServing, _isListening;                          // server half / client half started
    public int TargetId => _targetId;
    public void Initialize(InteractionSystem sim, ActorRoster roster, InteractionMirror mirror)
    { _sim = sim; _roster = roster; _mirror = mirror; TryStartServer(); TryStartClient(); }
    public override void OnNetworkSpawn() { TryStartServer(); TryStartClient(); }
    public override void OnNetworkDespawn()
    {
        if (_isServing) _sim.EventRaised -= OnSimEvent;
        if (_isListening) _state.OnValueChanged -= OnStateChanged;
        _isServing = _isListening = false;
    }
    public void RequestInteract() => RequestInteractRpc();          // via InteractionCommands

    // spectator-safe: any client may call it — the actor comes from the sender connection, a connection
    // without an actor gets INTERACT_NO_ACTOR, and the Sim re-validates range and cooldown.
    [Rpc(SendTo.Server)]
    private void RequestInteractRpc(RpcParams rpcParams = default)
    {
        ulong sender = rpcParams.Receive.SenderClientId;
        IntentResult result = _sim.Interact(_roster.ActorOf((long)sender), _targetId);
        if (result.Accepted) return;
        Debug.LogWarning($"INTERACT_REJECTED {result.RejectCode} client={sender} target={_targetId}");
        RejectedRpc(result.RejectCode, RpcTarget.Single(sender, RpcTargetUse.Temp));
    }
    private void TryStartServer()
    {
        if (_isServing || !IsSpawned || !IsServer || _sim == null) return;
        _isServing = true;
        _sim.EventRaised += OnSimEvent;
        _state.Value = (byte)_sim.StateOf(_targetId);               // loaded saves replicate from the start
    }
    private void TryStartClient()
    {
        if (_isListening || !IsSpawned || !IsClient || _mirror == null) return;
        _isListening = true;
        _state.OnValueChanged += OnStateChanged;
        _mirror.ApplyState(_targetId, _state.Value);                // snapshot first: late joiners start here
    }
    private void OnSimEvent(InteractionEvent e)
    {
        if (e.TargetId != _targetId) return;
        _state.Value = (byte)e.State;                               // persistent → NetworkVariable
        EffectRpc(e.Tick, e.ActorId, (byte)e.State);                 // momentary; NGO buffers no RPC
    }
    private void OnStateChanged(byte previous, byte current) => _mirror.ApplyState(_targetId, current);
    [Rpc(SendTo.ClientsAndHost)]
    private void EffectRpc(int tick, int actorId, byte state) =>
        _mirror.RaiseEffect(new InteractionEvent(tick, actorId, _targetId, (InteractableState)state));
    [Rpc(SendTo.SpecifiedInParams)]
    private void RejectedRpc(string code, RpcParams rpcParams) =>
        _mirror.RaiseRejected(new InteractionRejected(_targetId, code));
}
```

The server advances `SimDriver` from `NetworkManager.NetworkTickSystem.Tick` by `1f / NetworkConfig.TickRate`
([multiplayer/ngo-rules.md](multiplayer/ngo-rules.md) §5).
<!-- /IF -->
<!-- IF:unity.netcode in (mirror, fusion) -->
Mirror and Fusion 2 keep this shape with the primitives in
[architecture/netcode-architecture.md](architecture/netcode-architecture.md) §2: `[SyncVar]` or `[Networked]`
state, `[Command]` or `[Rpc]` intents, `[ClientRpc]` or `[Rpc]` effects.
<!-- /IF -->

## 5. Composition

- The gameplay scene root (an `ISceneRoot` in `{{ROOT_NAMESPACE}}.Net`) holds Inspector references to every
  `InteractableNetAdapter` in its scene, creates one `InteractionMirror` and one `InteractionCommands`, calls
  each adapter's `Initialize(...)` — Sim and roster are `null` on a client, where no Sim runs — and hands the
  Views `IInteractionFeed` (the mirror) and `IInteractionCommands`.
- A View reads `StateOf(targetId)` in its `Initialize`, then follows `StateChanged`, and plays effects from
  `EventRaised` only; a View that waits for the first change renders nothing for a late joiner.
- `ActorRoster.Bind` runs in the server's connection handler once the Sim accepts the player's join intent,
  `Unbind` on disconnect. The single-player `Update` driver does not run during a network session.

## 6. Late-join tests

```csharp
// Tests/EditMode/Interaction/InteractionLateJoinTests.cs — no network: the mirror is the client half
public sealed class InteractionLateJoinTests
{
    private const int k_Actor = 1, k_Targets = 3;

    [Test]
    public void LateJoin_AfterInteractions_MatchesAuthorityWithoutReplayedEffects()
    {
        InteractionSystem sim = TestSessions.Interactions(k_Targets, k_Actor, lockedTarget: 1);
        var replicated = new Dictionary<int, byte>();          // one SyncVar / NetworkVariable per target
        for (int target = 0; target < k_Targets; target++) replicated[target] = (byte)sim.StateOf(target);
        sim.EventRaised += e => replicated[e.TargetId] = (byte)e.State;   // the server half of OnSimEvent

        Assert.That(sim.Interact(k_Actor, 0).Accepted, Is.True);
        Assert.That(sim.Interact(k_Actor, 2).Accepted, Is.True);

        var late = new InteractionMirror();                    // TryStartClient after the fact: values only
        int lateEffects = 0;
        late.EventRaised += e => lateEffects++;
        foreach (KeyValuePair<int, byte> pair in replicated) late.ApplyState(pair.Key, pair.Value);

        for (int target = 0; target < k_Targets; target++)
            Assert.That(late.StateOf(target), Is.EqualTo(sim.StateOf(target)));
        Assert.That(late.StateOf(1), Is.EqualTo(InteractableState.Locked));
        Assert.That(lateEffects, Is.Zero);
    }
}
```

The EditMode test gates every PR. The host plus late-joining client check of
[architecture/netcode-architecture.md](architecture/netcode-architecture.md) §6 is manual: it runs in
Multiplayer Play Mode 2.0 (6000.3) on every release candidate and after every netcode package upgrade
([development/testing.md](development/testing.md) §7):

| Step | Main Editor (host) | Virtual player 2 (client) |
|---|---|---|
| 1 | start the host, load the gameplay scene, open door 0 | — |
| 2 | — | join after step 1 |
| Pass | door 0 open; no `INTERACT_REJECTED` for door 0 in the host log | door 0 open, door 1 locked, no creak on join; interacting with door 1 shows a rejection on player 2 only |

## Anti-patterns

- `_state.Value =` outside `TryStartServer` or `OnSimEvent` — only the server writes replicated state.
- An effect RPC carrying state a late joiner needs — move it into the SyncVar / `NetworkVariable`.
- A View that only subscribes to `StateChanged` — read `StateOf` in `Initialize` first.
- A FishNet `OnChange` handler without the `asServer` check — a host applies the value twice.
- `RequireOwnership = false` or `[Rpc(SendTo.Server)]` without a `// spectator-safe:` reason above it.
- An `actorId` parameter on an intent RPC — resolve the actor from the caller connection.
- `Advance(` or `Tick(` from `Update()` during a network session — the library tick hook drives the Sim.

## Sources

- Netcode for GameObjects 2.13 — manual: https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@2.13/manual/index.html
- Netcode for GameObjects 2.13 — NetworkSceneManager: https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@2.13/manual/basics/scenemanagement/using-networkscenemanager.html
- FishNet — Remote Procedure Calls: https://fish-networking.gitbook.io/docs/guides/features/network-communication/remote-procedure-calls
- FishNet — TimeManager: https://fish-networking.gitbook.io/docs/fishnet-building-blocks/components/managers/time-manager
- Multiplayer Play Mode 1.5 manual (2.0 is the 6000.3 line): https://docs.unity3d.com/Packages/com.unity.multiplayer.playmode@1.5/manual/index.html
- Meszaros, xUnit Test Patterns — Humble Object: http://xunitpatterns.com/Humble%20Object.html

See also: [architecture/netcode-architecture.md](architecture/netcode-architecture.md) ·
[multiplayer/netcode-selection.md](multiplayer/netcode-selection.md) ·
[architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[development/testing.md](development/testing.md) · [examples/feature-example.md](examples/feature-example.md)
