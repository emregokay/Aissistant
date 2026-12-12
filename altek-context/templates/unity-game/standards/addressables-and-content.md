# Addressables and content

Governs content that ships through Addressables: adoption triggers, the package pin and build system, groups,
labels and keys, load and release ownership, catalogs and content updates. Scene loading through Addressables
is owned by [architecture/scene-flow.md](architecture/scene-flow.md), the `Resources` ban by
[architecture/folder-structure.md](architecture/folder-structure.md), size budgets by
[standards/build-size-and-startup.md](standards/build-size-and-startup.md).

## 1. What goes through Addressables

Addressables is adopted for a trigger, never by default; [PROJECT_MAP.md](PROJECT_MAP.md) records which
triggers hold.

| Trigger | Addressable set |
|---|---|
| Remote content: DLC, live content, anything delivered after the player build | the remote packs (§3 `Remote_`) |
| Memory pressure that needs reference counting: content that cannot stay resident within the platform budget ([standards/performance-budgets.md](standards/performance-budgets.md)) | per-area and per-mode sets, loaded and released on demand |
| Build splitting: store size limits, install-time versus on-demand content | everything outside the base download |

- Content no trigger covers stays a direct serialized reference. `S_Persistent` and everything the first frame
  needs (composition root, loading screen, its fonts) are never Addressable.
- An asset is either in the player build or in an Addressable group, never both: an Addressable asset that a
  Build Profile scene also references directly ships twice.

## 2. Package and build system

- Pin `"com.unity.addressables": "4.0.1"` (Scriptable Build Pipeline 4.0.0; registry 2026-08-06, minimum Unity
  6000.0) in `Packages/manifest.json`; the 6000.3 Released-packages list carries Addressables 4.0. A 4.0.2
  changelog entry exists but the registry stops at 4.0.1 (unverified). The pin goes into the PROJECT_MAP.md
  package table; an editor-bundled default is never accepted — 6000.6.0 still bundles 2.11.2 (6.6).

| Situation | Build system (group schema) | Reason |
|---|---|---|
| Unity 6.3 LTS (template baseline) | AssetBundles — `Content Packing & Loading` | Content Directories need Unity 6.6 |
| Remote content, content updates or DLC, any version | AssetBundles | Content Directories build local content only |
| Unity ≥ 6.6 with local-only content | Content Directories — `Content Directory` (6.6) | de-duplication, faster loads, incremental builds |

HARD RULE: one build system per project — no group enables both the `Content Directory` and the
`Content Packing & Loading` schema (a mixed build packs shared dependencies twice), and a Content Directory
group with a remote load path is a build error (4.0.0 check).

- A project still on Addressables 2.x keeps AssetBundles and the content-update workflow of the 2.6 manual
  (§5) until it upgrades; the upgrade itself ships as a full player and content build.

## 3. Groups, labels and keys

A group is a load-and-release unit: an AssetBundle unloads only when every asset loaded from it is released,
so assets that live and die together share a group — never one group per asset type.

| Group | Name | Holds | Loaded → released |
|---|---|---|---|
| Area | `Area_<Name>` | content used only by one area's `SceneSet` | with the area → when it unloads |
| Mode | `Mode_<Name>` | one game mode's or feature's content | mode start → mode end |
| Shared | `Shared_<Name>` | assets used by ≥ 2 groups: materials, atlases, shaders, fonts | while any dependent group is loaded |
| Collection | `Collection_<Type>` | items loaded one at a time (cosmetics, cards) | per item |
| Remote | `Remote_<Pack>` | content delivered after release (DLC, live content) | per pack |

- Bundle mode: Pack Together for Area, Mode, Shared and Remote; Pack Separately for Collection; Pack Together
  By Label only when a label is the load unit.
- An asset that two groups depend on goes into a `Shared_` group, otherwise each bundle carries a copy; the
  Addressables Analyze duplicate-dependency rules report zero findings before a release build (rule names on
  4.x: unverified).
