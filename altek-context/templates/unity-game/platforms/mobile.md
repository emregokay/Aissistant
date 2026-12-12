# Mobile (iOS and Android)

Device floor, frame cap, thermal response, OS memory limits and store policy for the iOS and Android
targets of `{{PLATFORMS}}`. Not here: frame and memory budgets
([standards/performance-budgets.md](standards/performance-budgets.md)), mobile render settings
([standards/rendering-urp.md](standards/rendering-urp.md)), store size limits
([standards/build-size-and-startup.md](standards/build-size-and-startup.md)) and privacy duties — ATT, the
Apple privacy manifest, Google Play Data safety
([operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) §5).

## 1. Device floor

| Floor | Android | iOS |
|---|---|---|
| Reference device | the min-spec device of [PROJECT_MAP.md](PROJECT_MAP.md); every rule below is verified on it | same |
| OS | Minimum API Level of [standards/project-settings.md](standards/project-settings.md) §5 | Target minimum iOS Version recorded in PROJECT_MAP.md, never below the floor of `{{UNITY_VERSION}}` |
| CPU architecture | ARM64 only | ARM64 |
| Graphics API | Vulkan first; OpenGLES3 kept only while the min-spec device list in PROJECT_MAP.md needs it — then every URP feature that excludes OpenGL ES stays off ([standards/rendering-urp.md](standards/rendering-urp.md)) | Metal |
| Texture compression | ASTC; ETC2 fallback only while a GPU on that list lacks ASTC; ASTC HDR only with Vulkan | ASTC |
| Input | touch is the primary scheme, through actions ([standards/input.md](standards/input.md) §5); no flow requires a gamepad | same |

- Per-asset formats, ASTC block sizes and Max Size come from the mobile Presets of
  [standards/asset-pipeline.md](standards/asset-pipeline.md). PVRTC is never selected — its compressor is
  removed in 6.4.
- HUD elements and touch controls stay inside `Screen.safeArea`; UI review includes a notched device
  profile in the Device Simulator.
- `MobileSettingsTests` (EditMode, `{{ROOT_NAMESPACE}}.Tests.EditMode`) asserts ARM64, the Graphics API
  order, the texture compression list, VSync Count on mobile Quality levels (§2), the scaler states (§3)
  and the Target API Level (§5).

## 2. Frame cap

- The mobile cap is `Application.targetFrameRate`; every mobile Quality level sets VSync Count to Don't
  Sync, so the cap has one source. Only the Boot/settings service writes it
  ([standards/performance-budgets.md](standards/performance-budgets.md) §Frame pacing).
- Boot writes 30 explicitly: `-1` also means 30 on iOS and Android, but hides the intent.
- The cap divides the panel refresh rate (`Screen.currentResolution.refreshRateRatio`); Android rounds a
  non-divisor down — 25 becomes 20 on a 60 Hz panel.
- 60 fps is a player setting that Settings shows only while §3 allows it.

HARD RULE: a mobile build runs above 30 fps only while Adaptive Performance is active and reports a warning
level below `Throttling`, or — on a device class without a thermal signal — after that class passed the §3
soak test.

## 3. Thermal and Adaptive Performance

- Package: Adaptive Performance is a core package (6.0) on 6000.3 and is never listed in
  `Packages/manifest.json`; a 6000.0 LTS project pins 5.1.6 with Android provider 1.3.1.
- Provider: Android — ADPF thermal headroom, performance hint sessions and Game Mode (provider 1.3.1 on
  6000.0; how the core 6.0 line ships it on 6000.3 is unverified). The Samsung provider is deprecated in
  6.3 and never added.
- The Indexer runs with the scalers below; `ThermalPolicy` (Core) owns the frame-cap response.

| Scaler | State | Reason |
|---|---|---|
| Resolution, LOD, Shadow (distance, cascades, quality, map resolution), MSAA | on | quality steps the Indexer may take |
| Framerate | off | the frame cap has one writer (§2) |
| Physics | off | it would rewrite `Time.fixedDeltaTime` at runtime ([standards/physics-and-animation.md](standards/physics-and-animation.md)) |

