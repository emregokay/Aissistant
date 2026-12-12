# Live ops on Unity Gaming Services

How the shipped game is tuned, switched and measured through Unity Gaming Services: Remote Config (tuning,
feature flags, kill switches, forced update), Cloud Save and Cloud Code as the authority over server-owned
player data, and the analytics event catalog. Consent and personal data are
[operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md); progression-save sync is
[standards/save-system.md](standards/save-system.md); Sessions, Relay and Vivox are
[multiplayer/services-ugs.md](multiplayer/services-ugs.md).

## 1. Services, packages and limits

| Service | Package | Used for |
|---|---|---|
| Remote Config | `com.unity.remote-config` 4.2 | tuning, flags, kill switches, forced update (§3) |
| Cloud Save | `com.unity.services.cloudsave` 3.4.1 (2026-06-10) | server-owned Player Data and Game Data (§4) |
| Cloud Code | `com.unity.services.cloudcode` (version unverified) | the only writer of server-owned data (§4) |
| Analytics | `com.unity.services.analytics` 6.3 | the event catalog (§5) |
| Authentication | pin and sign-in order: [multiplayer/services-ugs.md](multiplayer/services-ugs.md) §1–§2 | sign-in before any Cloud Save or Cloud Code call |

- Pins are exact `x.y.z` ([standards/project-settings.md](standards/project-settings.md) §1). Free tiers,
  rate limits and `429` handling: [multiplayer/services-ugs.md](multiplayer/services-ugs.md) §4–§5; Cloud
  Save per-player limits: [standards/save-system.md](standards/save-system.md) §6.
- Cloud Code modules are written for its limits: ≤ 15 s per call, request ≤ 1 MB, response ≤ 2 MiB, ≤ 20
  C# modules per project.
- Every monthly allowance has a dashboard alert at 80 % (kit heuristic).
- Remote Config keys, Access Control policies and Cloud Code sources are files in the repository, deployed per
  environment by CI with `ugs deploy`. A dashboard edit in `production` is allowed only as a kill-switch flip
  and is mirrored into the repository within 24 h (kit heuristic).

## 2. Boot and environments

| Step | Rule |
|---|---|
| 1. `UnityServices.InitializeAsync(options)` | runs in the async service init ([architecture/dependency-injection.md](architecture/dependency-injection.md)); `options.SetEnvironmentName(…)` from `BuildInfoConfig`: development flavour → `development`, release candidate → `production` |
| 2. Sign-in | Authentication (anonymous or platform identity) completes before any Cloud Save or Cloud Code call |
| 3. Remote Config fetch | parallel to the first scene load; boot waits ≤ 3 s (kit heuristic), then continues on cache or defaults |
| 4. Analytics | starts from the consent handler only ([operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) §4) |

HARD RULE: a development-flavour build never talks to the `production` environment — the environment name
comes from the single `BuildInfoConfig` → environment mapping in Core, never from a literal at a call site.

## 3. Remote Config: tuning, flags, kill switches

| Kind | Key | Type | Code default | Read | Retire |
|---|---|---|---|---|---|
| Tuning | `tune_<system>_<name>` | int, float, string | the shipped Data-asset value | at a session boundary | once it equals the default for 2 releases (kit heuristic) |
| Feature flag | `ff_<feature>` | bool | `false` (feature dark) | at the feature entry point | ≤ 2 releases after 100 % rollout (kit heuristic) |
| Kill switch | `ks_<feature>` | bool, `true` = off | `false` | at every entry into the feature | never |
| Forced update | `min_supported_build` | int | `0` | at boot and on resume | never |

HARD RULE: the game is fully playable with zero successful fetches — every key has a typed default in code or
in its Data asset, and a failed or slow fetch never blocks boot or gameplay.

HARD RULE: fetched values apply only at a session boundary (boot, return to the main menu, resume after
≥ 15 min in the background — kit heuristic), never during a match or level; only kill switches are re-read,
at feature entry.

- Precedence: fresh fetch → last fetch cached on disk → code default.
- Keys exist only as `k_` constants in `RemoteKeys.cs` (Core). The Sim receives a typed settings object
  built in Core, never a Remote Config type
  ([architecture/sim-view-separation.md](architecture/sim-view-separation.md)).
- Tuning values are clamped to the range of their Data asset before use; an out-of-range value logs one
  warning and falls back to the default
  ([standards/scriptable-object-data.md](standards/scriptable-object-data.md)).
- Every store, purchase, online mode, remote-content and user-generated-content entry point has a kill
  switch; flipping it is the first response to an exploit, before any hotfix.
- Rollouts ramp 1 % → 10 % → 50 % → 100 %, holding ≥ 24 h per step while the crash-free rate and the flag's
  target metric hold (kit heuristic).
- `min_supported_build` above the local build number shows a blocking update screen with the store link;
  offline single-player content stays playable.
<!-- IF:unity.multiplayer -->
- In a session, the host or server applies its own config and sends the tuning set with the session start;
  clients never apply locally fetched tuning to the shared Sim
  ([architecture/netcode-architecture.md](architecture/netcode-architecture.md)).
<!-- /IF -->

```csharp
using System.Threading;
using UnityEngine;

namespace {{ROOT_NAMESPACE}}.Core
{
    public enum SettingsOrigin { Default, Cached, Remote }

    public interface IRemoteSettings                      // the only type that wraps RemoteConfigService
    {
        SettingsOrigin Origin { get; }
        bool IsFeatureOn(string flagKey);                 // ff_* key; false unless fetched
        bool IsKilled(string killSwitchKey);              // ks_* key; false unless fetched
        int MinSupportedBuild { get; }                    // compared with BuildInfoConfig.BuildNumber
        int GetInt(string tuningKey, int fallback);       // caller clamps with its Data-asset range
        float GetFloat(string tuningKey, float fallback);
        Awaitable RefreshAsync(CancellationToken ct);     // session boundaries only
    }
}
```

