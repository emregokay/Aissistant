# Build size and startup

Size budgets per platform, the Build Report gate, what ships in the initial download and the startup-time
budget. Not here: the stripping and compression settings
([standards/project-settings.md](standards/project-settings.md)), import formats
([standards/asset-pipeline.md](standards/asset-pipeline.md)) and runtime memory
([standards/memory-and-pooling.md](standards/memory-and-pooling.md)).

## 1. Size budgets

Every target in `{{PLATFORMS}}` is measured against its row; PROJECT_MAP.md records the measured sizes of the
last release per Build Profile.

| Target | Store hard limits | Kit budget | Measured as |
|---|---|---|---|
| Android (Google Play, AAB) | base module 500 MB compressed; asset packs 1.5 GB each, install-time packs 4 GB in total, fast-follow + on-demand 30 GB in total, ≤ 100 packs | initial download (base + install-time packs) ≤ 200 MB — Play shows a cellular-download warning above 200 MB | Play Console download size |
| iOS / iPadOS | 4 GB app; `__TEXT` ≤ 500 MB per architecture slice; App Clip ≤ 100 MB (iOS 17+) | initial download ≤ 200 MB (same mobile budget) | App Store Connect size report |
| PC (Steam) and Steam Deck | no store cap | the budget PROJECT_MAP.md records; growth gate §2 | install size of the depot |
| Console | platform-holder limits (NDA) | recorded in the console column of PROJECT_MAP.md | platform tools |

- Google's current size page wins over the older "200 MB limit" wording in the Unity manual: 200 MB is the
  cellular-warning line, 500 MB the base-module cap.

HARD RULE: a release candidate over a store hard limit never ships; one over its kit budget ships only after
PROJECT_MAP.md records the new budget together with its ticket.

<!-- IF:unity.platform.console -->
- Console size limits and patch rules stay in the platform holder's documentation
  ([platforms/console-notes.md](platforms/console-notes.md)).
<!-- /IF -->

## 2. Build Report gate

HARD RULE: every CI player build runs `BuildSizeGate`; a build more than 5 % larger than the entry for its
Build Profile in `docs/build-size-baseline.json` fails (kit heuristic). The baseline changes only in a PR
that names the ticket justifying the growth.

- Every release PR attaches the Build Report category breakdown (textures, meshes, audio, shaders, scripts,
  scenes) and the 10 largest assets by packed size.
- (6.6) CI also archives the build-history trace `BuildPlayerTEP.json`; artifact retention is owned by
  [operations/ci-pipeline.md](operations/ci-pipeline.md).

```csharp
// Assets/_Project/Scripts/Editor/Build/BuildSizeGate.cs ({{ROOT_NAMESPACE}}.Editor)
public sealed class BuildSizeGate : IPostprocessBuildWithReport
{
    private const double k_MaxGrowth = 1.05; // kit heuristic

    public int callbackOrder => 1000; // after every other post-processor

    public void OnPostprocessBuild(BuildReport report)
    {
        // baseline = docs/build-size-baseline.json entry of the active Build Profile
        // report.summary.totalSize > baseline.bytes * k_MaxGrowth → throw new BuildFailedException(...)
        // job summary: the 10 largest report.packedAssets[].contents entries by packedSize
    }
}
```

## 3. What ships in the initial download

| Content | Ships in | Rule |
|---|---|---|
| `S_Persistent`, loading screen, main menu, settings, first-session content, default locale | initial download | the whole set fits the §1 budget |
| Later areas, optional modes, cosmetics, DLC | downloaded after the first launch | never required before the main menu accepts input |
| Files read by path (video, raw data) | `StreamingAssets/` | copied verbatim and counted in full ([architecture/folder-structure.md](architecture/folder-structure.md) §3) |
| Editor-only and debug assets | nothing in `*-Release` builds | referenced only from Editor assemblies or Dev-only scenes |

- Addressables is adopted only for a trigger — remote content or DLC, memory pressure that needs reference
  counting, or an initial download over the §1 budget; PROJECT_MAP.md records which triggers hold, and with
  none, content ships in the player build.
<!-- IF:unity.addressables -->
- Content downloaded after the first launch is Addressables remote content (AssetBundle schema on 6.3);
  groups, labels, catalogs and content updates follow
  [standards/addressables-and-content.md](standards/addressables-and-content.md).
<!-- /IF -->
<!-- IF:unity.platform.mobile -->
- Android ships an AAB; content beyond the initial download goes into Play Asset Delivery packs
  (install-time, fast-follow, on-demand). Play Feature Delivery is not supported by Unity. Store policy —
  target API, 16 KB pages, privacy — is owned by [platforms/mobile.md](platforms/mobile.md).
