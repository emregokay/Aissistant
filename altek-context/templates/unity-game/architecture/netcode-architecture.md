# Netcode architecture

How the network layer attaches to the Sim/View architecture for `{{NETCODE}}`: authority, adapters, data flow,
single-player parity and persistence ownership. Library choice and tick rates are
[multiplayer/netcode-selection.md](multiplayer/netcode-selection.md); the Sim/View contract is
[architecture/sim-view-separation.md](architecture/sim-view-separation.md).

## 1. Authority model

| Topology | Sim runs on | Allowed for | Offered by |
|---|---|---|---|
| Dedicated server | the server process only | competitive PvP; economy or progression at stake | NGO, Netcode for Entities, FishNet, Mirror, Fusion 2 (Dedicated Server) |
| Host (listen server) | the host process (server + local client) | co-op and friends sessions without a ranked economy | NGO, FishNet, Mirror, PurrNet, Fusion 2 (Client Host) |
| Distributed authority / shared | each client for the objects it owns; a session owner coordinates | casual, non-competitive sessions only | NGO 2.x distributed authority (Multiplayer Services), Fusion 2 (Shared) |
| Deterministic lockstep / rollback | every peer runs the full Sim; the server relays inputs | fighting, RTS, sports, ≤ 32 players | Photon Quantum 3 |

- Server-authoritative (dedicated or host) is the default; the topology is recorded in PROJECT_MAP.md next to
  `{{NETCODE}}`.
- A host session ends when the host leaves: clients return to the main menu with a message that progress
  lives in the host's world. Host migration is built only when the netcode provides it and the manual
  Multiplayer Play Mode check (§6) covers the hand-over.

HARD RULE: competitive or economy/progression-affecting games never use distributed authority or shared
mode, and never set `OwnershipStatus.Distributable` on gameplay-critical objects.

## 2. The network is an adapter

```text
client: View -> command interface -> client adapter -> RPC -> server adapter -> Sim authority API
server: Sim event / state -> server adapter -> replicated state + event RPC -> client adapter -> View
```

HARD RULE: Sim assemblies reference no netcode assembly; `{{ROOT_NAMESPACE}}.Net` uses the Sim only through
its public API and events ([standards/assemblies.md](standards/assemblies.md) owns the graph).

HARD RULE: a `NetworkBehaviour` is an adapter — an RPC handler makes one Sim call, and a Sim event becomes
replicated state or an event RPC; rule conditions and authoritative copies of Sim state never live in it.

HARD RULE: the acting player comes from the RPC's sender connection, never from the payload; clients send
intents, never outcomes (damage, currency deltas, timestamps).

- Server RPCs keep the library's ownership check. `RequireOwnership = false` is allowed only on an intent
  RPC for an object any player may use (door, shop, pickup): a `// spectator-safe:` comment above it says
  why, and the handler takes the actor from the sender connection.
- Views depend on per-feature command and event interfaces. In single-player a Core forwarder implements them
  by calling the Sim authority API with the local player id; on a client the Net adapter implements them by
  sending RPCs and exposing replicated state. View code is identical in both modes.
- The authority validates every intent inside the Sim (ownership, range, cooldown) and returns an
  `IntentResult` ([architecture/sim-view-separation.md](architecture/sim-view-separation.md)); a rejection
  is logged with its code and changes nothing.
- Persistent state travels as replicated state, so late joiners receive it; momentary effects travel as
  event RPCs. The library rules docs (§5) map this split onto their primitives.
- AI, spawners and world simulation tick only on the authority; clients receive results (positions,
  animation state). Spawning, despawning and ownership changes run only in server code paths.
- On the authority the adapter advances the Sim once per network tick from the netcode's tick hook, never
  from `Update`; tick rates per genre are in
  [multiplayer/netcode-selection.md](multiplayer/netcode-selection.md).
- Clients interpolate replicated state; client-side prediction is added only when that genre table demands
  it. Owner-authoritative movement of the local avatar is allowed only in non-competitive co-op; currency,
  inventory, progression and combat outcomes are never client-authoritative.

```csharp
namespace {{ROOT_NAMESPACE}}.Sim   // no UnityEngine, no netcode reference
{
    public interface IInteractionCommands     // what a View may request; forwarder or client adapter
    {
        void RequestInteract(int targetId);
    }

    public interface IInteractionAuthority    // the Sim's authority API; called on the server/host only
    {
        IntentResult Interact(int actorId, int targetId);   // actorId from the sender connection
        event Action<InteractionEvent> EventRaised;         // replicated or broadcast by the adapter
    }
    // IntentResult (Accepted, RejectCode such as "INTERACT_OUT_OF_RANGE"): sim-view-separation.md
}
```

| `{{NETCODE}}` | Adapter base | Replicated state | Intent (client → server) | Event (server → clients) | Tick hook |
|---|---|---|---|---|---|
| NGO 2.13 | `NetworkBehaviour` | `NetworkVariable<T>` | `[Rpc(SendTo.Server)]` | `[Rpc(SendTo.ClientsAndHost)]` | `NetworkManager.NetworkTickSystem.Tick` |
| FishNet 4.7 | `NetworkBehaviour` | `SyncVar<T>`, `SyncList<T>` | `[ServerRpc]` | `[ObserversRpc]`, `[TargetRpc]` | `TimeManager.OnTick` |
| Mirror | `NetworkBehaviour` | `[SyncVar]`, `SyncList<T>` | `[Command]` | `[ClientRpc]`, `[TargetRpc]` | fixed-step server loop (no tick event) |
| Fusion 2 | `NetworkBehaviour` | `[Networked]` properties | `INetworkInput` struct, `[Rpc]` | `[Rpc]` | `FixedUpdateNetwork()` |
| Netcode for Entities | ghost components + systems | `[GhostField]` | `IInputComponentData`, `IRpcCommand` | `IRpcCommand` | server simulation / prediction groups |
| Quantum 3 | none: the Quantum simulation is the Sim | deterministic frame state | input struct | none: every peer simulates | Quantum frame |

