# Profiling workflow

How {{PROJECT_NAME}} measures performance: capture setup, routine, before/after comparison, the tool for each
question, GC.Alloc verification and regression triage. The numbers a capture is judged against and what counts
as proof are in [standards/performance-budgets.md](standards/performance-budgets.md); allocation rules are in
[standards/memory-and-pooling.md](standards/memory-and-pooling.md).

## 1. Capture setup

| Setting | Value |
|---|---|
| Build | Development Build with Autoconnect Profiler, the shipping scripting backend (IL2CPP) and the shipping Quality level of the platform |
| Device | the platform's reference device named in [PROJECT_MAP.md](PROJECT_MAP.md) |
| Deep Profiling | off; on only for a short session on a narrow scope to locate a cost, never for numbers |
| Markers | the `PerfMarkers` entries of performance-budgets.md, plus `ProfilerMarker.Auto()` scopes around suspect code |
| Run | scripted and input-free: fixed seed, fixed save, fixed camera path, the same scene per budget row |
| Warm-up | the first 300 frames after a load are discarded — first use of shaders and assets (kit heuristic) |
| Length | the frame count performance-budgets.md requires, per side of a comparison |
| Files | `<platform>_<build>_<scene>_<yyyymmdd>.data`; a Profile Analyzer `.pdata` stays with its source `.data`; stored as CI artifacts or on the team share, never in Git |
<!-- IF:unity.platform.mobile -->
| Mobile | before and after start at the same thermal state — same device, same soak minutes, recorded in the PR ([platforms/mobile.md](platforms/mobile.md)) |
<!-- /IF -->

HARD RULE: a number that decides a budget row, a before/after table or a release note comes from a Development
Build on the reference device; Editor Play Mode and Deep Profiling captures only locate costs.

HARD RULE: the before and after captures share device, build type, Quality level, scene, seed and frame count;
a comparison across different setups is void and is captured again.

## 2. Routine

| When | Capture | Tool | Result |
|---|---|---|---|
| a PR touching per-frame code, rendering content or a budget row | affected rows, before and after | Profiler → Profile Analyzer Compare | the before/after table of the PR |
| a merge that changes a reference scene's content or adds a per-frame system | every reference scene, before and after | Profile Analyzer Compare | the merge PR |
| weekly, on each reference device | CPU, GPU, memory and draw calls of every reference scene | Profiler, Frame Debugger | a dated row per scene in the performance log named in PROJECT_MAP.md |
| monthly and before each release | snapshots before and after one full load–unload cycle | Memory Profiler 1.1 Compare | leak verdict per memory-and-pooling.md |
| each release candidate | the whole budget table | all of §3 | release notes (performance-budgets.md) |
| nightly | Performance Testing results against the baseline | Performance Testing 3.6 | CI result ([development/testing.md](development/testing.md) §6) |

- The weekly capture is compared with the previous week in Profile Analyzer; a row that moved is triaged (§5).

## 3. Tool map

| Question | Tool | How |
|---|---|---|
| which track is over budget, which marker costs most | Unity Profiler: CPU Usage (Timeline, Hierarchy), GPU Usage | classify first, per performance-budgets.md §Classify before optimising |
| did a change help across many frames | Profile Analyzer 1.2: Single and Compare views | median and max per marker, whole capture on each side |
| what allocates, and from where | Profiler Hierarchy `GC Alloc` column and GC.Alloc call stacks | §4 |
| memory totals, growth, leaks | Memory Profiler 1.1: snapshot, Compare | on device; the min-spec device for the budget |
| why draws do not batch; batch and SetPass counts | Frame Debugger attached to the player; Profiler Rendering module | batch-break reason per draw event |
| GPU cost per draw, overdraw | RenderDoc; the platform holder's tools on console | after Frame Debugger has named the pass |
| code, settings and shader-variant issues | Project Auditor (built into the Editor from 6.4; on 6000.3 the package, version unverified) | before each release ([standards/project-settings.md](standards/project-settings.md)) |
| did a hot function regress | Performance Testing 3.6 | [development/testing.md](development/testing.md) §6 |
<!-- IF:unity.render_pipeline=urp -->
| which render pass costs what | Render Graph Viewer, connected to a player build (6.3+) | pass list per camera ([standards/rendering-urp.md](standards/rendering-urp.md)) |
<!-- /IF -->

