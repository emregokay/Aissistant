# Netcode for GameObjects rules

NGO rules for `{{NETCODE}}`: package line, topology, replicated state vs RPCs, network prefabs, tick,
anticipation, transport and late join. Authority, the adapter contract and multiplayer tests are
[architecture/netcode-architecture.md](architecture/netcode-architecture.md); the library choice and tick
table are [multiplayer/netcode-selection.md](multiplayer/netcode-selection.md).

## 1. Package line

| Unity stream | NGO | Unity Transport | Notes |
|---|---|---|---|
| 6000.0–6000.3 LTS (template default) | 2.13.x; 2.13.3 released 2026-09-21 | 2.x: declared floor 2.6.0, resolves to 2.7.x beside Multiplayer Services 2.3 | `NetworkTransform` interpolates on the server clock from 2.13.3 |
| the stream named in the NGO 3.0 changelog (6.x, verify at adoption) | 3.0: changelog 2026-09-14, GitHub release 2026-09-21 | 6.7.0 | hard dependency on Netcode for Entities 7.0 (Entities, Burst, Collections); obsolete APIs become compile errors |

HARD RULE: a 6000.3 project pins NGO 2.13.3 or a later 2.13.x; `"com.unity.netcode.gameobjects": "3.` in its
`Packages/manifest.json` is a floor violation. Moving to 3.0 is a stream migration that records the ECS tier
first ([architecture/ecs-decision.md](architecture/ecs-decision.md)).

- NGO obsolete-API warnings (CS0618) are fixed in the PR that introduces them (3.0 turns them into errors).

## 2. Topology and connection

| `NetworkConfig.NetworkTopology` | Start | Use |
|---|---|---|
| `NetworkTopologyTypes.ClientServer` | `StartHost()` | co-op and friends sessions |
| `NetworkTopologyTypes.ClientServer` | `StartServer()` in the dedicated server build | competitive; economy or progression at stake |
| `NetworkTopologyTypes.DistributedAuthority` | a Multiplayer Services session (`WithDistributedAuthorityNetwork()`) | casual and non-competitive only |

- Distributed authority: every networked prefab sets its `NetworkObject` ownership flags explicitly —
  `SessionOwner` for session-wide state (score, match phase), `Distributable` only for objects whose authority
  may move between clients, `None` for everything else.
- Increment `NetworkConfig.ProtocolVersion` (unverified) in every PR that changes an RPC signature, a
  custom message or a `NetworkVariable` layout; NGO refuses clients whose network configuration differs.
- With `NetworkConfig.ConnectionApproval` on, the approval callback checks the payload's build version and
  platform, rejects with a `Reason` (unverified), and never accepts gameplay values (stats, inventory,
  currency) from it.

## 3. Replicated state, intents, events

| Data | NGO primitive | Rule |
|---|---|---|
| Persistent state a late joiner needs (score, phase, counts) | `NetworkVariable<T>`, `NetworkList<T>` | written by the server only |
| Client intent | `[Rpc(SendTo.Server, RequireOwnership = true)]` + `RpcParams` | actor = `rpcParams.Receive.SenderClientId` |
| Momentary event for everyone (VFX, sound) | `[Rpc(SendTo.ClientsAndHost)]` | carries no state |
| Event or catch-up for one client | `[Rpc(SendTo.SpecifiedInParams)]` + `RpcTarget.Single(clientId, RpcTargetUse.Temp)` (unverified) | one call per late join |
| Session message without an object (chat, ready check) | `NetworkManager.CustomMessagingManager` (unverified) named message | the server validates the sender |
| Continuous motion | `NetworkTransform`, `NetworkRigidbody` | no hand-written interpolation |

HARD RULE: gameplay `NetworkVariable`s keep `NetworkVariableWritePermission.Server`; `Owner` write permission
is used only where [architecture/netcode-architecture.md](architecture/netcode-architecture.md) §2 allows
owner authority (local-avatar movement in non-competitive co-op).

HARD RULE: a state-changing `[Rpc(SendTo.Server)]` declares `RequireOwnership = true` explicitly or carries a
`// spectator-safe:` comment that says why any client may call it (exception rules:
[architecture/netcode-architecture.md](architecture/netcode-architecture.md) §2).

- RPCs use the universal `[Rpc(SendTo.…)]` attribute; legacy `[ServerRpc]` / `[ClientRpc]` are not added.
  Method names end in `Rpc` (NGO code generation requires the suffix).