- Labels mark cross-cutting sets that load together, in lowercase kebab-case (`preload`, `area-harbor`,
  `dlc-winter`); code reads them from one `ContentLabels` class of `const string` fields in Core.
- Addresses are short stable names (`Enemy_Archer`), never asset paths; an address that shipped in a remote
  catalog never changes.
- Definitions point at content through `AssetReference` / `AssetReferenceT<T>` fields, so loading a catalog of
  definitions loads no content ([standards/scriptable-object-data.md](standards/scriptable-object-data.md)).

HARD RULE: runtime code never passes a literal address or asset path to an `Addressables.` call — keys are
`AssetReference` fields or `ContentLabels` constants.

## 4. Loading and releasing

| Load | Release | Owner |
|---|---|---|
| `Addressables.LoadAssetAsync<T>(key)`, `Addressables.LoadAssetsAsync<T>(label, callback)` | `Addressables.Release(handle)` | the object that stored the handle |
| `AssetReference.LoadAssetAsync<T>()` | `AssetReference.ReleaseAsset()` | the component or service that holds the reference |
| `Addressables.InstantiateAsync(key, parent)` | `Addressables.ReleaseInstance(instance)`, never `Destroy` | the spawner |
| Addressable scenes | `SceneFlowService` ([architecture/scene-flow.md](architecture/scene-flow.md)) | `SceneFlowService` |

HARD RULE: every load has exactly one owner that releases it in the teardown mirroring the load (`OnDestroy`,
`Dispose`, area unload), and no handle is stored in a static field.

HARD RULE: `WaitForCompletion()` never appears in runtime assemblies — handles are awaited
(`await handle`, `handle.ToAwaitable(ct)`; rules in [standards/async.md](standards/async.md)).

- `ContentService` (Core) awaits `Addressables.InitializeAsync()` behind the boot loading screen and owns the
  area and mode sets, keyed by `SceneSet`, plus label preloads; factories and pools own their prefabs; screens
  own their UI assets.
- A pooled prefab is loaded once by the pool's owner and instantiated with `Instantiate(prefab, parent)`;
  `InstantiateAsync` per spawn is forbidden on gameplay paths (one handle and one reference count per
  instance). Pool contracts: [standards/memory-and-pooling.md](standards/memory-and-pooling.md).
- Folder loads (4.0): `Addressables.LoadAssetsAsync<T>(folderAddress)` with Include Folder Keys in Catalog on,
  plus Exclude Individual Addresses for Folder Assets when those assets load only by folder — the replacement
  for `Resources.LoadAll`. Marking an asset inside a `Resources/` folder Addressable moves it to
  `Resources_moved`.
- A failed load (`handle.Status == AsyncOperationStatus.Failed`) is logged with its key and its handle is
  released; the caller shows a fallback, never a null reference.
- Leak check: a Play Mode test loads an area set, returns to `S_MainMenu` and asserts that every owner's
  handle reports `IsValid() == false` ([development/testing.md](development/testing.md)).

## 5. Catalogs and content updates

| Content | Catalog | How it changes after release |
|---|---|---|
| Local only | local catalog, Build Remote Catalog off | a new player build |
| Remote (AssetBundle groups) | Build Remote Catalog on; load paths from the Addressables profile the build script selects | content update builds for groups marked Can Change Post Release |

- `ContentService` checks for a catalog update (`CheckForCatalogUpdates` → `UpdateCatalogs`) at boot before
  the first content load and at the main menu — never while area content is loaded; offline, the cached
  catalog is used and remote-only content shows as unavailable.
- Release load paths come from the profile chosen by the build script, never from an Inspector edit.
- `addressables_content_state.bin` is committed per platform per release tag
  ([operations/versioning-and-release.md](operations/versioning-and-release.md)).
- Check for Content Update Restrictions runs before Update a Previous Build, and the build script does not
  change between a player build and its content updates.
