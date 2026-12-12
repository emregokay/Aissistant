# Save system

What a save contains and how it is serialized, versioned, written, verified and synced. Sim state design
belongs to [architecture/sim-view-separation.md](architecture/sim-view-separation.md), content ids to
[standards/scriptable-object-data.md](standards/scriptable-object-data.md).

## 1. Model

- A save is a snapshot of Sim state (`GameSession`) mapped to DTOs named `<Aggregate>SaveData` in
  `{{ROOT_NAMESPACE}}.Core`, one mapper per aggregate (`InventorySaveMapper`) in both directions; Sim types
  are never serialized directly, so a Sim refactor cannot break a save.
- The snapshot holds the Sim tick, the base seed, every `IRandom` stream state and content `id`s only. It is
  captured on the main thread between two Sim ticks, never during a tick or a scene transition; serialization
  and file IO run off the main thread on plain data, one save in flight at a time (later requests coalesce).

HARD RULE: a save file holds DTOs mapped from Sim state only — serializing a MonoBehaviour, ScriptableObject,
`NetworkBehaviour`, scene or Sim class directly (`JsonUtility.ToJson(this)`) is forbidden.

## 2. Serializer

| Need | Serializer | Version | Rule |
|---|---|---|---|
| Default: readable, diffable, cloud-synced, dictionaries | Newtonsoft JSON (`com.unity.nuget.newtonsoft-json`) | 3.2.2+ | `TypeNameHandling.None`; polymorphism through an explicit discriminator field |
| Binary size or load time over budget on the min-spec device | MemoryPack, `GenerateType.VersionTolerant` | 1.21.4 (2025-02-12) | source-generated, IL2CPP-safe |
| Payload shared with a non-.NET backend | MessagePack-CSharp | 3.1.10 (2026-09-23) | explicit integer or string keys |
| Flat DTO without dependencies (small settings files) | `JsonUtility` | engine | root is a `[Serializable]` class or struct; fields only; no `Dictionary<,>`, properties or polymorphism |

