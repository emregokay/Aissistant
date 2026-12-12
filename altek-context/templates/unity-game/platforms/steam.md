# Steam

How the game integrates Steamworks: wrapper, boot and AppId, networking and lobbies, Steam Cloud,
achievements, branches and Steam Deck Verified. Save format and cloud ownership are
[standards/save-system.md](standards/save-system.md); frame budgets are
[standards/performance-budgets.md](standards/performance-budgets.md).

## 1. Wrapper and assemblies

| Wrapper | Style | Version (date) | Steamworks SDK | License | Pick when |
|---|---|---|---|---|---|
| Steamworks.NET | 1:1 mapping of the C++ API, full coverage | 2025.164.1 (2025-08-02) | 1.64 | MIT | default; FishySteamworks requires it |
| Facepunch.Steamworks | idiomatic C#, async | 2.5.2 (2026-04-23) | — | MIT (single source) | the team prefers idiomatic C# and accepts partial API coverage |

HARD RULE: one Steamworks wrapper per project, and `using Steamworks;` appears only in the Steam adapter
assemblies below — never in Sim, Data, View or UI.

- `{{ROOT_NAMESPACE}}.Platform.Steam` (boot, achievements, cloud, Deck) and `{{ROOT_NAMESPACE}}.Net.Steam`
  (multiplayer lobby and transport) are adapter asmdefs ([standards/assemblies.md](standards/assemblies.md)):
  `includePlatforms` Editor, WindowsStandalone64, macOSStandalone, LinuxStandalone64; `defineConstraints`
  `["PLATFORM_STEAM"]`, a define that only Steam Build Profiles set — other stores compile no Steam code.
- Game code reaches Steam through Core interfaces such as `IAchievementService` (§6); non-Steam builds and a
  failed Steam init bind no-op implementations
  ([architecture/dependency-injection.md](architecture/dependency-injection.md)).

## 2. Boot, AppId and callbacks

`SteamPlatform` in `S_Persistent` owns the Steam lifecycle:

1. `SteamAPI.RestartAppIfNecessary(appId)` — when it returns true, quit; Steam relaunches the game.
2. `SteamAPI.Init()` — on failure log `STEAM_INIT_FAILED`, bind the no-op services and continue.
3. `SteamAPI.RunCallbacks()` once per frame — the overlay and every callback depend on it.
4. `SteamAPI.Shutdown()` on quit.

HARD RULE: Steam being unavailable never blocks single-player — lobbies, achievements and the cloud toggle
switch off and the game runs.

- `SteamUtils.IsSteamRunningOnSteamDeck()` selects the Deck quality preset on first boot.
- AppIds (full game, demo, playtest) are fields of one `SteamConfig` asset; the Steam Build Profile's
  scripting defines pick the one a build uses, and no other file holds an AppId literal. AppId 480
  (Spacewar) is allowed only until the game has its own AppId.

HARD RULE: `steam_appid.txt` exists only in the project root for Editor and development runs; it is never in
a build output or a depot (Steamworks.NET convention).

<!-- IF:unity.multiplayer -->
## 3. Networking and transports

- Steam networking is `ISteamNetworkingSockets` (connections) or `ISteamNetworkingMessages` (connectionless),
  routed through Steam Datagram Relay by default so player IPs stay hidden.
- A message is ≤ 512 KiB (`k_cbMaxSteamNetworkingSocketsMessageSizeSend`); send flags use the named constants
  `k_nSteamNetworkingSend_Reliable` (8), `_NoDelay` (4) and `_NoNagle` (1), never raw numbers.

HARD RULE: the legacy `ISteamNetworking` P2P API (`SendP2PPacket`, `ReadP2PPacket`) is never used.

| `{{NETCODE}}` | Steam transport | Status |
|---|---|---|
| FishNet | FishySteamworks (Steamworks.NET) · FishyFacepunch (Facepunch, MIT) | by FishNet's author; peer-to-peer mode on (relay, no IP exposure) |
| NGO | community `com.community.netcode.transport.steamnetworkingsockets` 1.0.1 or `.facepunch` 2.0.0 — or UGS Relay | not an official Unity product; NGO 2.13 compatibility undeclared |
| other | the netcode's own Steam transport over Steam Networking Sockets | recorded in PROJECT_MAP.md |

