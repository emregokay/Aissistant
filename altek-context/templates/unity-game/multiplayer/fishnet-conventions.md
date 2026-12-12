# FishNet conventions

FishNet rules for `{{NETCODE}}`: version line, SyncTypes vs RPCs, spawning and ownership, scenes, tick,
prediction v2, channels and transports. Authority, the adapter contract and multiplayer tests are
[architecture/netcode-architecture.md](architecture/netcode-architecture.md); the library choice and tick
table are [multiplayer/netcode-selection.md](multiplayer/netcode-selection.md).

## 1. Version

- FishNet 4.7.3R (2026-09-02) or later. PROJECT_MAP.md records the exact version and how it is imported
  (UPM git tag or package import).
- FishNet's no-break promise spaces major API changes at least 6 months apart: plan upgrades in those windows
  and fix FishNet obsolete warnings (CS0618) in the upgrade PR.
- Since 4.7, `NetworkCollision` / `NetworkTrigger` callbacks carry the `uint tick`; handlers written for 4.6
  are migrated in the bump PR.

HARD RULE: only FishNet "R" (release) versions ship; the pinned version in PROJECT_MAP.md ends in `R`, and
pre-release or beta builds stay on a branch.

## 2. SyncTypes vs RPCs

| Data | Mechanism | Why |
|---|---|---|
| Persistent state (currency, stock, game phase, day/time) | `SyncVar<T>`, `SyncList<T>`, `SyncDictionary<TKey, TValue>` | late joiners receive it on spawn |
| Countdown or elapsed time | `SyncTimer` (unverified) | sends start, pause and stop, not every tick |
| Momentary event (animation trigger, sound) | `[ObserversRpc]` | holds no state |
| Client request (intent) | `[ServerRpc]` | one direction: client → server |
| One player only (private result, catch-up snapshot) | `[TargetRpc]`, first parameter `NetworkConnection` | reaches one connection |
| Session or lobby message outside objects | broadcast: an `IBroadcast` struct through `ServerManager` / `ClientManager` | needs no `NetworkBehaviour` |

HARD RULE: only the server writes SyncTypes — `WritePermission.ServerOnly` (the default) is never changed;
clients change state only through `[ServerRpc]` intents.

- RPC data a late joiner must see moves into a SyncType. An event that late joiners need once uses
  `[ObserversRpc(BufferLast = true)]`, which replays only the last call.
- SyncTypes are `readonly` fields of the FishNet 4 classes (`SyncVar<T>` and siblings), created at
  declaration; the FishNet 3 `[SyncVar]` / `[SyncObject]` attributes are not used.
- A SyncType that changes every tick is throttled with its `SendRate` setting; send enums and ids, never
  display strings.
- `OnChange` callbacks receive `asServer`; on a host they run for both sides, so View updates run only when
  `asServer` is false.
- `[ServerRpc]` keeps FishNet's default `RequireOwnership = true`; `RequireOwnership = false` is allowed only
  on an intent RPC marked `// spectator-safe:` (exception owned by
  [architecture/netcode-architecture.md](architecture/netcode-architecture.md) §2). The acting player is
  `Owner` or the trailing `NetworkConnection caller = null` parameter, which FishNet fills with the sender.
- RPC method names end in their kind — `…ServerRpc`, `…ObserversRpc`, `…TargetRpc` — so one grep lists
  every network entry point.

```csharp
using FishNet.Connection;
using FishNet.Object;
using FishNet.Object.Synchronizing;

namespace {{ROOT_NAMESPACE}}.Net
{
    public sealed class ShopNetAdapter : NetworkBehaviour
    {
        private readonly SyncVar<int> _gold = new SyncVar<int>();   // written by the server only

        public override void OnStartServer() { }   // subscribe to Sim events; OnStopServer removes them
        public override void OnStartClient() { }   // _gold.OnChange += OnGoldChanged; OnStopClient removes it

        [ServerRpc]                                 // RequireOwnership = true (default)
        private void RequestBuyServerRpc(int itemId, NetworkConnection caller = null) { }   // one Sim call

        [ObserversRpc]
        private void PurchaseFxObserversRpc(int itemId) { }                                 // event, no state

        private void OnGoldChanged(int previous, int next, bool asServer) { }   // View update when !asServer
    }
}
```