- Newtonsoft DTOs are plain `sealed` classes (no `[Serializable]`) with public get/set auto-properties and a
  parameterless constructor; `JsonUtility` DTOs follow [standards/csharp-style.md](standards/csharp-style.md)
  (serialized fields; C# 9: no `record`, no `init`). Every DTO survives managed stripping through `link.xml`
  or `[Preserve]` ([standards/project-settings.md](standards/project-settings.md)).
- Machine values are culture-invariant (`DateTime.UtcNow.ToString("o", CultureInfo.InvariantCulture)`);
  a fixture written under `tr-TR` or `de-DE` loads under `en-US`.

HARD RULE: `BinaryFormatter` never appears, and `PlayerPrefs` never holds gameplay state.

- `PlayerPrefs` holds at most 10 device preferences (kit heuristic); everything else is a save file.

## 3. Format, versioning and migration

A file is one header line (`SaveHeader` as JSON), `\n`, then the payload bytes (JSON or binary per §2);
`PayloadHash` (Unity.Collections `xxHash3.Hash64`) covers the payload bytes exactly as written.

```csharp
namespace {{ROOT_NAMESPACE}}.Core
{
    public interface ISaveService
    {
        Awaitable SaveAsync(string slot, CancellationToken ct);                 // snapshot now, IO off-thread
        Awaitable<SaveLoadResult> LoadAsync(string slot, CancellationToken ct); // verified + migrated
        void FlushNow();                                                        // pause, focus loss, quit
        // result codes: OK, SAVE_CORRUPT, SAVE_VERSION_TOO_NEW, SAVE_MIGRATION_FAILED, SAVE_DISK_FULL
    }
    public sealed class SaveHeader
    {
        public int SchemaVersion { get; set; }  // SaveSchema.Current when written
        public long SaveSeq { get; set; }       // +1 on every write of this profile
        public string WrittenUtc { get; set; }  // ISO 8601 round-trip ("o"), UTC
        public string DeviceId { get; set; }    // random GUID made at first boot, never a hardware id
        public Identity[] Owner { get; set; }   // Identity = { ProviderType, ProviderId }; ProfileId first
        public string ParentHash { get; set; }  // PayloadHash of the save this write replaced
        public string PayloadHash { get; set; } // xxHash3.Hash64 of the payload bytes, 16 hex chars
    }
}
```

- `SaveSchema.Current` is one `const int` in Core. Renaming, removing or re-typing a persisted field, or
  changing a content `id`, increments it and adds exactly one `ISaveMigration` (`int FromVersion`,
  `JObject Apply(JObject payload)`: pure, no IO, no Unity API); a new field with a safe default needs neither.
- JSON payloads migrate on the JSON tree (old DTO shapes no longer exist in code); binary payloads keep one
  frozen DTO type per schema version (`InventorySaveDataV3`). Load runs every step up to `Current` in order
  before mapping to the Sim; a file above `Current` (from a newer build) is never loaded or overwritten.
- Fixtures `v<N>.sav`, one per released `SchemaVersion`, sit beside the EditMode tests and are never edited:
  an EditMode test per PR upgrades each to `Current` and asserts key values; a nightly test loads one
  deliberately corrupted file per slot ([development/testing.md](development/testing.md)).

HARD RULE: loading never silently discards or overwrites a save it cannot read — a corrupt, too-new or
failed-migration file stays byte-for-byte on disk, the player sees an explicit message, and no fresh save
is written over it.

## 4. Files and the write path

- Root: `Application.persistentDataPath/<ProfileId>/`, read on the main thread before IO moves off it;
  `ProfileId` is a GUID created at first boot, or the UGS player ID when UGS owns identity.
- File names are lowercase ASCII `[a-z0-9_.-]`, ≤ 64 characters and never built from player input. Files
  split by change rate: `progress.sav` (checkpoints), `meta.sav` (unlocks), `stats.sav` (frequent),
  `settings.device.json` (graphics, audio device, input bindings — device-local, never uploaded).
- Budgets: one progression file ≤ 5 MiB, one profile ≤ 16 MB (kit heuristic inside the UGS 5 MiB class
  limit, the Xbox 16 MB update limit and the Steam 100 MiB write limit).
- Write path per file: serialize off the main thread → write `<name>.tmp` → `FileStream.Flush(true)` → if
  `<name>.bak` exists, `File.Copy(bak, <name>.bak2, overwrite: true)` → `File.Replace(tmp, live,
  <name>.bak)`; the very first save uses `File.Move(tmp, live)`.
- Load order: live file → verify `PayloadHash` → on mismatch or parse failure (`SAVE_CORRUPT`) `.bak`, then
  `.bak2` → otherwise the explicit-message path of §3.
- .NET does not document `File.Replace` as atomic: verify it on every target device; where it throws
  `PlatformNotSupportedException`, copy the live file to `.bak`, then `File.Delete` + `File.Move` — the
  `.bak` fallback on load covers the gap.
- `PayloadHash` detects corruption, not cheating: PC saves are user-editable, so currency, entitlements and
  competitive progress are validated by a server. A save from one shipped platform loads on every other.

HARD RULE: a live save file changes only through this write path (flushed `.tmp`, then `File.Replace` or its
documented fallback) — `File.WriteAllText(`, `File.WriteAllBytes(` or `new FileStream(` on a live save path
is forbidden.

## 5. When to save

| Trigger | Local write | Thread |
|---|---|---|
| Checkpoint, level end, natural boundary (end of a day or round), manual save | yes | off the main thread; no frame waits on IO |
| Periodic during play | autosave at most 5 min apart (kit heuristic) | off the main thread |
| `OnApplicationPause(true)`, `OnApplicationFocus(false)`, `Application.quitting` | flush the dirty snapshot | synchronous in the callback, ≤ 100 ms for ≤ 5 MiB on the min-spec device (kit heuristic) |
| Boot and resume | load and verify the hash | off the main thread |

- `GameBootstrap` (or the container entry point) forwards these callbacks to `ISaveService.FlushNow()`; a
  mobile OS may kill a paused app without a quit callback, so the pause flush is the last safe point.
- A flow that must wait for the write (save and quit) shows a busy indicator; gameplay never awaits save IO.

<!-- IF:unity.save_cloud -->
## 6. Cloud sync

- The local file is the only runtime source of truth; cloud stores are replicas synced at boot, resume,
  pause/suspend, checkpoint and quit. Boot never waits on a cloud round-trip; single-player works offline.

| Project | Progression files | Cross-platform profile, economy | `ProfileId` |
|---|---|---|---|
| PC, Steam only | Steam Cloud (Auto-Cloud) | none, or UGS Player Data | local GUID |
| PC + mobile, cross-store | UGS Player Files (200 files, 1 GiB per player) | UGS Player Data | UGS player ID, platform accounts linked |
| Mobile only | UGS Player Files, or Play Games Saved Games (3 MB per snapshot: the progression cap drops to 3 MB) | UGS Player Data | UGS player ID |
| Console | the platform save system (mandatory) | UGS `protected` class or Game Data only | platform user + UGS link |

HARD RULE: every save file has exactly one cloud owner — no file is replicated by two services (Steam
Auto-Cloud roots and UGS Player Files at once), and `settings.device.json` is never uploaded.

- Merge policy per data class: progression and world state → keep one whole save (no field merge); unlock,
  achievement and collection sets → union; grow-only counters (playtime) → `max`, never sum. The descendant
  wins automatically when one save's `ParentHash` chain contains the other; otherwise the player picks (keep
  this device / use cloud) after seeing written time, played time and progress for both, and the losing copy
  stays as `<name>.conflict-<utc>.sav` for one boot (kit heuristic).
- Raw platform ids (`SteamID64`, XUID, PSN account id) never name a directory or a schema field; they are
  `Identity` entries in `Owner`.
<!-- /IF -->
<!-- IF:unity.ugs.cloud-save -->
- UGS Cloud Save 3.4.1 (2026-06-10). Data limits: Player Data 2000 keys and 5 MiB per player per access
  class; 20 items per batch. The Authentication pin, rate limits with 429 handling and the free tier:
  [multiplayer/services-ugs.md](multiplayer/services-ugs.md).
