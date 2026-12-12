# Dedicated server and anti-cheat

How the dedicated server is built, stripped, configured, run and guarded, and which client-integrity tools the
game adopts. Authority and intent validation are
[architecture/netcode-architecture.md](architecture/netcode-architecture.md); the server tick budget is
[standards/performance-budgets.md](standards/performance-budgets.md).

## 1. Server build

| Item | Rule |
|---|---|
| Packages (6000.3 LTS) | Dedicated Server 2.0.2 (needs ≥ 6000.3.0a5) · Multiplayer Play Mode 2.0.2 (needs ≥ 6000.3.0b10); both become core packages (3.0) in 6000.6 |
| Build Profile | one committed server profile per target: Linux Server (x86_64) by default; Windows Server only when the hosting provider requires it |
| Scripted build | `target = BuildTarget.StandaloneLinux64`, `subtarget = (int)StandaloneBuildSubtarget.Server` |
| Player settings | Dedicated Server Optimizations on — audio, input, canvas and rendering player-loop systems are removed |
| Launch | `-batchmode -nographics` plus the server arguments of §3 |
| Scenes | `S_Persistent` plus the content scenes the server simulates; menus and client-only scenes excluded |

HARD RULE: deployed server binaries come only from the Dedicated Server build profile; a client player started
with `-batchmode` is never deployed as a server.

- Addressables groups and subscenes (Scriptable Build Pipeline content) are not stripped by the server
  optimizations: the server build uses a curated group set (data, colliders, NavMesh) without textures,
  audio or VFX.
- CI builds the server profile on every merge to the main branch; job wiring is
  [operations/ci-pipeline.md](operations/ci-pipeline.md).
<!-- IF:unity.ugs.lobby or unity.ugs.relay -->
- Hosting provider, Matchmaker and backfill: [multiplayer/services-ugs.md](multiplayer/services-ugs.md) §6.
<!-- /IF -->

## 2. Server-only and client-only content

- Multiplayer Roles (Dedicated Server package) give GameObjects and components a role — Client, Server or
  both; content selection strips client-only content (renderers, audio, UI) from server builds and
  server-only content from client builds.
- Authority code — the Sim and the server side of the Net adapters — compiles into every build: the Editor,
  Multiplayer Play Mode and host sessions all run the server role.
- Server-only infrastructure (config reader, health log, admin commands, backfill, service-account calls)
  lives in `{{ROOT_NAMESPACE}}.Net.Server`, a Net feature asmdef with `defineConstraints: ["UNITY_SERVER"]`;
  develop it with the server Build Profile active. `UNITY_SERVER` is the Dedicated Server scripting symbol
  (unverified — confirm it in the first server build log).
- Debug and cheat commands compile only under `UNITY_EDITOR || DEVELOPMENT_BUILD`.

## 3. Configuration and runtime

```csharp
namespace {{ROOT_NAMESPACE}}.Net.Server
{
    public readonly struct ServerConfig               // read once at boot, then immutable
    {
        public ServerConfig(ushort port, int maxPlayers, string region)
        { Port = port; MaxPlayers = maxPlayers; Region = region; }
        public ushort Port { get; }                   // -port        | SERVER_PORT
        public int MaxPlayers { get; }                // -maxPlayers  | SERVER_MAX_PLAYERS
        public string Region { get; }                 // -region      | SERVER_REGION (logs, matchmaking)
    }

    public interface IServerConfigReader
    {
        // false + a SERVER_CONFIG_* code when a value is missing or out of range; the caller exits with 1
        bool TryRead(string[] args, out ServerConfig config, out string errorCode);
    }
}
```

- Each value comes from its command-line argument or environment variable (names above); secrets come only
  from environment variables — arguments are visible in process lists.
- A missing or out-of-range value stops the server with exit code 1 and its `SERVER_CONFIG_*` code before
  the transport listens. The tick rate is not a server argument: it is pinned in the netcode config
  ([multiplayer/netcode-selection.md](multiplayer/netcode-selection.md)).