- A `NetworkVariable<T>` holds an unmanaged struct, an enum, a `FixedString32Bytes` / `FixedString64Bytes` or
  an `INetworkSerializable`; send ids and enums, never display strings.
- `NetworkVariable` and `NetworkList` fields are created at declaration or in `Awake`, never reassigned.
- Subscribe `OnValueChanged` and Sim events in `OnNetworkSpawn`; remove the same handlers in
  `OnNetworkDespawn` (symmetry rules: [standards/events-and-messaging.md](standards/events-and-messaging.md)).
- Delivery is reliable by default; `Delivery = RpcDelivery.Unreliable` only for cosmetic data the next tick
  supersedes. Step-based flows (trade, turn, purchase) stay reliable.

```csharp
using Unity.Netcode;

namespace {{ROOT_NAMESPACE}}.Net
{
    public sealed class ShopNetAdapter : NetworkBehaviour
    {
        private readonly NetworkVariable<int> _gold = new NetworkVariable<int>(
            0, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

        public override void OnNetworkSpawn() { }   // server: Sim events; client: _gold.OnValueChanged
        public override void OnNetworkDespawn() { } // removes exactly what OnNetworkSpawn added

        [Rpc(SendTo.Server, RequireOwnership = true)]
        private void RequestBuyRpc(int itemId, RpcParams rpcParams = default) { }    // one Sim call

        [Rpc(SendTo.ClientsAndHost)]
        private void PurchaseFxRpc(int itemId) { }                                   // event, no state
    }
}
```

## 4. Network prefabs and spawning

HARD RULE: every networked prefab is registered in exactly one `NetworkPrefabsList` asset that the
`NetworkManager` references; no prefab is registered directly on the `NetworkManager`.

- Spawning, despawning and ownership changes run in server code only
  ([architecture/netcode-architecture.md](architecture/netcode-architecture.md) §2): `Spawn()`,
  `SpawnWithOwnership(clientId)`, `ChangeOwnership(clientId)`, `Despawn()`.
- Frequently spawned objects (projectiles, pickups) come from a pool behind an
  `INetworkPrefabInstanceHandler` (unverified) registered with `NetworkManager.PrefabHandler`; pool sizing
  is in [standards/memory-and-pooling.md](standards/memory-and-pooling.md).

## 5. Tick and physics

