# Unity Gaming Services

How the project uses Unity Gaming Services (UGS): packages, sign-in, rate limits, free tiers and service
credentials, plus Multiplayer Services Sessions (Lobby, Relay, Matchmaker), hosting and Vivox.
Save identity and cloud ownership are [standards/save-system.md](standards/save-system.md).
<!-- IF:unity.ugs.remote-config or unity.ugs.cloud-save or unity.ugs.analytics or unity.ugs.leaderboards or unity.ugs.economy -->
Remote Config, Cloud Save, Analytics, Access Control and Cloud Code authority are
[operations/live-ops.md](operations/live-ops.md).
<!-- /IF -->

## 1. Packages (6000.3 LTS pins, recorded in PROJECT_MAP.md)

| Package | Pin | Role |
|---|---|---|
| `com.unity.services.authentication` | 3.8.0 (2026-09-15) | player identity; required by every other service |
| `com.unity.services.multiplayer` | 2.3.3 (2026-09-15, Unity ≥ 6000.0) | Sessions: Lobby, Relay, Matchmaker, distributed authority; pulls Unity Transport 2.7.3 |
| `com.unity.services.vivox` | 16.12.1 (2026-09) | voice and text chat |
| `com.unity.services.lobby` · `.relay` · `.matchmaker`, standalone Multiplay SDK, Multiplayer Widgets | forbidden | SDKs deprecated in Unity 6.4; Widgets deprecated in 6.3 (Building Blocks or project UI instead) |

HARD RULE: Lobby, Relay and Matchmaker are used only through `com.unity.services.multiplayer` Sessions; a
standalone `.lobby`, `.relay` or `.matchmaker` services package in `Packages/manifest.json` fails review.

## 2. Initialization and sign-in

- The composition root runs `UnityServices.InitializeAsync(options)` and sign-in exactly once, with the
  app-lifetime token, before any other UGS call ([standards/async.md](standards/async.md)).
- `InitializationOptions.SetEnvironmentName` takes its value from the build: development builds use a
  non-production environment; only release builds use `production`.
- Anonymous accounts are bound to one device and are lost on reinstall: link a platform identity on first
  boot, and tell the player before the first cloud upload while the account is still anonymous.
- One external identity per provider per player ID; which identity keys the saves is owned by
  [standards/save-system.md](standards/save-system.md).
<!-- IF:unity.steam -->
- Steam: `SignInWithSteamAsync` / `LinkWithSteamAsync` with a ticket from
  `SteamUser.GetAuthTicketForWebApi(identity)` (identity string of 5–30 alphanumerics); every Steam App ID
  under the UGS project (full game, demo, playtest) resolves to the same Player ID.
<!-- /IF -->

<!-- IF:unity.ugs.lobby or unity.ugs.relay -->
## 3. Sessions

A Session bundles lobby membership, the Relay allocation or distributed-authority service, and matchmaking.
<!-- IF:unity.multiplayer -->
The topology is chosen in [architecture/netcode-architecture.md](architecture/netcode-architecture.md) §1.
<!-- /IF -->

| Need | Session setup | Constraint |
|---|---|---|
| Friends play together, one player hosts | `SessionOptions` + `WithRelayNetwork()`; others join by code | Relay hides player IPs; DTLS on native targets, WSS on Web |
| Public list of open games | session query with filters | ≤ 1 query/s per player (§4) |
| Queue by skill, region or mode | Matchmaker queues and pools; rules with relaxation steps | backfill needs a dedicated server |
| Casual game without a host process | `WithDistributedAuthorityNetwork()` | NGO 2.x only; never competitive |

```csharp
namespace {{ROOT_NAMESPACE}}.Core     // implemented in {{ROOT_NAMESPACE}}.Net; UI depends on the interface
{
    // Network session, not the Sim's GameSession; the implementation is the only MultiplayerService caller.
    public interface IOnlineSessionService
    {
        // results are codes: SESSION_OK, SESSION_FULL, SESSION_RATE_LIMITED, SESSION_VERSION_MISMATCH, ...
        Awaitable<string> HostAsync(int maxPlayers, bool isPrivate, CancellationToken ct);
        Awaitable<string> JoinByCodeAsync(string joinCode, CancellationToken ct);
        Awaitable LeaveAsync(CancellationToken ct);
        event Action<string> Ended;               // reason code, e.g. SESSION_HOST_LEFT
    }
}
```

- `MultiplayerService.Instance` appears only in the `IOnlineSessionService` implementation.
- Session and player properties carry display data only (display name, ready flag, build label): every member
  can read them, so auth tickets, IP addresses, save data and secrets never go into them.
- A client joins only a session whose `BuildLabel` property equals its own build label
  ([operations/versioning-and-release.md](operations/versioning-and-release.md)); a mismatch returns
  `SESSION_VERSION_MISMATCH` before the transport connects.
- Join codes are shown to the host and shared by players; they are never written to logs or analytics.
<!-- IF:unity.dedicated_server -->
- Server build, stripping and runtime rules:
  [multiplayer/dedicated-server-and-anticheat.md](multiplayer/dedicated-server-and-anticheat.md).
<!-- /IF -->
<!-- /IF -->

## 4. Rate limits and retries

