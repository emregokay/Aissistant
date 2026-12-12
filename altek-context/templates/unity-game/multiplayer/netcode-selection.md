# Netcode selection

Which netcode library, topology, server tick and client-side model the game uses, and how the decision is
recorded as `{{NETCODE}}`. How the library attaches to the Sim (authority, adapters, single-player parity)
is [architecture/netcode-architecture.md](architecture/netcode-architecture.md); library rules: §5.

## 1. Decision order

1. **Authority.** Competitive, ranked, economy- or progression-affecting games are server-authoritative
   ([architecture/netcode-architecture.md](architecture/netcode-architecture.md) §1 owns that rule).
2. **Genre row** (§2) → topology, tick, client-side model; **platforms** (§4) → transport and relay.
3. **Scale.** More than 100 predicted entities per client (kit heuristic), or a system already on the
   Entities tier of [architecture/ecs-decision.md](architecture/ecs-decision.md) → Netcode for Entities.
4. **Cost and record.** Fill the netcode row in PROJECT_MAP.md (§6), with a dated cost model for a CCU- or
   cloud-priced library, before the first networked feature merges.

## 2. Genre table

| Genre (players) | Topology | Server tick | Client-side model | Candidates |
|---|---|---|---|---|
| Turn/step-based or low-tempo co-op: builder, management sim, cards (2–8) | host | 10–20 Hz | interpolation | FishNet, NGO, Mirror, PurrNet |
| Co-op at casual pace: party, puzzle (≤ 8) | host | 30 Hz | interpolation; NGO anticipation for the player's own actions | NGO, FishNet, PurrNet |
| Action co-op / PvE with fast avatars (≤ 8) | host or dedicated server | 30 Hz | local-avatar prediction | FishNet, Fusion 2 (Client Host), PurrNet |
| Casual social / drop-in, non-competitive | distributed authority / shared | 30 Hz | owner-simulated objects | NGO distributed authority, Fusion 2 (Shared) |
| Competitive shooter or action PvP (PC, console) | dedicated server | 60 Hz simulation, 30–60 Hz send | full prediction + lag compensation | Netcode for Entities, FishNet, Fusion 2 (Dedicated Server) |
| Fighting, sports, RTS (≤ 32) | deterministic lockstep/rollback; the server relays inputs | 60 Hz PC/console, 30 Hz mobile | input prediction + rollback | Photon Quantum 3 |
| Open world / MMO-lite | replication server + simulators, interest management | 10–30 Hz | interpolation | coherence, Mirror |
| Any real-time row on mobile | as the row | 30 Hz | as the row | as the row |

- A game with several modes takes the row of its most demanding mode (co-op campaign + ranked PvP → the
  competitive row).
- The Sim `dt` is 1 / server tick; the netcode's tick hook drives `SimDriver`
  ([architecture/sim-view-separation.md](architecture/sim-view-separation.md)).
- Netcode for Entities simulates at 60 Hz and may send at half or a third of that rate; its
  `ClientServerTickRate` settings are in [architecture/ecs-decision.md](architecture/ecs-decision.md).
- Serialization and transport cost at the chosen tick is budgeted in
  [standards/performance-budgets.md](standards/performance-budgets.md).

HARD RULE: the server tick comes from this table; a higher rate ships only with a network-profiler or Profiler
capture in the PR that shows the latency or correction problem it fixes.

HARD RULE: a row whose client-side model is prediction or rollback never picks NGO — NGO client anticipation
(`AnticipatedNetworkVariable<T>`) makes a player's own actions look immediate; it is not prediction.

## 3. Library catalog (checked 2026-09-28)