<!-- IF:unity.netcode=ngo -->
- Vendoring and upgrade checks for the NGO community transport: [multiplayer/ngo-rules.md](multiplayer/ngo-rules.md) §7.
<!-- /IF -->

- One transport per build, or a transport selector (FishNet `TransportManager`); a local transport (FishNet
  Tugboat, Unity Transport) stays selectable for automated tests and non-Steam builds.
- Two running builds on one Steam account cannot connect to each other: test host and client inside one
  build (Multiplayer Play Mode) or with two Steam accounts.

## 4. Lobby flow

```text
host:   CreateLobby(k_ELobbyTypeFriendsOnly, maxPlayers) -> LobbyCreated_t
        -> SetLobbyData(lobby, "HostAddress", hostSteamId64) + SetLobbyData(lobby, "BuildLabel", label)
        -> start server + local client
client: overlay invite / friends list -> GameLobbyJoinRequested_t -> JoinLobby(lobby) -> LobbyEnter_t
        -> compare "BuildLabel" -> GetLobbyData(lobby, "HostAddress") -> connect to that SteamID64
cold start from an invite: launch argument "+connect_lobby <lobbyId>" -> JoinLobby(lobbyId)
```

- `SteamLobbyService` (`{{ROOT_NAMESPACE}}.Net.Steam`) owns every matchmaking call and lobby callback. Lobby
  data keys are exactly `HostAddress` (host SteamID64) and `BuildLabel`; a client whose build label differs
  leaves with `LOBBY_VERSION_MISMATCH`.
- Lobby type defaults to FriendsOnly. The overlay invite (Shift+Tab) is the primary join path; the in-game
  Invite button opens `SteamFriends.ActivateGameOverlayInviteDialog(lobby)`.
- One lobby system per build: Steam lobbies or UGS Sessions, never both.
- SteamID64 identifies a player to Steam and in lobby data only — never as a save key or as the acting
  player of an RPC ([architecture/netcode-architecture.md](architecture/netcode-architecture.md) §2).
<!-- /IF -->

## 5. Steam Cloud

Which save files Steam owns — versus UGS or no cloud — is decided in
[standards/save-system.md](standards/save-system.md); this section configures Steam for those files.

| Setting | Rule |
|---|---|
| Mechanism | Auto-Cloud: one Windows root plus root overrides for macOS and Linux, so saves cross operating systems |
| Quotas | byte quota and file count per user set in Steamworks before the first public build |
| Size | one write ≤ 100 MiB (`k_unMaxCloudFileChunkSize`); one file ≤ 200 MiB; frequently and rarely changing data in separate files |
| Paths | include the Steam AccountID (`SteamUser.GetSteamID().GetAccountID()`) — unique per Steam user |
| Never clouded | device settings (graphics, resolution, audio device, bindings) — stored per device |

- Steam replicates after the game exits and before it launches; the game reads and writes local files only.
- The cloud toggle in Settings shows only when `SteamRemoteStorage.IsCloudEnabledForAccount()` and
  `IsCloudEnabledForApp()` are true; `SetCloudEnabledForApp` runs only from that player toggle.
- `GetQuota` before any write over 1 MiB (kit heuristic); `FileForget` for files that no longer sync.
- Dynamic Cloud Sync (Steam Deck suspend and resume): each logical save is wrapped in `BeginFileWriteBatch` /
  `EndFileWriteBatch`; on `RemoteStorageLocalFileChange_t` the game walks `GetLocalFileChangeCount` /
  `GetLocalFileChange` and reloads state from disk — it never merges in memory.

HARD RULE: Dynamic Cloud Sync is switched on in Steamworks only after a build with the
`RemoteStorageLocalFileChange_t` handler is live — switching it on earlier can lose player data.

- Before each release that touches saves, test Dynamic Cloud Sync with the Steam console commands
  `@cloud_testdynamicsyncapp`, `prepare_for_suspend` and `resume_suspended_games`.

## 6. Achievements and stats

```csharp
// {{ROOT_NAMESPACE}}.Core — Steam, console or no-op implementation
public interface IAchievementService
{
    void Unlock(string achievementId);          // Steam: SetAchievement, then StoreStats at once
    void AddToStat(string statId, int delta);   // cached until Flush
    void Flush();                               // checkpoints and level transitions only
}
```

- A Core listener maps Sim events to achievement ids held in one `AchievementIds` constants class whose
  values equal the Steamworks API names; the Sim never references `IAchievementService`.