- Timings come from markers — never from `Stopwatch`, `Time.realtimeSinceStartup` or `Debug.Log` timers in
  gameplay assemblies.

## 4. GC.Alloc verification

1. Capture per §1 during gameplay; loading screens are excluded (memory-and-pooling.md allows allocation
   there).
2. Profile Analyzer: filter the marker `GC.Alloc` — its count is 0 in every gameplay frame; the Profiler
   Hierarchy `GC Alloc` column reads 0 B.
3. For each allocating frame, enable Call Stacks for `GC.Alloc` in the CPU Usage module, capture again and
   follow the sample to the calling method.
4. Fix it with the bans of memory-and-pooling.md; a new capture shows 0 B; the PR carries both captures.
5. Guard the fixed entry point with a Performance test using `.GC()`
   ([development/testing.md](development/testing.md) §6).

- The source of a new allocation or hitch seen in the weekly capture is identified in the same week: an issue
  with the capture file, the call stack and the budget row it breaks.

## 5. Regression triage

A regression is a row over budget, or a row median > 10 % worse than the last baseline (kit heuristic, the
same tolerance as the nightly performance tests).

| Step | Action | Output |
|---|---|---|
| 1 Reproduce | two captures per §1 on the reference device; a delta that the two captures do not both show is noise | two `.data` files |
| 2 Classify | CPU main thread, CPU render thread or GPU ([standards/performance-budgets.md](standards/performance-budgets.md)) | the bound |
| 3 Locate | Profile Analyzer Compare, baseline against current, sorted by median delta | the marker and its budget row |
| 4 Bisect | nightly performance history first, then `git bisect` running the Performance test | the introducing commit |
| 5 Fix | change only the code or content behind that row | a PR with before/after |
| 6 Baseline | move the baseline only in a PR that attaches the justifying capture | a new baseline |

HARD RULE: no regression fix starts before steps 1–3 have produced two reproducing captures and a named
marker; a fix without them is reverted.

## Anti-patterns

- A budget read in Editor Play Mode or with Deep Profiling on → a Development Build capture on the device.
- A screenshot of one Profiler frame as proof → Profile Analyzer over the whole capture.
- "Before" on a cold phone and "after" on a hot one → the same thermal state and soak time.
- `Stopwatch` or `Debug.Log` timers around gameplay code → a `ProfilerMarker`.
- `*.data` or `*.pdata` committed to Git → CI artifacts or the team share.
- A `.pdata` kept without its `.data` → keep both.
- A fix started from a hunch → triage steps 1–3 first.

## Sources

Unity Manual — [Deep profiling](https://docs.unity3d.com/6000.0/Documentation/Manual/profiler-deep-profiling.html) ·
[Frame Debugger](https://docs.unity3d.com/6000.0/Documentation/Manual/FrameDebugger.html) ·
[Graphics performance fundamentals](https://docs.unity3d.com/6000.0/Documentation/Manual/OptimizingGraphicsPerformance.html).
Packages — [Profile Analyzer 1.2](https://docs.unity3d.com/Packages/com.unity.performance.profile-analyzer@1.2/manual/index.html) ·
[Memory Profiler 1.1](https://docs.unity3d.com/Packages/com.unity.memoryprofiler@1.1/manual/index.html) ·
[Performance Testing 3.6](https://docs.unity3d.com/Packages/com.unity.test-framework.performance@3.6/manual/index.html).
Unity e-books (Unity 6) — [Optimize for consoles and PCs](https://unity.com/resources/console-pc-game-performance-optimization-unity-6) ·
[Optimize for mobile, XR and web](https://unity.com/resources/mobile-xr-web-game-performance-optimization-unity-6).

See also: [standards/performance-budgets.md](standards/performance-budgets.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[development/testing.md](development/testing.md) ·
[standards/build-size-and-startup.md](standards/build-size-and-startup.md) ·
[development/feature-checklist.md](development/feature-checklist.md)