| Library | `unity.netcode` | Line for 6000.3 LTS | Topologies | Client-side model | Cost |
|---|---|---|---|---|---|
| Netcode for GameObjects (NGO) | `ngo` | 2.13.3 (2026-09-21); 3.0 requires the Unity version stated in its changelog (6.x, verify at adoption) and pulls Netcode for Entities | client-server, host, distributed authority (2.0+, via Multiplayer Services) | anticipation | free Unity package |
| Netcode for Entities | `netcode-entities` | 1.14.3 (2026-09-15); core package from 6.6; 7.0 requires Unity 6.7 (unreleased on 2026-09-28) | server-authoritative ECS, host | full prediction: per-ghost rollback, partial ticks | free Unity package |
| FishNet | `fishnet` | 4.7.3R (2026-09-02) | server-authoritative, host | prediction v2 with `PredictionRigidbody` | free, no CCU cap |
| Mirror | `mirror` | v96.11.3 (2026-09-17) | server-authoritative, host | none built in | MIT |
| PurrNet | none | version unverified | host or server, rules per object | PurrDiction rollback | MIT |
| coherence | none | version unverified | Replication Server + headless Simulators, coherence Cloud | interpolation | cloud-priced (unverified) |
| Photon Fusion 2 | `fusion` | minor version unverified | Dedicated Server, Client Host, Shared | client prediction + lag compensation | CCU-priced SaaS (unverified) |
| Photon Quantum 3 | `quantum` | minor version unverified | deterministic predict/rollback; the server relays inputs | input prediction + rollback | CCU-priced SaaS (unverified) |

- `{{NETCODE}}` names library and minor version (`FishNet 4.7`); PROJECT_MAP.md pins the exact version
  with the Unity stream. NGO 3.0 and Netcode for Entities 7.0 are stream changes, never patch bumps.
- Third-party libraries are pinned to a release tag or commit SHA in `Packages/manifest.json`; a library
  imported under `Assets/` records its version in PROJECT_MAP.md.

## 4. Platforms and services

| Constraint | Consequence for the choice |
|---|---|
| Steam, no dedicated servers | FishNet + FishySteamworks is the default; NGO needs a vendored community Steam transport or Unity Relay; Steam Networking Sockets is the API under both Steam transports |
| WebGL client | browsers have no UDP: a WebSocket transport only (NGO: Unity Transport over WSS through Relay) |
| Distributed authority | NGO topology hosted through a Multiplayer Services session (`com.unity.services.multiplayer` 2.3.3) |
| Internet play without port forwarding | a relay: Unity Relay, Steam Datagram Relay or the library vendor's cloud |
| CCU- or cloud-priced library (Photon Fusion 2 / Quantum 3, coherence Cloud) | dated cost model in the netcode row (§6) before adoption |

<!-- IF:unity.steam -->
- Steamworks, lobby flow and Steam Datagram Relay: [platforms/steam.md](platforms/steam.md).
<!-- /IF -->
<!-- IF:unity.ugs.relay -->
- Relay sessions, rate limits and free tier: [multiplayer/services-ugs.md](multiplayer/services-ugs.md).
<!-- /IF -->
<!-- IF:unity.dedicated_server -->
- Server build target, server-side limits and anti-cheat:
  [multiplayer/dedicated-server-and-anticheat.md](multiplayer/dedicated-server-and-anticheat.md).
<!-- /IF -->

## 5. Library rules

<!-- IF:unity.netcode=ngo -->
- NGO: [multiplayer/ngo-rules.md](multiplayer/ngo-rules.md).
<!-- /IF -->
<!-- IF:unity.netcode=fishnet -->
- FishNet: [multiplayer/fishnet-conventions.md](multiplayer/fishnet-conventions.md).
<!-- /IF -->
- Netcode for Entities: [architecture/ecs-decision.md](architecture/ecs-decision.md) (tick, prediction).
- Mirror, Fusion 2 and Quantum 3 map onto the adapter table in
  [architecture/netcode-architecture.md](architecture/netcode-architecture.md) §2; PurrNet and coherence add
  their state / intent / event / tick-hook row in that shape to PROJECT_MAP.md.

## 6. Decision record

This project uses **`{{NETCODE}}`**. PROJECT_MAP.md holds one netcode row with these fields:

| Field | Example |
|---|---|
| Library, exact version, Unity stream | FishNet 4.7.3R on 6000.3 LTS |
| `unity.netcode` | `fishnet` |
| Genre row (§2) and topology | co-op at casual pace; host |
| Server tick and Sim `dt` | 30 Hz; 1/30 s |
| Client-side model | interpolation |
| Transports | Tugboat (LAN, CI), FishySteamworks (Steam) |
| Relay, matchmaking, hosting | Steam Datagram Relay; Steam lobby |
| Cost model (CCU- or cloud-priced library only) | expected peak CCU × monthly price, dated, re-checked before launch |

HARD RULE: one netcode library per project — `Packages/manifest.json` and `Assets/` contain exactly one
library from §3, and the netcode row exists before the first networked feature merges.

HARD RULE: a CCU- or cloud-priced library is adopted only with a dated cost-model entry in the netcode row.

HARD RULE: switching libraries is a migration PR: a new netcode row, new adapters in `{{ROOT_NAMESPACE}}.Net`,
and zero changes to Sim assemblies.

## Anti-patterns

- `com.unity.netcode.gameobjects` next to a FishNet or Mirror folder — one library per project.
- `TickRate = 60`, or a FishNet `TimeManager` tick above the row value, with no capture in the PR — use §2.
- NGO for a prediction row, or hand-written prediction on top of NGO anticipation — a §2 prediction candidate.
- Distributed authority or Fusion Shared mode in a competitive title — a server-authoritative topology.
- `"com.unity.netcode.gameobjects": "3.` or `"com.unity.netcode": "7.` with `m_EditorVersion: 6000.3` — the
  6000.3 lines in §3.
- `{{NETCODE}}` recorded without a version ("FishNet") — library and minor ("FishNet 4.7").
- Photon or coherence packages in the project with an empty cost-model field — add the dated cost model.
- A netcode-switch PR that edits files in the Sim assemblies — only `{{ROOT_NAMESPACE}}.Net` changes.

## Sources

- NGO 3.0 — Distributed authority — https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@3.0/manual/terms-concepts/distributed-authority.html
- NGO 3.0 — Client anticipation — https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@3.0/manual/advanced-topics/client-anticipation.html
- NGO — GitHub releases — https://github.com/Unity-Technologies/com.unity.netcode.gameobjects/releases
- NGO — NetworkConfig.cs (`TickRate = 30`) — https://github.com/Unity-Technologies/com.unity.netcode.gameobjects/blob/develop/com.unity.netcode.gameobjects/Runtime/Configuration/NetworkConfig.cs
- Unity package registry — NGO — https://packages.unity.com/com.unity.netcode.gameobjects
- Netcode for Entities 7.0 — Introduction to prediction — https://docs.unity3d.com/Packages/com.unity.netcode@7.0/manual/intro-to-prediction.html
- FishNet — GitHub releases — https://github.com/FirstGearGames/FishNet/releases
- FishNet — TimeManager.cs (`_tickRate = 30`, range 1–240) — https://github.com/FirstGearGames/FishNet/blob/main/Assets/FishNet/Runtime/Managing/Timing/TimeManager.cs
- Mirror — Documentation — https://mirror-networking.gitbook.io/docs
- PurrNet — GitHub repository — https://github.com/PurrNet/PurrNet
- coherence — Overview — https://docs.coherence.io/overview
- Photon — Fusion — https://www.photonengine.com/fusion
- Photon — Quantum — https://www.photonengine.com/quantum

See also: [architecture/netcode-architecture.md](architecture/netcode-architecture.md) ·
[architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[architecture/ecs-decision.md](architecture/ecs-decision.md) ·
[standards/performance-budgets.md](standards/performance-budgets.md) ·
[examples/netcode-adapter.md](examples/netcode-adapter.md) · [PROJECT_MAP.md](PROJECT_MAP.md)
