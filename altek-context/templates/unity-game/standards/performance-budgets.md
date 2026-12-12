# Performance Budgets

The numbers every build is measured against — frame time per platform, the main-thread split, draw and
memory ceilings — and what counts as proof. Not covered here: the capture procedure
([development/profiling-workflow.md](development/profiling-workflow.md)), allocation rules
([standards/memory-and-pooling.md](standards/memory-and-pooling.md)) and batching techniques
([standards/rendering-urp.md](standards/rendering-urp.md)).

## Frame budget

| Target | 30 fps | 60 fps | 90 fps (XR) | 120 fps |
|---|---|---|---|---|
| Frame time | 33.33 ms | 16.67 ms | 11.11 ms | 8.33 ms |

- The project target is `{{TARGET_FPS}}` fps (frame = 1000 / `{{TARGET_FPS}}` ms) on the lead platform of
  `{{PLATFORMS}}`; every other platform takes its column below unless this file records an override.
- Each platform names one reference device (its min-spec) in [PROJECT_MAP.md](PROJECT_MAP.md); a budget is
  met or missed on that device only.
- Headroom: each Profiler track — CPU main thread, CPU render thread, GPU — stays ≤ 90 % of the frame on
  PC and console and ≤ 65 % on mobile (the thermal headroom Unity's mobile guidance asks for).

| Budget | PC (`pc`, `steam`) | Steam Deck | Mobile | Console |
|---|---|---|---|---|
| Frame target | 60 fps · 16.67 ms | 30 fps · 33.33 ms at 1280×800 | 30 fps · 33.33 ms | 60 fps · 16.67 ms |
| Usable per track | 15.0 ms (90 %) | 30.0 ms (90 %) | 21.7 ms (65 %) | 15.0 ms (90 %) |
| Draw calls (batches) | ≤ 2,000 † | ≤ 1,000 † | < 500 GLES · < 1,000 Vulkan/Metal (Arm) | ≤ 2,500 † |
| SetPass calls | ≤ 300 † | ≤ 150 † | ≤ 80 † | ≤ 400 † |
| Triangles per frame | ≤ 3 M † | ≤ 1.5 M † | ≤ 500 k † | ≤ 5 M † |
| Peak memory | ≤ 4 GB † | ≤ 6 GB † (16 GB shared with the GPU) | ≤ 50 % of min-spec RAM † | platform limit (NDA) |
| GC.Alloc per gameplay frame | 0 B | 0 B | 0 B | 0 B |

† kit heuristic (no vendor number exists); the first reference capture calibrates it. The GC.Alloc row is
owned by [standards/memory-and-pooling.md](standards/memory-and-pooling.md).

## Main-thread split

| Subsystem (marker prefix) | Share | 60 fps · 15.0 ms | Mobile 30 fps · 21.7 ms |
|---|---|---|---|
| Rendering — culling, batching, submission | 36 % | 5.4 ms | 7.8 ms |
| AI + animation (`.AI`, Animator) | 15 % | 2.25 ms | 3.3 ms |
| Sim / gameplay (`.Sim`) | 12 % | 1.8 ms | 2.6 ms |
| Physics | 9 % | 1.35 ms | 2.0 ms |
| UI (`.UI`) | 6 % | 0.9 ms | 1.3 ms |
| Netcode (`.Net`; multiplayer only, otherwise added to Reserve) | 6 % | 0.9 ms | 1.3 ms |
| Reserve — incremental GC slices, spikes, OS | 16 % | 2.4 ms | 3.4 ms |

- The shares carry over the v2 template's 16.6 ms split (kit heuristic); for any other target,
  ms = share × usable track time. The project replaces the table after its first reference capture.
- Every project-owned row (AI, Sim, UI, Netcode) maps to ≥ 1 `ProfilerMarker` declared in one `PerfMarkers`
  class, named `{{ROOT_NAMESPACE}}.<Subsystem>.<Method>` and wrapped around the per-frame entry point, so
  Profile Analyzer can filter it. Rendering, Physics and Animator use the Profiler's built-in categories.

```csharp
using Unity.Profiling;

// View assembly: the Sim asmdef has no engine references, so markers wrap the call sites.
public static class PerfMarkers
{
    public static readonly ProfilerMarker SimTick = new("{{ROOT_NAMESPACE}}.Sim.Tick");
    public static readonly ProfilerMarker AiTick = new("{{ROOT_NAMESPACE}}.AI.Tick");
    public static readonly ProfilerMarker UiRefresh = new("{{ROOT_NAMESPACE}}.UI.Refresh");
}
// Tick driver: using (PerfMarkers.SimTick.Auto()) { sim.Tick(dt); }
```

## Proof

- A row passes when, over a capture of ≥ 300 frames of the reference scene on the reference device, its
  median is within budget and no frame outside loading screens exceeds 2 × the frame time (hitch; kit
  heuristic).
- A performance PR carries a before/after table — row, median, max, capture file names. The capture
  procedure (build type, device, Profile Analyzer comparison) is in
  [development/profiling-workflow.md](development/profiling-workflow.md).
- Every release candidate re-measures the table on each reference device (batches, SetPass calls and
  triangles from the Frame Debugger and Rendering Statistics) and records the result in the release notes.
- A number in this file changes only in a PR that attaches the capture justifying it.

HARD RULE: no performance claim, optimisation or budget change merges without before/after numbers for
the affected rows.

## Classify before optimising

- Read the Profiler Timeline first: the longest of CPU main thread, CPU render thread and GPU is the bound;
  the PR names it (`CPU-main`, `CPU-render` or `GPU`).
- GPU-bound: fill rate, memory bandwidth or vertex throughput — cut render scale, overdraw or shader cost
  ([standards/rendering-urp.md](standards/rendering-urp.md)).
- CPU-bound: fix the over-budget row of the split; an untargeted "optimisation pass" is not a task.
- Draw calls or SetPass calls over budget: climb the ladder in rendering-urp.md — SRP Batcher → GPU Resident
  Drawer → GPU instancing → static batching; dynamic batching is not a step.

HARD RULE: classify the frame as CPU-bound or GPU-bound in the Profiler before changing code or content for
performance.

## Frame pacing

- Boot sets the frame cap once: `QualitySettings.vSyncCount` where the platform honours VSync, otherwise
  `Application.targetFrameRate = {{TARGET_FPS}}`; later changes come only from the player's settings.
- Menus, pause and turn-wait screens set `OnDemandRendering.renderFrameInterval` to 2 or higher (never in
  XR); gameplay restores 1.

HARD RULE: only the Boot/settings service writes `Application.targetFrameRate` or `QualitySettings.vSyncCount`.

<!-- IF:unity.platform.mobile -->
- Mobile: 30 fps is the default; 60 fps (usable ≈ 11 ms per track) only under the thermal and Adaptive
  Performance conditions of [platforms/mobile.md](platforms/mobile.md), which also owns the mobile
  frame-cap details.
<!-- /IF -->
<!-- IF:unity.platform.steam or unity.steam -->
- Steam Deck Verified needs ≥ 30 fps at 1280×800 on default settings — the Deck column is that floor
  ([platforms/steam.md](platforms/steam.md)).
<!-- /IF -->
<!-- IF:unity.platform.console -->
- Console frame and memory limits come from the platform holder under NDA: record the numbers in the console
  column without quoting NDA text ([platforms/console-notes.md](platforms/console-notes.md)).
<!-- /IF -->

<!-- IF:unity.multiplayer -->
## Multiplayer budgets

- Host-authoritative co-op budgets the host: the authoritative Sim, all AI and server netcode share the
  host's main thread, so host captures run at the maximum supported player count (bots allowed).
- The netcode row covers serialization and transport at the genre's tick rate
  ([multiplayer/netcode-selection.md](multiplayer/netcode-selection.md)); the authority model is in
  [architecture/netcode-architecture.md](architecture/netcode-architecture.md).

HARD RULE: co-op budgets are measured on the host with the maximum player count connected — never on a
client.
<!-- /IF -->
<!-- IF:unity.dedicated_server -->
- Dedicated server: one tick's work stays ≤ 50 % of the tick interval (1000 / tick Hz ms; kit heuristic),
  measured on the headless build
  ([multiplayer/dedicated-server-and-anticheat.md](multiplayer/dedicated-server-and-anticheat.md)).
<!-- /IF -->

## Anti-patterns

- "Optimised" or "faster" in a PR without a before/after table → capture numbers per affected row.
- Average fps as the metric → frame-time median and max per row.
- Budget numbers read in Editor Play Mode or from a Deep Profiling capture → the profiling-workflow procedure.
- GPU work tuned in a CPU-bound frame, or the reverse → classify first.
- `Application.targetFrameRate =` or `vSyncCount =` outside Boot/settings → the Boot frame cap.
- A new per-frame subsystem without a `PerfMarkers` entry and a split row → add both in the same PR.
- A budget raised to turn a red build green → capture and review first.
<!-- IF:unity.multiplayer -->
- Co-op performance judged from a client capture → host capture at the maximum player count.
<!-- /IF -->

## Sources

Unity e-books (Unity 6) — [Optimize for consoles and PCs](https://unity.com/resources/console-pc-game-performance-optimization-unity-6) ·
[Optimize for mobile, XR and web](https://unity.com/resources/mobile-xr-web-game-performance-optimization-unity-6).
Unity Manual — [Graphics performance fundamentals](https://docs.unity3d.com/6000.0/Documentation/Manual/OptimizingGraphicsPerformance.html) ·
[Deep profiling](https://docs.unity3d.com/6000.0/Documentation/Manual/profiler-deep-profiling.html) ·
[Application.targetFrameRate](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Application-targetFrameRate.html) ·
[Profile Analyzer](https://docs.unity3d.com/Packages/com.unity.performance.profile-analyzer@1.2/manual/index.html).
Vendors — [Arm GPU Best Practices](https://developer.arm.com/documentation/101897/latest/) ·
[Steam Deck compatibility review](https://partner.steamgames.com/doc/steamdeck/compat).

See also: [development/profiling-workflow.md](development/profiling-workflow.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[standards/rendering-urp.md](standards/rendering-urp.md) ·
[standards/physics-and-animation.md](standards/physics-and-animation.md) ·
[standards/build-size-and-startup.md](standards/build-size-and-startup.md)