## 3. Spawning, ownership, observers

- Spawn, despawn and ownership calls run in server code only
  ([architecture/netcode-architecture.md](architecture/netcode-architecture.md) §2):
  `ServerManager.Spawn(instance, ownerConnection)`, `Despawn()`, `GiveOwnership(conn)`, `RemoveOwnership()`.
- Player-controlled characters spawn with their owner; world objects (NPCs, pickups, doors) spawn without one.
- Ownership says whose input drives an object — never who may change its data.
- Networked prefabs are listed in the NetworkManager's `SpawnablePrefabs` asset
  (`DefaultPrefabObjects`, unverified), committed in the same PR as the prefab.
- Projectiles and pickups despawn with `DespawnType.Pool` (unverified) into FishNet's object pool; pool
  sizing is in [standards/memory-and-pooling.md](standards/memory-and-pooling.md).
- Observers: small co-op (≤ 8 players sharing one area) keeps FishNet's default scene condition only; worlds
  where players spread out add a `DistanceCondition` or `GridCondition` (unverified) to the `ObserverManager`.

## 4. Scenes

Session scene loads go through FishNet's `SceneManager` on the server
([architecture/scene-flow.md](architecture/scene-flow.md) §8 owns that rule).

| Need | API |
|---|---|
| Shared world every client loads | `SceneManager.LoadGlobalScenes(SceneLoadData)` / `UnloadGlobalScenes(SceneUnloadData)` |
| Instanced content for some connections (dungeon, interior) | `SceneManager.LoadConnectionScenes(conn, SceneLoadData)` / `UnloadConnectionScenes(conn, SceneUnloadData)` |
| Several copies of one scene on the server (parallel matches) | `SceneLoadData.Options.AllowStacking = true` (unverified), each copy with its own physics scene |

- Every FishNet upgrade reruns the manual host + late-join Multiplayer Play Mode check on an additive
  scene set ([architecture/netcode-architecture.md](architecture/netcode-architecture.md) §6).

## 5. Tick

- The `TimeManager` tick rate is the row value from
  [multiplayer/netcode-selection.md](multiplayer/netcode-selection.md) (FishNet default 30, allowed range
  1–240); in FishNet the tick rate is also the send rate.
- The server adapter drives the Sim from `TimeManager.OnTick`, advancing `SimDriver` by
  `(float)TimeManager.TickDelta` — one Sim tick per network tick.
- With prediction, the `TimeManager` physics mode is `TimeManager` so physics steps on the tick; without
  prediction Unity's own physics step stays
  ([standards/physics-and-animation.md](standards/physics-and-animation.md)).

## 6. Prediction v2

Use it only when the selection row demands client prediction (action or competitive); low-tempo co-op
interpolates and contains no prediction code.

- Input is an `IReplicateData` struct consumed by one `[Replicate]` method; server state is an
  `IReconcileData` struct created in `CreateReconcile()` (unverified) and applied by one `[Reconcile]`
  method.
- Replicate code runs again during replays: one-shot effects (sound, VFX, UI) fire only when the
  `ReplicateState` is not a replay.
- Visuals sit on a child graphical object that FishNet smooths; gameplay never reads the graphical transform.

HARD RULE: forces on predicted bodies go only through `PredictionRigidbody` (`AddForce`, `Velocity`), and
`Simulate()` runs inside the `[Replicate]` method; `Rigidbody.AddForce(` or `.velocity =` on a predicted
object is forbidden.

HARD RULE: collisions and triggers on predicted objects use `NetworkCollision` / `NetworkTrigger`, never
`OnCollisionEnter` / `OnTriggerEnter`.