- GameObject netcode: the Boot/settings service sets `Application.targetFrameRate` to the pinned network tick
  rate — a headless player has no vSync and otherwise runs uncapped (kit heuristic).
<!-- IF:unity.netcode=netcode-entities -->
- Netcode for Entities: `ClientServerTickRate.TargetFrameRateMode` is `Sleep` or `Auto`, never `BusyWait`;
  `MaxSimulationStepsPerFrame` bounds catch-up after a stall.
<!-- /IF -->
- Every 10 s (kit heuristic) the server logs one `SERVER_HEALTH` line: tick p50/p99 ms, connected players and
  total memory MB; the hosting provider's health probe is recorded in PROJECT_MAP.md.
- A tick whose work exceeds the whole tick interval — twice the budget in
  [standards/performance-budgets.md](standards/performance-budgets.md) — logs `SERVER_TICK_OVERRUN` with the
  tick number and duration.
- On a shutdown request the server refuses new connections, writes the authority save
  ([architecture/netcode-architecture.md](architecture/netcode-architecture.md) §4) and exits with code 0.

## 4. Server-side guards

These run before the intent validation owned by
[architecture/netcode-architecture.md](architecture/netcode-architecture.md) §2.

| Guard | Threshold (kit heuristic) | Action |
|---|---|---|
| RPC rate, per connection and RPC type | ≤ 2 × tick rate calls/s | drop the excess; log `NET_RPC_FLOOD` at 5 ×; disconnect at 10 × within 5 s |
| Input rate (speed hack) | ≤ 1.1 × tick rate inputs per wall-clock second | drop the excess; kick after 3 consecutive seconds above |
| Payload bounds | strings ≤ 128 chars, collections ≤ 64 entries unless the RPC documents a larger bound | reject with `NET_PAYLOAD_INVALID` |

HARD RULE: every client-to-server message passes the rate and payload guards before any adapter logic runs.

- Guards count with the server clock, never with timestamps a client sends.
- Every drop, reject and kick is logged with connection id, player id and code; a kick sends its reason code
  to the client.
- Sanctions are decided on the server from logged evidence; bans are stored server-side and checked when a
  player connects.
<!-- IF:unity.steam -->
- Steam: dedicated servers use Steam Datagram Relay to hide their IPs and absorb DoS
  ([platforms/steam.md](platforms/steam.md) §3). Game Bans go through `ICheatReportingService` from the
  backend with the publisher Web API key; Valve bans on the game's evidence and detects nothing for it.
<!-- /IF -->
<!-- IF:unity.ugs.remote-config or unity.ugs.cloud-save or unity.ugs.analytics or unity.ugs.leaderboards or unity.ugs.economy -->
- UGS Access Control and Cloud Code as the only writer of server-owned data, including temporary bans
  through player policies: [operations/live-ops.md](operations/live-ops.md).
<!-- /IF -->

## 5. Client integrity

| Situation | Pick | Steam Deck / Proton |
|---|---|---|
| Competitive PvP or economy at stake, PC | Easy Anti-Cheat through EOS Anti-Cheat: client + server module | runs once the developer enables Linux/Proton support |
| Publisher contract mandates BattlEye | BattlEye (Windows kernel driver) | manual configuration through Valve and BattlEye |
| Co-op, PvE, casual, mobile | none — server authority plus the §4 guards | n/a |

- The pick and its version are recorded in PROJECT_MAP.md. EOS Anti-Cheat integration pages could not be read
  during research (unverified): follow Epic's current guide and enable Linux support before Deck review.
- Legacy EAC runs under Proton without recompiling once its Unix module is active and `easyanticheat_x64.so`
  ships beside the Windows module.
- The client module reports and the server decides: a client report alone never bans.

HARD RULE: no kernel-space anti-cheat and no anti-tamper or DRM layer in a build that targets Steam Deck
Verified — Proton does not support kernel-space solutions.