- A remote group is marked Can Change Post Release only when content updates are planned for it.
- CI compares catalog and bundle hashes between the release build and each hotfix build
  ([operations/ci-pipeline.md](operations/ci-pipeline.md)).

HARD RULE: a content update carries content only — any code, Unity version or Addressables version change
ships as a full player plus content build.

<!-- IF:unity.platform.console -->
- Consoles patch through the platform: no Addressables content updates, every change is a full build
  ([platforms/console-notes.md](platforms/console-notes.md)).
<!-- /IF -->
<!-- IF:unity.platform.mobile -->
- Mobile: the install-time set fits the store's base download and the rest ships as on-demand packs or remote
  groups ([platforms/mobile.md](platforms/mobile.md)).
<!-- /IF -->
<!-- IF:unity.dedicated_server -->
- Dedicated Server optimizations do not strip Addressables content: the server content build turns
  `IncludeInBuild` off for client-only groups (a group setting since 4.0.0)
  ([multiplayer/dedicated-server-and-anticheat.md](multiplayer/dedicated-server-and-anticheat.md)).
<!-- /IF -->

## Anti-patterns

- `Addressables.LoadAssetAsync<GameObject>("Assets/` or any string literal key — `AssetReference` or
  `ContentLabels`.
- `.WaitForCompletion()` — `await handle`.
- `Destroy(` on an `InstantiateAsync` result — `Addressables.ReleaseInstance(`.
- A handle in a `static` field, or a load with no release in its owner's teardown — one owner, mirrored
  release.
- `InstantiateAsync` inside a pool's create function or per projectile — load once, then `Instantiate`.
- A group with both `ContentDirectoryGroupSchema` and `BundledAssetGroupSchema` — one build system.
- A `Content Directory` schema in a 6.3 project — AssetBundle groups.
- Groups named after asset types (`Textures`, `Prefabs`) — group by lifetime (§3).
- A content update after a code or package change — a full build.
- `CheckForCatalogUpdates` during a session — boot or main menu.
- `Resources.Load(` — a serialized reference or an Addressables key.

## Sources

- Addressables 4.0 — Changelog — https://docs.unity3d.com/Packages/com.unity.addressables@4.0/changelog/CHANGELOG.html
- Addressables 4.0 — Choose a content build system — https://docs.unity3d.com/Packages/com.unity.addressables@4.0/manual/content-build-systems.html
- Addressables 4.0 — Content update builds overview — https://docs.unity3d.com/Packages/com.unity.addressables@4.0/manual/content-update-builds-overview.html
- Addressables 4.0 — Distribute and update remote content — https://docs.unity3d.com/Packages/com.unity.addressables@4.0/manual/RemoteContentDistribution.html
- Addressables 2.6 — Content update builds overview — https://docs.unity3d.com/Packages/com.unity.addressables@2.6/manual/content-update-builds-overview.html
- Unity Manual 6.6 — Introduction to content directories — https://docs.unity3d.com/6000.6/Documentation/Manual/content-directories-introduction.html
- Unity Manual 6.3 — Released packages — https://docs.unity3d.com/6000.3/Documentation/Manual/pack-safe.html
- Unity package registry — com.unity.addressables — https://packages.unity.com/com.unity.addressables
- Unity — What's new in Unity 6000.6.0 — https://unity.com/releases/editor/whats-new/6000.6.0
- Unity Manual 6.3 — Introduction to the Resources system — https://docs.unity3d.com/6000.3/Documentation/Manual/LoadingResourcesatRuntime.html
- Unity Manual — Dedicated Server optimizations — https://docs.unity3d.com/6000.0/Documentation/Manual/dedicated-server-optimizations.html

See also: [architecture/scene-flow.md](architecture/scene-flow.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[standards/build-size-and-startup.md](standards/build-size-and-startup.md) ·
[architecture/folder-structure.md](architecture/folder-structure.md) ·
[operations/ci-pipeline.md](operations/ci-pipeline.md) · [standards/async.md](standards/async.md)