- ≤ 100 achievements until the app qualifies for Steam profile features.
- `SteamUserStats.ResetAllStats(true)` only in the debug menu of development builds (`DEVELOPMENT_BUILD`).

HARD RULE: `StoreStats()` runs on an unlock, at checkpoints and at level transitions — never per frame.

## 7. Branches

- Release channels ([operations/versioning-and-release.md](operations/versioning-and-release.md)) map to
  branches: internal and QA builds → `internal` (password-protected), public test → `beta` (players opt
  in), release → `default`.
- CI uploads builds; a person sets a build live on each branch in Steamworks, and `default` never goes live
  from automation.

## 8. Steam Deck Verified

| Area | Requirement |
|---|---|
| Input | full controller support: every screen works with the gamepad ([standards/input.md](standards/input.md)) |
| Glyphs | prompts show the Deck's buttons through Steam Input glyphs; no keyboard or mouse prompts |
| Text | no glyph smaller than 9 px at 1280×800 (general floors: [standards/accessibility.md](standards/accessibility.md)) |
| Text entry | on-screen keyboard via `SteamUtils.ShowFloatingGamepadTextInput` or `ShowGamepadTextInput` |
| Performance | ≥ 30 fps at 1280×800 on default settings ([standards/performance-budgets.md](standards/performance-budgets.md)) |
| Launch | no launcher window: the game boots straight in |
| Settings, offline | graphics settings per device, never clouded; single-player runs without a connection |
| Suspend | Dynamic Cloud Sync handled (§5); the pause/suspend save flush follows [standards/save-system.md](standards/save-system.md) |

<!-- IF:unity.dedicated_server -->
- Anti-cheat must run under Proton; vendor choice and setup:
  [multiplayer/dedicated-server-and-anticheat.md](multiplayer/dedicated-server-and-anticheat.md) §5.
<!-- /IF -->

## Anti-patterns

- `using Steamworks;` in a Sim, Data, View or UI file — call through a Core interface.
- Steamworks.NET and Facepunch.Steamworks in one project — keep one wrapper.
- `SendP2PPacket(` or any other `ISteamNetworking` call — Steam Networking Sockets or Messages.
- `new AppId_t(` or an AppId literal outside `SteamConfig` — one config asset.
- `steam_appid.txt` in a build folder, depot script or installer.
- `Application.Quit()` after a failed `SteamAPI.Init()` — bind the no-op services and continue.
- `StoreStats()` inside `Update(`, `LateUpdate(` or a tick handler — unlocks and checkpoints only.
- Graphics, resolution or binding files inside an Auto-Cloud root — keep them per device.
- `CSteamID` or `m_SteamID` in the Sim or Data assemblies, or a SteamID64 as a save key.

## Sources

- Steamworks — Steam Networking — https://partner.steamgames.com/doc/features/multiplayer/networking
- Steamworks — steamnetworkingtypes — https://partner.steamgames.com/doc/api/steamnetworkingtypes
- Steamworks — Steam Cloud — https://partner.steamgames.com/doc/features/cloud
- Steamworks — ISteamRemoteStorage — https://partner.steamgames.com/doc/api/ISteamRemoteStorage
- Steamworks — Stats and Achievements — https://partner.steamgames.com/doc/features/achievements
- Steamworks — Branches (betas) — https://partner.steamgames.com/doc/store/application/branches
- Steamworks — Steam Deck compatibility review — https://partner.steamgames.com/doc/steamdeck/compat
- Steamworks — Getting your game ready for Steam Deck — https://partner.steamgames.com/doc/steamdeck/recommendations
- Steamworks.NET — https://steamworks.github.io/ · https://github.com/rlabrecque/Steamworks.NET/releases
- Facepunch.Steamworks — https://wiki.facepunch.com/steamworks/
- FishySteamworks — https://github.com/FirstGearGames/FishySteamworks
- Unity multiplayer-community-contributions — https://github.com/Unity-Technologies/multiplayer-community-contributions

See also: [standards/save-system.md](standards/save-system.md) · [standards/input.md](standards/input.md) ·
[standards/assemblies.md](standards/assemblies.md) ·
[standards/performance-budgets.md](standards/performance-budgets.md) ·
[operations/versioning-and-release.md](operations/versioning-and-release.md)