- IL2CPP raises the reverse-engineering cost but protects nothing: `global-metadata.dat` lists every class,
  method and field name. Client builds use IL2CPP with managed stripping at Medium or higher
  ([standards/project-settings.md](standards/project-settings.md)).

HARD RULE: no secret — API key, HMAC key, service token, Web API key — is a string literal or serialized field
in a client assembly or asset; endpoints come from Remote Config or build-time variables.

## 6. Tests

- Multiplayer Play Mode runs the server role next to client players in the Editor (the 1.5 manual allows 4
  players — verify the 2.0.2 limit); Multiplayer Roles decide which player is the server.
- Each §4 guard has an EditMode test with a fake connection: at the threshold it passes, above it drops, and
  the disconnect path fires.
- CI smoke test on every server build: start it headless, connect one bot client, run 600 ticks (kit
  heuristic) and require exit code 0 with no `SERVER_TICK_OVERRUN`
  ([development/testing.md](development/testing.md)).

## Anti-patterns

- A client player launched with `-batchmode` as the deployed server — build the Dedicated Server profile.
- `#if UNITY_SERVER` around Sim or authority adapter code — the Editor and hosts must run it; gate only server
  infrastructure.
- Textures, audio or VFX in server Addressables groups — curate the server group set.
- A GameObject-netcode server that never sets `Application.targetFrameRate` — cap it at the tick rate.
- `BusyWait` frame-rate mode on a Netcode for Entities server — `Sleep` or `Auto`.
- `-tickRate` or other netcode settings overridable per server process — pin them in the netcode config.
- RPC parameters of type `string`, `List<` or arrays with no bound check — payload guard.
- Rate limits computed from a client-sent `Time.time` — server clock.
- A ban issued from a client anti-cheat report alone — server evidence first.
- Kernel anti-cheat, anti-tamper or DRM in a Deck-targeted depot.
- `apiKey = "`, `secret = "`, `"Bearer ` literals in runtime assemblies; secrets passed as command-line
  arguments.

## Sources

- Unity Manual — Dedicated Server introduction — https://docs.unity3d.com/6000.0/Documentation/Manual/dedicated-server-introduction.html
- Unity Manual — Dedicated Server optimizations — https://docs.unity3d.com/6000.0/Documentation/Manual/dedicated-server-optimizations.html
- Unity Manual — Editor command line arguments — https://docs.unity3d.com/6000.0/Documentation/Manual/EditorCommandLineArguments.html
- Unity Manual 6000.3 — Released packages — https://docs.unity3d.com/6000.3/Documentation/Manual/pack-safe.html
- Multiplayer Play Mode 1.5 manual — https://docs.unity3d.com/Packages/com.unity.multiplayer.playmode@1.5/manual/index.html
- Netcode for Entities 7.0 — Client and server worlds — https://docs.unity3d.com/Packages/com.unity.netcode@7.0/manual/client-server-worlds.html
- Steamworks — Anti-Cheat — https://partner.steamgames.com/doc/features/anticheat
- Steamworks — Steam Deck and Proton — https://partner.steamgames.com/doc/steamdeck/proton
- Steamworks — Steam Networking — https://partner.steamgames.com/doc/features/multiplayer/networking
- Epic — EOS Anti-Cheat — https://dev.epicgames.com/docs/game-services/anti-cheat
- BattlEye — https://www.battleye.com/
- Softanics — Does IL2CPP protect your code? — https://www.softanics.com/net-obfuscation/platforms/unity

See also: [architecture/netcode-architecture.md](architecture/netcode-architecture.md) ·
[multiplayer/netcode-selection.md](multiplayer/netcode-selection.md) ·
[standards/performance-budgets.md](standards/performance-budgets.md) ·
[operations/ci-pipeline.md](operations/ci-pipeline.md) · [development/testing.md](development/testing.md) ·
[standards/project-settings.md](standards/project-settings.md)