## 3. Single-player parity

- Single-player runs the same Sim with no network layer: no NetworkManager starts and no
  `{{ROOT_NAMESPACE}}.Net` code executes; the composition root binds the local forwarders instead.
- Starting a host or server "just for offline play" is forbidden — it ties the single-player path to
  transport and tick settings.

## 4. Persistence, scenes, composition

- Only the authority process runs save I/O; clients have no save code path. The save is the Sim snapshot,
  never `NetworkBehaviour` or `NetworkObject` state ([standards/save-system.md](standards/save-system.md)).
- Scene changes in a session go through the netcode scene manager on the server
  ([architecture/scene-flow.md](architecture/scene-flow.md) §8); the NetworkManager lives in `S_Persistent`.
- Client and server compositions differ (authority API + server adapters vs command forwarders); both are
  built in the composition root, and multiplayer composition is one of the container triggers in
  [architecture/dependency-injection.md](architecture/dependency-injection.md).

## 5. Library and platform rules

<!-- IF:unity.netcode=ngo -->
- NGO primitives, topology flags and transport: [multiplayer/ngo-rules.md](multiplayer/ngo-rules.md).
<!-- /IF -->
<!-- IF:unity.netcode=fishnet -->
- FishNet primitives, spawning and scene loading:
  [multiplayer/fishnet-conventions.md](multiplayer/fishnet-conventions.md).
<!-- /IF -->
<!-- IF:unity.netcode=netcode-entities -->
- Netcode for Entities: the Sim is the set of server-world ECS systems; tick and prediction settings are in
  [architecture/ecs-decision.md](architecture/ecs-decision.md).
<!-- /IF -->
<!-- IF:unity.netcode=quantum -->
- Quantum: the deterministic Quantum simulation replaces the plain C# Sim for networked gameplay; Unity code
  is View only and submits inputs.
<!-- /IF -->
<!-- IF:unity.dedicated_server -->
- Server builds, server-side limits and anti-cheat:
  [multiplayer/dedicated-server-and-anticheat.md](multiplayer/dedicated-server-and-anticheat.md).
<!-- /IF -->
<!-- IF:unity.steam -->
- Steam transport and lobby flow: [platforms/steam.md](platforms/steam.md).
<!-- /IF -->
- Worked adapter with a late-join test: [examples/netcode-adapter.md](examples/netcode-adapter.md).

## 6. Tests

- Every intent has EditMode tests on the Sim for acceptance and for each reject code, with no network.
- Per PR, every replicated feature has one EditMode late-join test with no network: the adapter's state
  feeds a fresh client mirror, which must match the authority without replayed effects
  ([examples/netcode-adapter.md](examples/netcode-adapter.md) §6).
- On every release candidate and after each netcode upgrade, a manual Multiplayer Play Mode 2.0 check
  (6000.3) runs a host plus a late-joining client for every replicated feature; no automated two-peer
  PlayMode test is required ([development/testing.md](development/testing.md) §7).

## Anti-patterns

- `using Unity.Netcode;`, `using FishNet`, `using Mirror;` in a Sim file — move the code into a Net adapter.
- An RPC handler with rule conditions (`if (gold >= price)`) — one Sim call; the rule lives in the Sim.
- `RequireOwnership = false` with no `// spectator-safe:` comment above it — keep the ownership check (§2).
- `AddCurrency(`, `SetScore(`, `Unlock(` reachable from client code — send an intent; the authority computes.
- A player or actor id field inside an intent payload — take it from the sender connection.
- `StartHost()` / `StartServer()` on the single-player path — bind the local forwarders.
- `OwnershipStatus.Distributable` on gameplay-critical objects in a competitive title.
- Save or file I/O in a client code path — authority process only.
- `Tick(` on the Sim called from `Update()` on the server — drive it from the netcode tick hook.

## Sources

- NGO 3.0 — Distributed authority — https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@3.0/manual/terms-concepts/distributed-authority.html
- NGO 3.0 — Client anticipation — https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@3.0/manual/advanced-topics/client-anticipation.html
- Netcode for Entities 7.0 — Introduction to prediction — https://docs.unity3d.com/Packages/com.unity.netcode@7.0/manual/intro-to-prediction.html
- FishNet — Remote Procedure Calls — https://fish-networking.gitbook.io/docs/guides/features/network-communication/remote-procedure-calls
- FishNet — TimeManager — https://fish-networking.gitbook.io/docs/fishnet-building-blocks/components/managers/time-manager
- Mirror — Documentation — https://mirror-networking.gitbook.io/docs
- Photon — Fusion — https://www.photonengine.com/fusion
- Photon — Quantum — https://www.photonengine.com/quantum
- Steamworks — Anti-Cheat — https://partner.steamgames.com/doc/features/anticheat
- Unity Cloud Code — Server authority — https://docs.unity.com/en-us/cloud-code/server-authority
- Meszaros — Humble Object — http://xunitpatterns.com/Humble%20Object.html

See also: [architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[multiplayer/netcode-selection.md](multiplayer/netcode-selection.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md) ·
[standards/save-system.md](standards/save-system.md) ·
[examples/netcode-adapter.md](examples/netcode-adapter.md) ·
[architecture/dependency-injection.md](architecture/dependency-injection.md)