| Signal | `ThermalPolicy` response |
|---|---|
| `WarningLevel.ThrottlingImminent` | none — the Indexer lowers one scaler level; the cap stays |
| `WarningLevel.Throttling` | cap 30 through the Boot/settings service |
| `WarningLevel.NoWarning` for 60 s (kit heuristic) | restore the player's chosen cap |
| Android Game Mode: battery saver | cap 30 while the mode lasts |
| Android Game Mode: performance | the highest cap and quality level the reference device class passed |

- Soak test (kit heuristic): 30 min of the heaviest gameplay scene on the reference device, charger
  unplugged, room at 20–25 °C, at the shipped cap — no `Throttling` and frame times inside the mobile column
  of [standards/performance-budgets.md](standards/performance-budgets.md). It runs for every release candidate
  that changes content or rendering, and before a device class without a thermal signal gets 60 fps.

```csharp
using System;
using UnityEngine.AdaptivePerformance;

namespace {{ROOT_NAMESPACE}}.Core
{
    // The only code that reacts to thermal state; it requests caps from the Boot/settings service.
    // API names follow Adaptive Performance 5.1 (Holder, ThermalStatus); unverified on the core 6.0 line.
    public sealed class ThermalPolicy : IDisposable
    {
        private IAdaptivePerformance _ap;                  // null or inactive = no thermal signal

        public bool HasThermalSignal => _ap != null && _ap.Active;

        public void Start()                                 // called once by the composition root
        {
            _ap = Holder.Instance;
            if (HasThermalSignal) _ap.ThermalStatus.ThermalEvent += OnThermal;
        }

        public void Dispose() { if (_ap != null) _ap.ThermalStatus.ThermalEvent -= OnThermal; }

        private void OnThermal(ThermalMetrics metrics) { /* metrics.WarningLevel → the signal table */ }
    }
}
```

## 4. Memory

- Neither OS gives a limit to design against: iOS terminates an app above a per-device limit that Apple
  does not publish, and Android's low-memory killer ends background apps first. The peak budget is the
  mobile column of [standards/performance-budgets.md](standards/performance-budgets.md), measured with a
  Memory Profiler capture on the reference device
  ([development/profiling-workflow.md](development/profiling-workflow.md)).
- `MemoryPressureHandler` (Core) subscribes to `Application.lowMemory` at boot and releases what can be
  rebuilt: pooled instances above each pool's minimum
  ([standards/memory-and-pooling.md](standards/memory-and-pooling.md)), loaded content that is not on
  screen, cached render textures. It logs `MEM_LOW` with the loaded scene set.
- Android: a Java plug-in forwards `onTrimMemory` at `TRIM_MEMORY_UI_HIDDEN` and `TRIM_MEMORY_BACKGROUND`
  to the same handler on the main thread.
- iOS Development builds log `os_proc_available_memory` (native plug-in in `Assets/Plugins/iOS/`) at boot
  and after every area load. The `com.apple.developer.kernel.increased-memory-limit` entitlement raises the
  ceiling only on devices that support it, so budgets are set without it.

HARD RULE: `Application.lowMemory` has one subscriber, `MemoryPressureHandler`, and it only releases
memory — it never loads, saves or allocates a new cache.

## 5. Store policy