## 7. Channels

- Step-based flows (trade, turn actions, purchases, chat) use `Channel.Reliable`, the default.
- Continuous data the next tick supersedes (movement input, aim) uses `Channel.Unreliable`, chosen with a
  trailing `Channel channel = Channel.Unreliable` RPC parameter.
- Intents that change economy or progression are never sent unreliable.

## 8. Transports

| Build | Transport |
|---|---|
| LAN, CI, PlayMode tests | Tugboat (FishNet's UDP default) |
| Steam | FishySteamworks (Steamworks.NET, connects by SteamID64 through Steam relay); FishyFacepunch when the project uses Facepunch.Steamworks |
| Several at once (Steam + LAN) | Multipass |

- One transport per build, or Multipass with the active transport chosen at boot through the
  `TransportManager`.
- Transport types appear only in the Net bootstrap, which can select Tugboat in any build configuration so
  tests never need Steam.

<!-- IF:unity.steam -->
- FishySteamworks runs on Windows, macOS and Linux only.
- Two builds on one machine and one Steam account cannot connect through FishySteamworks: test host + client
  inside one build (host mode) or on two machines with two Steam accounts.
- Steamworks initialisation, lobby flow and Steam Datagram Relay: [platforms/steam.md](platforms/steam.md).
<!-- /IF -->

## Anti-patterns

- `[SyncVar]`, `[SyncObject]` attributes — `readonly SyncVar<T>` / `SyncList<T>` fields.
- `WritePermission.ClientUnsynchronized` on gameplay state — the server writes; clients send `[ServerRpc]`.
- `[ServerRpc(RequireOwnership = false)]` with no `// spectator-safe:` comment above it — keep the default.
- An `[ObserversRpc]` carrying state a late joiner needs, without `BufferLast` — a SyncType.
- `Rigidbody.AddForce(`, `.velocity =`, `OnCollisionEnter(` on a predicted object — `PredictionRigidbody`,
  `NetworkCollision`.
- A `[Replicate]` method in a low-tempo co-op game — interpolation only.
- `UnityEngine.SceneManagement.SceneManager.LoadScene` during a session — FishNet `SceneManager`.
- `Instantiate(` followed by `ServerManager.Spawn(` for every projectile — `DespawnType.Pool`.
- `SyncVar<string>` or RPC `string` parameters carrying display text — string content ids
  ([standards/scriptable-object-data.md](standards/scriptable-object-data.md)), enums or reject codes.
- A FishNet version without the `R` suffix in PROJECT_MAP.md.
- `using FishySteamworks` outside the Net bootstrap.

## Sources

- FishNet — Documentation home — https://fish-networking.gitbook.io/docs
- FishNet — GitHub releases — https://github.com/FirstGearGames/FishNet/releases
- FishNet — Remote Procedure Calls — https://fish-networking.gitbook.io/docs/guides/features/network-communication/remote-procedure-calls
- FishNet — TimeManager component — https://fish-networking.gitbook.io/docs/fishnet-building-blocks/components/managers/time-manager
- FishNet — TimeManager.cs (`_tickRate = 30`, range 1–240) — https://github.com/FirstGearGames/FishNet/blob/main/Assets/FishNet/Runtime/Managing/Timing/TimeManager.cs
- FishNet — PredictionRigidbody — https://fish-networking.gitbook.io/docs/guides/features/prediction/predictionrigidbody
- FishNet — Scene management — https://fish-networking.gitbook.io/docs/guides/features/scene-management
- FishySteamworks — GitHub — https://github.com/FirstGearGames/FishySteamworks
- FishyFacepunch — GitHub — https://github.com/FirstGearGames/FishyFacepunch

See also: [architecture/netcode-architecture.md](architecture/netcode-architecture.md) ·
[multiplayer/netcode-selection.md](multiplayer/netcode-selection.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md) ·
[examples/netcode-adapter.md](examples/netcode-adapter.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[development/testing.md](development/testing.md)