## 4. Authority over player data

| Data | Store and access class | Written by |
|---|---|---|
| Progression save | per [standards/save-system.md](standards/save-system.md) | client, local-first |
| Profile other players read (display name, avatar id) | Player Data `public` | the owning client |
| Cosmetic, non-competitive state | Player Data `default` | client |
| Currency, entitlements, unlocks, reward-gating progress | Player Data `protected` or Economy | Cloud Code or game server only |
| Live-event definitions, schedules, global tables | Game Data custom items | Cloud Code or a service-account CI job only |
| Leaderboard scores | Leaderboards, `best` or `total` strategy set server-side | Cloud Code only |

HARD RULE: currency, entitlement, unlock and leaderboard writes run only in Cloud Code or on a dedicated
server; `AddCurrency(`, `IncrementBalanceAsync(` and `AddPlayerScoreAsync(` are unreachable from client
assemblies.

- The versioned Access Control policy denies `Player` `Write` on `urn:ugs:economy:/**` (allow
  `/**/purchases/*`) and on `urn:ugs:leaderboards:/v1/projects/*/leaderboards/*/scores/players/*`; a denied
  call returns 403.
- Cloud Code validates each write against a server-side record (score ≤ level maximum, duration ≥ minimum,
  inventory decrement) before applying it.
- Reward windows (daily rewards, live events) are checked in Cloud Code against server time; the client's
  `IClock` drives only the countdown display.

HARD RULE: no service-account key, token or other secret is in the client build — `global-metadata.dat` is
public; only Cloud Code and the dedicated server hold service credentials.

<!-- IF:unity.addressables -->
- Live-event content ships in remote Addressables groups; `ks_remote_content` falls back to bundled content
  ([standards/addressables-and-content.md](standards/addressables-and-content.md)).
<!-- /IF -->

## 5. Analytics event catalog

- `AnalyticsEvents.cs` (Core) is the single catalog: each custom event has a `k_` name constant, typed
  parameters, one record method and a comment naming the question it answers.
- Names are camelCase `objectVerbPast` (`levelCompleted`, `storeItemPurchased`); parameters are camelCase with
  the unit in the name (`durationSec`, `priceCents`).
- A changed meaning is a new event name — names are never reused. The dashboard event definitions are updated
  from the catalog before the build that sends a new event ships.
- Budget: the custom-event allowance per MAU ([services-ugs](multiplayer/services-ugs.md) §5) ÷ expected
  sessions per player per month — 500 ÷ 30 sessions ⇒ ≤ 16 events per session. High-frequency actions
  aggregate into one summary event per level or session.
- An `AnalyticsReporter` in Core subscribes to Sim events and records them; the Sim never references
  analytics ([architecture/game-architecture.md](architecture/game-architecture.md), Observer row).
- Parameters carry no personal data
  ([operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) §3).

## Anti-patterns

- `RemoteConfigService.Instance` outside the Core adapter, or a config read in `Update`, `FixedUpdate` or the
  Sim — read once at a session boundary into typed settings.
- An `await` on sign-in or a config fetch before the first scene without a timeout — cap it at 3 s.
- `SetEnvironmentName("production")` in a path a development build reaches — map from `BuildInfoConfig`.
- `AddCurrency(`, `IncrementBalanceAsync(`, `AddPlayerScoreAsync(` in client assemblies — call a Cloud Code
  endpoint.
- An event-name string literal outside `AnalyticsEvents.cs`, or a record call in `Update` — use the catalog
  constant and an aggregated summary event.
- A kill switch whose default disables its feature — offline and first-launch players get locked out.
- `ff_*` keys still in code 2 releases after full rollout — remove the flag and its dead branch.
- Service credentials in `StreamingAssets/`, `Resources/` or a C# literal — only Cloud Code or the server
  holds them.
- A `production` dashboard edit without the matching repository change — config drifts away from review.

## Sources

- Unity — Gaming Services pricing — https://unity.com/products/gaming-services/pricing
- Unity — Remote Config overview — https://docs.unity.com/ugs/manual/remote-config/manual/WhatsRemoteConfig
- Unity — Cloud Save Player Data — https://docs.unity.com/ugs/en-us/manual/cloud-save/manual/concepts/player-data
- Unity — Cloud Save Game Data — https://docs.unity.com/ugs/en-us/manual/cloud-save/manual/concepts/game-data
- Unity — Cloud Code server authority — https://docs.unity.com/en-us/cloud-code/server-authority
- Unity — Cloud Code access control — https://docs.unity.com/en-us/cloud-code/server-access-control
- Unity — Access Control — https://docs.unity.com/en-us/services/access-control
- Unity — Cloud Code limits — https://docs.unity.com/en-us/cloud-code/modules/reference/limits
- Unity — Leaderboards update strategies — https://docs.unity.com/en-us/leaderboards/concepts/update-strategies
- Unity — Analytics overview — https://docs.unity.com/ugs/en-us/manual/analytics/manual/overview

See also: [multiplayer/services-ugs.md](multiplayer/services-ugs.md) ·
[standards/save-system.md](standards/save-system.md) ·
[operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) ·
[operations/versioning-and-release.md](operations/versioning-and-release.md) ·
[architecture/sim-view-separation.md](architecture/sim-view-separation.md)