- Every write sends the last observed `WriteLock`; on `CloudSaveConflictException` (HTTP 409) reload, merge,
  retry with the new lock at most 3 times (kit heuristic), then ask the player. `WriteLock = null` appears
  only on the first-create path.
- Uploads go through one `CloudSyncQueue`: single-flight per key set, exponential backoff, `Retry-After`
  honoured, parked on `NoInternetConnection`; at most 1 coalesced upload per key set per 60 s during play
  (kit heuristic) plus boundary flushes. Local writes never await the queue.
- Currency, entitlements and anti-cheat-relevant progress live in the `protected` access class or Game
  Data, written only by Cloud Code or a game server.
- Anonymous sign-in is linked to a platform identity (`LinkWithSteamAsync` or the platform's link call) on
  first boot — an unlinked anonymous profile is lost on reinstall, and the UI says so before the first
  upload; unlinking the last identity is blocked while cloud saves exist.
<!-- /IF -->
<!-- IF:unity.steam or unity.platform.steam -->
- Steam Cloud setup and its conflict handling (Auto-Cloud roots, write batches, Dynamic Cloud Sync reloads,
  quotas): [platforms/steam.md](platforms/steam.md); the local write path of §4 stays unchanged under it.
<!-- /IF -->
<!-- IF:unity.platform.console -->
- On consoles the platform save system owns progression, locking and the conflict dialog; the game adds
  no competing dialog ([platforms/console-notes.md](platforms/console-notes.md)).
<!-- /IF -->
<!-- IF:unity.multiplayer -->
## 7. Multiplayer saves

- Only the authority process (host or dedicated server) writes saves; clients have no save code path
  ([architecture/netcode-architecture.md](architecture/netcode-architecture.md)).
- The world save belongs to the authority's `ProfileId`. Each player's record (inventory, position,
  unlocks) carries that player's `Identity` entries and is restored when a transport-verified identity (the
  Steam account of the connection, for example) rejoins — never matched on a display name or a claimed id.
- Clients receive the host's identities for display only, never for authorization; the UI states where
  progress lives ("Progress is saved in the host's world").
<!-- /IF -->

## Anti-patterns

- `BinaryFormatter`; `PlayerPrefs.Set…(` holding gameplay state — a DTO + serializer from §2.
- `File.WriteAllText(` or `File.WriteAllBytes(` on a live save path — `.tmp` + `File.Replace`.
- A `JsonUtility` DTO with `Dictionary<`, properties or a `record` — a Newtonsoft DTO.
- `TypeNameHandling.Auto`, `.All` or `.Objects` — `TypeNameHandling.None` + a discriminator field.
- File IO or serialization inside `Update` or a Sim tick — tick-boundary snapshot, IO off the main thread.
- A `catch` around load that silently starts a new game — the explicit-message path of §3.
- `SteamID64`, `CSteamID` or `m_SteamID` in `Sim`, `Data` or a save path — `ProfileId` + `Identity`.
- `SystemInfo.deviceUniqueIdentifier` as `DeviceId`; a header without `SchemaVersion` or `PayloadHash`.

## Sources

- [JsonUtility](https://docs.unity3d.com/6000.3/Documentation/ScriptReference/JsonUtility.html) · [JSON serialization](https://docs.unity3d.com/6000.3/Documentation/Manual/json-serialization.html) · [Application.persistentDataPath](https://docs.unity3d.com/ScriptReference/Application-persistentDataPath.html)
- [.NET File.Replace](https://learn.microsoft.com/en-us/dotnet/api/system.io.file.replace) · [Collections 2.6 xxHash3](https://docs.unity3d.com/Packages/com.unity.collections@2.6/api/Unity.Collections.xxHash3.html) · [MemoryPack releases](https://github.com/Cysharp/MemoryPack/releases) · [MessagePack-CSharp releases](https://github.com/MessagePack-CSharp/MessagePack-CSharp/releases)
- [UGS Cloud Save Player Data](https://docs.unity.com/ugs/en-us/manual/cloud-save/manual/concepts/player-data) · [Player Files](https://docs.unity.com/ugs/en-us/manual/cloud-save/manual/concepts/files) · [write locks](https://docs.unity.com/ugs/en-us/manual/cloud-save/manual/concepts/write-locks) · [Cloud Save 3.4 changelog](https://docs.unity3d.com/Packages/com.unity.services.cloudsave@3.4/changelog/CHANGELOG.html)
- [UGS Authentication approaches](https://docs.unity.com/ugs/en-us/manual/authentication/manual/approaches-to-authentication) · [Unity Gaming Services pricing](https://unity.com/products/gaming-services/pricing)
- [Steamworks — Steam Cloud](https://partner.steamgames.com/doc/features/cloud) · [GDK — Game Saves sync flow](https://learn.microsoft.com/en-us/gaming/gdk/docs/features/common/game-save/game-saves-syncing) · [Play Games Services — Saved Games](https://developer.android.com/games/pgs/savedgames)

See also: [architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[standards/scriptable-object-data.md](standards/scriptable-object-data.md) ·
[standards/async.md](standards/async.md) · [development/testing.md](development/testing.md)