- `NetworkConfig.TickRate` is the row value from
  [multiplayer/netcode-selection.md](multiplayer/netcode-selection.md) (NGO's default is 30).
- On the authority, the Sim adapter subscribes to `NetworkManager.NetworkTickSystem.Tick` in `OnNetworkSpawn`
  and advances `SimDriver` by `1f / NetworkConfig.TickRate` — one Sim tick per network tick.
- Networked physics (`NetworkRigidbody`): the network tick rate equals the fixed update rate (NGO time
  documentation). Set `NetworkConfig.TickRate` and `Time.fixedDeltaTime` as a pair in the boot configuration
  and record both in PROJECT_MAP.md; timestep rules:
  [standards/physics-and-animation.md](standards/physics-and-animation.md).
- Bytes per client are measured with the Multiplayer Tools 2.2 network profiler modules before and after any
  tick-rate or replication change.

## 6. Anticipation

- `AnticipatedNetworkVariable<T>` and `AnticipatedNetworkTransform` make the local player's own actions look
  immediate; the server value stays authoritative and overwrites the anticipated one.
- When stale server data must be applied and pending local input re-applied, set
  `StaleDataHandling.Reanticipate` and re-apply the input in `OnReanticipate`.
- Corrections are smoothed with `Smooth()` over ≤ 100 ms and only on visuals; server-side smoothing never
  feeds collision.

HARD RULE: anticipated values are presentation only — `Anticipate(` runs only on client code paths (View or
the client side of a Net adapter), and no intent, save or Sim input is computed from an anticipated `Value`.

## 7. Transport

| Case | Transport | Rule |
|---|---|---|
| LAN, direct IP, CI and PlayMode tests | `UnityTransport` | the only transport component on the `NetworkManager` |
| Internet host without port forwarding | `UnityTransport` + a Relay allocation from a Multiplayer Services session | DTLS on native targets |
| WebGL client | `UnityTransport` with `UseWebSockets` (unverified) + Relay | WSS only |
| Steam | community Steam Networking Sockets transport | vendored and pinned (below) |

<!-- IF:unity.ugs.relay -->
- Relay allocations come from the session service, never from standalone Relay calls:
  [multiplayer/services-ugs.md](multiplayer/services-ugs.md).
<!-- /IF -->
<!-- IF:unity.steam -->
HARD RULE: the NGO Steam transport (`com.community.netcode.transport.steamnetworkingsockets` 1.0.1 or
`com.community.netcode.transport.facepunch` 2.0.0) is community-maintained and declares no NGO version range:
vendor it under `Packages/` from a pinned commit SHA, own the fork, and rerun the host + late-join
Multiplayer Play Mode check over Steam on every NGO bump.

- Steamworks initialisation, lobby flow and Steam Datagram Relay: [platforms/steam.md](platforms/steam.md).
<!-- /IF -->

## 8. Late join

- NGO has no buffered RPCs: a late joiner receives every spawned `NetworkObject` and the current
  `NetworkVariable` values, nothing else.
- Extra catch-up (event history, running cooldowns): the joining client's adapter sends one
  `RequestSnapshotRpc` from `OnNetworkSpawn`; the server answers with one `SendTo.SpecifiedInParams` RPC.
- Session scene loads (`NetworkManager.SceneManager`, server only) and their late-join check:
  [architecture/scene-flow.md](architecture/scene-flow.md) §8.

## Anti-patterns

- `"com.unity.netcode.gameobjects": "3.` with `m_EditorVersion: 6000.3` — pin 2.13.x.
- `[ServerRpc]` / `[ClientRpc]` in new code — `[Rpc(SendTo.Server)]` / `[Rpc(SendTo.ClientsAndHost)]`.
- `[Rpc(SendTo.Server)]` on a mutator with neither `RequireOwnership = true` nor a `// spectator-safe:` note.
- `NetworkVariableWritePermission.Owner` on currency, inventory, score or progression — server write.
- `NetworkVariable<string>`, `NetworkVariable<List<` — ids or enums, `FixedString64Bytes`, `NetworkList<T>`.
- `new NetworkVariable` or `new NetworkList` inside `OnNetworkSpawn` — construct at declaration.
- `OnValueChanged +=` without the matching `-=` in `OnNetworkDespawn`.
- A prefab registered directly on the `NetworkManager` — add it to a `NetworkPrefabsList`.
- `Vector3.Lerp(` on a position read from a `NetworkVariable` — `NetworkTransform` interpolation.
- `Instantiate(` followed by `.Spawn(` for every projectile — a pooled `INetworkPrefabInstanceHandler`.
- `.Anticipate(` in Sim or server code; an intent built from an anticipated `Value`.
- A Steam transport referenced by git URL without a `#<sha>` suffix — vendor the pinned commit.

## Sources

- NGO 2.13 — Manual — https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@2.13/manual/index.html
- NGO 3.0 — Changelog — https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@3.0/changelog/CHANGELOG.html
- NGO — GitHub releases — https://github.com/Unity-Technologies/com.unity.netcode.gameobjects/releases
- NGO — package.json @ v2.13.3 — https://github.com/Unity-Technologies/com.unity.netcode.gameobjects/blob/v2.13.3/com.unity.netcode.gameobjects/package.json
- NGO — NetworkConfig.cs (`TickRate = 30`) — https://github.com/Unity-Technologies/com.unity.netcode.gameobjects/blob/develop/com.unity.netcode.gameobjects/Runtime/Configuration/NetworkConfig.cs
- NGO 3.0 — Client anticipation — https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@3.0/manual/advanced-topics/client-anticipation.html
- NGO 3.0 — Distributed authority — https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@3.0/manual/terms-concepts/distributed-authority.html
- Unity — Relay introduction — https://docs.unity.com/ugs/manual/relay/manual/introduction
- Unity — Multiplayer Services SDK manual — https://docs.unity.com/ugs/en-us/manual/mps-sdk/manual
- Unity — multiplayer-community-contributions (Steam transports) — https://github.com/Unity-Technologies/multiplayer-community-contributions

See also: [architecture/netcode-architecture.md](architecture/netcode-architecture.md) ·
[multiplayer/netcode-selection.md](multiplayer/netcode-selection.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md) ·
[examples/netcode-adapter.md](examples/netcode-adapter.md) ·
[development/testing.md](development/testing.md) ·
[standards/physics-and-animation.md](standards/physics-and-animation.md)