<!-- /IF -->
<!-- IF:unity.dedicated_server -->
- Dedicated Server builds enable Dedicated Server Optimizations, which strip shaders and fonts; server
  content rules:
  [multiplayer/dedicated-server-and-anticheat.md](multiplayer/dedicated-server-and-anticheat.md).
<!-- /IF -->

## 4. Size levers and their owners

| Lever | Owner |
|---|---|
| Managed Stripping Level, IL2CPP code generation, Compression Method | [standards/project-settings.md](standards/project-settings.md) §3–§4 |
| Texture max sizes and formats, mesh and audio import settings | [standards/asset-pipeline.md](standards/asset-pipeline.md) |
| Shader variant caps and stripping (a URP Lit shader alone is 482 variants) | [standards/rendering-urp.md](standards/rendering-urp.md) |
| `Resources/` ban, `StreamingAssets/` use | [architecture/folder-structure.md](architecture/folder-structure.md) §3 |

- A PR that fails the §2 gate names the lever it used to get back under the baseline, or the ticket that
  raises the baseline.

## 5. Startup budget

| Metric (cold start, the reference device of PROJECT_MAP.md) | Budget |
|---|---|
| Engine start (`Time.realtimeSinceStartupAsDouble` = 0) → first rendered frame of `S_Persistent` | ≤ 1 s (kit heuristic) |
| Engine start → main menu accepts input | ≤ 5 s (kit heuristic) |
| Nightly regression against the values recorded in PROJECT_MAP.md | ≤ 10 % (kit heuristic) |

HARD RULE: nothing blocks the first frame — before `S_Persistent` renders, no synchronous asset load
(`WaitForCompletion(`), no network, cloud or authentication call and no shader warm-up runs, and
`[RuntimeInitializeOnLoadMethod]` bodies only reset statics or register callbacks.

- `S_Persistent` holds only the composition root, services and the loading screen
  ([architecture/scene-flow.md](architecture/scene-flow.md)); its first frame shows the loading screen while
  content scenes load additively behind it.
- Services that wait on I/O (authentication, remote configuration, cloud save) start after the first frame
  and fall back to cached values; the main menu never waits on the network.
- Shader warm-up (`ShaderVariantCollection.WarmUp`) runs behind the loading screen, after the first frame.
- `StartupTimer` logs one line per launch; the nightly device job and the release checklist read it on each
  platform's reference device and record the values in PROJECT_MAP.md.

```csharp
// Core assembly: one line per launch, parsed by the device CI job.
public static class StartupTimer
{
    private static double s_firstFrameMs = -1;

    [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
    private static void ResetStatics() => s_firstFrameMs = -1;

    public static void MarkFirstFrame() { }      // GameBootstrap's first Update
    public static void MarkMenuInteractive() { } // logs "STARTUP first_frame_ms=<n> menu_ms=<n>"
}
```

## Anti-patterns

- `WaitForCompletion(` in `Core` or boot code — an async load behind the loading screen.
- `docs/build-size-baseline.json` raised without a ticket in the PR — name the ticket or cut size.
- A release PR without the Build Report breakdown and the top-10 asset list — attach both.
- Content moved to `StreamingAssets/` or `Resources/` to dodge the gate — both ship in full; use downloadable
  content.
- `ShaderVariantCollection.WarmUp(` in an `Awake` of `S_Persistent` — warm up after the first frame.
- An authentication, remote-config or cloud call awaited before the main menu shows — cached fallback.
- A Play Feature Delivery module in a Unity Android build — Play Asset Delivery packs.

## Sources

- Unity Manual — Reducing the file size of your build — https://docs.unity3d.com/6000.0/Documentation/Manual/ReducingFilesize.html
- Unity Manual — Play Asset Delivery — https://docs.unity3d.com/6000.0/Documentation/Manual/play-asset-delivery.html
- Android Developers — Play Asset Delivery — https://developer.android.com/guide/playcore/asset-delivery
- Google Play Console Help — Maximum size limits — https://support.google.com/googleplay/android-developer/answer/9859372
- Apple — Maximum build file sizes — https://developer.apple.com/help/app-store-connect/reference/maximum-build-file-sizes
- Unity — What's new in Unity 6000.6.0 (build history) — https://unity.com/releases/editor/whats-new/6000.6.0
- Unity Manual — Dedicated Server optimizations — https://docs.unity3d.com/6000.0/Documentation/Manual/dedicated-server-optimizations.html

See also: [standards/project-settings.md](standards/project-settings.md) ·
[standards/asset-pipeline.md](standards/asset-pipeline.md) ·
[standards/rendering-urp.md](standards/rendering-urp.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md) ·
[standards/performance-budgets.md](standards/performance-budgets.md) ·
[operations/ci-pipeline.md](operations/ci-pipeline.md)