| Call (per player unless noted) | Limit |
|---|---|
| Session / lobby query | 1 request/s |
| Session / lobby create | 20 requests/min |
| Session / lobby join | 1 request/s |
| Session / lobby update (properties) | 60 requests/min |
| Relay allocation, join code, join, list regions | 60 requests/min each |
| Cloud Code | 600 requests/min per player (shared with SDK calls) · 12,000 requests/min per service account |
| Cloud Save | 600 requests/min per player; above it HTTP 429 with `Retry-After` |
| Service-account calls | counted per IP — servers behind one NAT share one quota |

HARD RULE: no UGS request runs from `Update`, `FixedUpdate`, a network tick or a coroutine loop; UGS calls
happen on player actions and bounded timers, and every call site handles HTTP 429.

- On 429 wait the `Retry-After` seconds when present, otherwise 1 s, 2 s, 4 s; after 3 retries (kit
  heuristic) show an error state with its reason code — never retry in a tight loop.
- Session lists refresh on a player action or at most every 5 s (kit heuristic); property updates are
  coalesced to ≤ 1 per second per player.

## 5. Free tiers and cost model

| Service | Free tier (2026) |
|---|---|
| Relay | first 50 average monthly CCU; 3 GiB egress per CCU, ≤ 150 GiB/month |
| Lobby / Sessions | 10 GiB/month per regional group |
| Vivox | 5,000 PCU |
| Cloud Code | 1 M invocations, 20 compute hours, 1 GiB egress per month |
| Cloud Save | 5 GiB stored, 1 M reads, 1 M writes per month |
| Analytics | 50,000 MAU, 500 custom events per MAU |

- Before the first public playtest, PROJECT_MAP.md records a cost model: expected peak CCU, Relay egress per
  CCU-hour measured in a bot session, and the month in which the free tier runs out.

<!-- IF:unity.ugs.lobby or unity.ugs.relay -->
## 6. Hosting options

| Topology | UGS pieces | Paid for |
|---|---|---|
| Host (listen server) | Sessions + Relay | Relay CCU and egress |
| Distributed authority (NGO 2.x, casual only) | Sessions with distributed authority | service usage (pricing unverified) |
| Dedicated server | Sessions + Matchmaker + a server hosting provider | server fleet and provider fees |

- Multiplay Hosting moved to Rocket Science (live late Q1 2026): verify contract, regions and pricing before
  adoption; the chosen provider and its regions are recorded in PROJECT_MAP.md.
<!-- /IF -->

<!-- IF:unity.ugs.vivox -->
## 7. Vivox

- Vivox logs in after UGS sign-in and joins one channel per network session, named from the session id —
  never from player input; the player leaves the channel when the session ends.
- Positional (3D) channels only in 3D worlds where distance matters; menus, parties and 2D games use a
  non-positional group channel.
- Text chat ships only with Safe Text moderation enabled; every player can mute and block any other player
  from the roster screen.
- Consent and age rules for voice and text follow
  [operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md).
<!-- /IF -->

## 8. Service credentials and server-owned data

HARD RULE: service-account key IDs and secrets exist only in CI secrets and server environment variables —
never in a client build, an asset or source code.

- Service accounts are used only by CI deploys and server processes (dedicated servers, matchmaking
  backfill); their quota is counted per IP (§4).
<!-- IF:unity.ugs.remote-config or unity.ugs.cloud-save or unity.ugs.analytics or unity.ugs.leaderboards or unity.ugs.economy -->
- Access Control policies and Cloud Code as the only writer of server-owned data (currency, entitlements,
  scores): [operations/live-ops.md](operations/live-ops.md).
<!-- /IF -->

## Anti-patterns

- `com.unity.services.lobby` / `.relay` / `.matchmaker` or Multiplayer Widgets in the manifest — Sessions.
- `MultiplayerService.Instance` outside the `IOnlineSessionService` implementation.
- A session query or property update in `Update(` or a tick handler; a 429 retried at once or forever — §4.
- A second `UnityServices.InitializeAsync(` call site — one init in the composition root.
- Service-account key IDs or secrets in assets or C# strings — CI and server environment only.
- Positional Vivox channels in menus or 2D games; channel names built from player-typed text.

## Sources

- Unity — Multiplayer Services SDK manual — https://docs.unity.com/ugs/en-us/manual/mps-sdk/manual
- Unity — Multiplayer Services rate limits — https://docs.unity.com/ugs/en-us/manual/lobby/manual/rate-limits
- Unity — Gaming Services pricing — https://unity.com/products/gaming-services/pricing
- Unity — Relay introduction — https://docs.unity.com/ugs/manual/relay/manual/introduction
- Unity — Matchmaker overview — https://docs.unity.com/ugs/manual/matchmaker/manual/matchmaker-overview
- Unity — Vivox Unity SDK — https://docs.unity.com/ugs/en-us/manual/vivox-unity/manual/Unity/Unity
- Unity — What's new in Unity 6000.4.0 — https://unity.com/releases/editor/whats-new/6000.4.0
- Rocket Science — Multiplay joins Rocket Science — https://www.rocketscience.gg/multiplay/
- UGS Authentication — Steam sign-in — https://docs.unity.com/ugs/en-us/manual/authentication/manual/platform-signin-steam
- Cloud Code — Limits — https://docs.unity.com/en-us/cloud-code/modules/reference/limits
- Unity — Cloud Save REST API reference (600 req/min, 429) — https://docs.unity.com/legacy-services-docs/cloud-save/v1/

See also: [standards/async.md](standards/async.md) · [standards/save-system.md](standards/save-system.md) ·
[operations/versioning-and-release.md](operations/versioning-and-release.md) ·
[architecture/dependency-injection.md](architecture/dependency-injection.md)