| Rule | Value | Enforced by |
|---|---|---|
| Google Play target API | Target API Level 36 for new apps and updates from 2026-08-31 (extension to 2026-11-01 on request); set explicitly, never "Automatic (highest installed)"; the editor patch must support API 36 (unverified for 6000.3) | `MobileSettingsTests` |
| 16 KB memory pages | new apps and updates targeting Android 15+ must support 16 KB pages by 2027-02-01 (Google's current page; the earlier 2025-11-01 deadline was superseded) | CI: `zipalign -c -P 16 -v 4` on the universal APK built from the AAB |
| Engine and plug-ins for 16 KB | the latest 6000.3 patch; every third-party `.so` under `Assets/Plugins/Android/` rebuilt 16 KB aligned | the same CI check |
| Delivery and size | AAB with Play Asset Delivery; store limits and budgets: [standards/build-size-and-startup.md](standards/build-size-and-startup.md) | Build Report gate |
| Privacy | ATT, Apple privacy manifest, Google Play Data safety: [operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) §5 | release checklist |

HARD RULE: an Android release candidate targets API 36 and passes the 16 KB alignment check; CI rejects it
otherwise ([operations/ci-pipeline.md](operations/ci-pipeline.md)).

- PROJECT_MAP.md lists every open store deadline with its date; a deadline less than 90 days away without
  a finished ticket blocks the next release candidate (kit heuristic).
- Test tracks, TestFlight and staged rollout are
  [operations/versioning-and-release.md](operations/versioning-and-release.md) §4.

## Anti-patterns

- `Application.targetFrameRate = -1`, or no cap written at boot — Boot writes 30 (§2).
- VSync Count other than Don't Sync in a mobile Quality level — the cap is `targetFrameRate`.
- `targetFrameRate = 60` outside the Boot/settings service or without `ThermalPolicy` — §2 HARD RULE.
- The Adaptive Performance Framerate or Physics scaler switched on — both stay off (§3).
- `com.unity.adaptiveperformance.samsung.android` in `manifest.json`, or `com.unity.adaptiveperformance`
  listed on 6000.3 — Android provider; core package.
- PVRTC, or ETC2 as the default Android format — ASTC (§1).
- Target API Level "Automatic (highest installed)" — an explicit 36 (§5).
- A `.so` added under `Assets/Plugins/Android/` without the alignment check — rebuild it 16 KB aligned.
- Hard-coded memory thresholds (`if (usedMb > 1400)`) — the budget table and `MemoryPressureHandler`.
- A second `Application.lowMemory` subscriber, or a handler that loads or saves — §4 HARD RULE.

## Sources

- Unity ScriptRef — Application.targetFrameRate — https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Application-targetFrameRate.html
- Adaptive Performance 5.1 — user guide — https://docs.unity3d.com/Packages/com.unity.adaptiveperformance@5.1/manual/user-guide.html
- Adaptive Performance Android provider 1.3 — https://docs.unity3d.com/Packages/com.unity.adaptiveperformance.google.android@1.3/manual/index.html
- Android Developers — Android Dynamic Performance Framework — https://developer.android.com/games/optimize/adpf
- Unity Manual 6000.3 — core packages — https://docs.unity3d.com/6000.3/Documentation/Manual/pack-core.html
- Unity — What's new in Unity 6000.3.0 — https://unity.com/releases/editor/whats-new/6000.3.0
- Unity — What's new in Unity 6000.4.0 — https://unity.com/releases/editor/whats-new/6000.4.0
- Unity Manual — Choose a GPU texture format by platform — https://docs.unity3d.com/6000.0/Documentation/Manual/texture-choose-format-by-platform.html
- Android Developers — Support 16 KB page sizes — https://developer.android.com/guide/practices/page-sizes
- Android Developers — Google Play target API level requirement — https://developer.android.com/google/play/requirements/target-sdk
- Android Developers — Overview of memory management — https://developer.android.com/topic/performance/memory-management
- Apple — increased-memory-limit entitlement — https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.kernel.increased-memory-limit
- Memory Profiler 1.1 — https://docs.unity3d.com/Packages/com.unity.memoryprofiler@1.1/manual/index.html

See also: [standards/performance-budgets.md](standards/performance-budgets.md) ·
[standards/rendering-urp.md](standards/rendering-urp.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[standards/build-size-and-startup.md](standards/build-size-and-startup.md) ·
[operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) ·
[operations/ci-pipeline.md](operations/ci-pipeline.md)
