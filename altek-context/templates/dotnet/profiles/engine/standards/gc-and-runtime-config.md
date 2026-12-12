# GC and runtime configuration

Governs how an engine host sets the garbage collector, the GC latency mode, JIT tiering and the deployment
mode, where each runtime knob is declared and how the running values are proven. Allocation discipline is
owned by [standards/memory-and-allocation.md](standards/memory-and-allocation.md), container CPU and memory
limits by [build/containers-and-deployment.md](build/containers-and-deployment.md) §3, GC dashboards and
alerts by [standards/observability.md](standards/observability.md) §6.

## 1. Where a knob is declared

| Knob | Declared in | Members |
|---|---|---|
| Has an MSBuild property | Host `.csproj` | `ServerGarbageCollection`, `ConcurrentGarbageCollection`, `GarbageCollectionAdaptationMode`, `TieredCompilation`, `TieredPGO`, `ThreadPoolMinThreads` |
| Has none | Host `runtimeconfig.template.json`, `configProperties` | `System.GC.HeapHardLimitPercent`, `System.GC.ConserveMemory`, `System.GC.HeapAffinitizeRanges`, `System.GC.NoAffinitize` |
| Publish-time switch | Host `.csproj` | `PublishReadyToRun`, `PublishAot`, `InvariantGlobalization` (containers doc §2) |
| Per-environment override | `DOTNET_*` variable in the manifest or unit | hexadecimal values; never the only source (containers doc §3) |

- One source per knob. The SDK merges both files into `<Host>.runtimeconfig.json` beside the binary, and
  that generated file is what the runtime reads.
- The Web SDK (`Microsoft.NET.Sdk.Web`, used by gRPC hosts) turns `ServerGarbageCollection` on by itself,
  so an engine never inherits a GC mode: the three GC-mode properties are always written out.
- CI fails when the published file differs from the declared values; complete files:
  [examples/runtimeconfig-engine.md](examples/runtimeconfig-engine.md).

```bash
jq -e '.runtimeOptions.configProperties | ."System.GC.Server" == true and ."System.GC.Concurrent" == true
  and ."System.GC.DynamicAdaptationMode" == 1 and ."System.Runtime.TieredPGO" == true' \
  "$PUBLISH_DIR/{{ROOT_NAMESPACE}}.Host.runtimeconfig.json"
```

HARD RULE: every GC and tiering knob of the engine host, and every thread-pool knob it changes, is declared
exactly once (csproj property or `runtimeconfig.template.json`) and asserted in the published runtimeconfig;
an SDK default or an environment variable is never the only source.

## 2. GC mode

| Host shape | `ServerGarbageCollection` | `ConcurrentGarbageCollection` | `GarbageCollectionAdaptationMode` |
|---|---|---|---|
| Engine on ≥ 2 cores (default) | `true` | `true` | `1` (DATAS) |
| Several engine processes on one host | `true` | `true` | `1`, plus `System.GC.NoAffinitize=true` and a heap share each (§4) |
| A/B shows DATAS costing > 2 % throughput or > 10 % p99 | `true` | `true` | `0`, with the A/B numbers in an ADR |
| Single-core host or a 1-CPU quota | `false` | `true` | not set — a Server-GC-only knob |

- Server GC runs one heap and one high-priority GC thread per logical CPU; a 1-CPU process always runs
  Workstation GC. DATAS (opt-in on .NET 8, default for Server GC since .NET 9) starts at one heap, adds heaps
  on demand and targets a 2 % throughput cost (`DTargetTCP`); Microsoft measured > 80 % less working set for
  a 2–3 % RPS cost on 48 cores, with more gen0/gen1 collections.
- The A/B replays one recorded journal on the production host shape with only the mode changed and records
  throughput, p99, gen0/gen1/gen2 counts and working set.
- DATAS, heap-count and heap-affinity knobs have no effect under Workstation GC; declaring them there is a
  defect.

HARD RULE: an engine runs Server GC with concurrent GC and DATAS; Workstation GC is allowed only on a
single-core host, and DATAS is turned off only by an A/B recorded in an ADR.

## 3. Latency mode

| Engine state ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §6) | `GCSettings.LatencyMode` | Written by |
|---|---|---|
| `Cold` → `Armed` | `Interactive` (the default with concurrent GC) | nobody |
| entering `Live` | `SustainedLowLatency` | `GcLatencyController` |
| leaving `Live` (halt, shutdown) | `Interactive` | `GcLatencyController` |

- `SustainedLowLatency` avoids blocking gen2 collections while background GC runs; the GC docs name it for
  work that must answer fast through a long active window (market data during trading hours). It needs
  concurrent GC: the controller reads the mode back after writing it, and a mismatch blocks `Armed → Live`.
- The heap grows larger in this mode: the memory limit is sized from the peak heap of a full replayed
  session with the mode on.
- `GCLatencyMode.LowLatency` (Workstation only, short windows), `GC.TryStartNoGCRegion` and `GC.Collect`
  are not used by an engine.

HARD RULE: only `GcLatencyController` writes `GCSettings.LatencyMode`, and only on the `Live` transitions;
`LowLatency`, `TryStartNoGCRegion` and `GC.Collect` are forbidden.

## 4. Heap, affinity and thread knobs

| Knob | Engine value | Rule |
|---|---|---|
| `System.GC.HeapHardLimitPercent` | `75`, declared | the container default made explicit; heap shares of co-located processes: containers doc §3 |
| `System.GC.ConserveMemory` | `0` | 1–9 trade more frequent GCs and longer pauses for memory (the LOH gets compacted) |
| `System.GC.LOHThreshold` | not set (85,000 B) | raised only with a benchmark showing fewer gen2 GCs; smaller values are rejected |
| `System.GC.HeapAffinitizeRanges` | the cores not pinned to engine threads | only with pinning ([standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) §4) |
| `System.GC.NoAffinitize` | `true` on hosts shared with other processes | GC threads float instead of owning cores |
| `ThreadPoolMinThreads` | measured peak of concurrent IO operations on the pool | default `Environment.ProcessorCount`; hot loops never use the pool |
| `System.Threading.DefaultStackSize` | not set | .NET 10 knob; dedicated threads pass `maxStackSize` instead |
| `DOTNET_GCLargePages` | not set | experimental: needs a hard limit, pre-allocated huge pages and an A/B |
| `System.GC.CpuGroup` | not set | Windows hosts with > 64 logical CPUs only |

- Server GC creates up to one heap per CPU in `Environment.ProcessorCount`, which the runtime fixes at start
  from the affinity mask and the integer CPU quota (containers doc §3).
<!-- IF:dotnet.tfm=net8.0 -->
- Known deviation (`net8.0`): DATAS is opt-in on .NET 8, so `GarbageCollectionAdaptationMode=1` is what
  turns it on; `System.Threading.DefaultStackSize` does not exist there.
<!-- /IF -->

## 5. Tiering, PGO and warm-up

| Setting | Value | Why |
|---|---|---|
| `TieredCompilation` | `true` | tier 0 → instrumented → tier 1; off means no Dynamic PGO |
| `TieredPGO` | `true` (default since .NET 8) | devirtualization and block layout from real calls |
| `TieredCompilationQuickJitForLoops` | not set (on with OSR since .NET 7) | OSR moves hot loops to optimized code |
| `DOTNET_TC_*`, `DOTNET_OSR_*` | not set | their defaults are the warm-up contract below |

- Release-runtime defaults: a method is promoted after 30 calls (`TC_CallCountThreshold`) once tier-0 JIT
  activity has been quiet for 100 ms (`TC_CallCountingDelayMs`); a hot loop reaches optimized code through
  on-stack replacement after 10 patchpoint hits of 1,000 iterations (`OSR_HitLimit`, `OSR_CounterBump`).
- The warm-up of engine-pipeline §6 replays a recorded journal slice, not uniform synthetic events: Dynamic
  PGO shapes tier-1 code after the branches the warm-up exercised.
- Warm-up is complete when every `[HotPath]` entry point has run ≥ 30 times after the 100 ms quiet window
  and `JitInfo.GetCompiledMethodCount()` has not changed for 1 s; `/health/startup` reports it
  ([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §5).

HARD RULE: `TieredCompilation` and `TieredPGO` stay `true` and the `TC_*`/`OSR_*` defaults stay untouched;
start-up latency is removed by warm-up, never by disabling tiering.

## 6. Deployment mode

| Mode | Steady state | Start-up | Use when |
|---|---|---|---|
| JIT + tiering + Dynamic PGO | best | JIT cost, absorbed by warm-up | default for every engine host |
| ReadyToRun (`PublishReadyToRun=true` + RID) | same once hot methods re-JIT | faster; images 2–3× larger | cold start to `Live` exceeds the startup-probe budget |
| Native AOT (`PublishAot=true`) | no JIT, no Dynamic PGO | fastest, smallest | `dotnet.aot` hosts whose replay benchmark stays within the p99 budget |

- ReadyToRun code runs like tier 0 and tiering re-JITs the hot methods; composite ReadyToRun serves hosts
  without tiering and is not used.
- AOT readiness holds in every engine: Domain and Application projects set
  `<IsAotCompatible>true</IsAotCompatible>` (trim, single-file and AOT analyzers; warnings are errors);
  `Reflection.Emit`, `Expression.Compile` and `Assembly.LoadFile` do not appear in repository code; JSON
  reflection is off per [standards/serialization.md](standards/serialization.md).
<!-- IF:dotnet.aot -->
- Native AOT host: the csproj sets every trim feature switch — `InvariantGlobalization=true`,
  `UseSystemResourceKeys=false` (full exception messages), `EventSourceSupport=true` and `MetricsSupport=true`
  (`dotnet-counters`, `dotnet-trace` and `System.Diagnostics.Metrics` need them); `UseSizeOptimizedLinq`
  (.NET 10, on under AOT) stays on. The binary carries its settings inside (unverified), so CI starts it
  once and asserts the §7 fingerprint instead of reading a runtimeconfig file.
<!-- /IF -->

## 7. Proof at runtime

- At start the host logs one `Information` line through `[LoggerMessage]`
  ([standards/logging.md](standards/logging.md)): `GCSettings.IsServerGC`, `GCSettings.LatencyMode`,
  `Environment.ProcessorCount`, `GC.GetGCMemoryInfo().TotalAvailableMemoryBytes`,
  `AppContext.GetData("System.GC.DynamicAdaptationMode")`, `RuntimeInformation.FrameworkDescription`.
  `GcLatencyController` logs every mode change it makes.
- GC pause and allocation alerts: observability §6. GC traces and counters on a live engine:
  [standards/latency-measurement.md](standards/latency-measurement.md).

## Anti-patterns

- `<TieredCompilation>false`, `<TieredPGO>false`, `<TieredCompilationQuickJitForLoops>false` — warm-up.
- A Web SDK engine host whose csproj omits `ServerGarbageCollection` — declare all three GC-mode properties.
- `GarbageCollectionAdaptationMode` or `HeapAffinitizeRanges` beside `ServerGarbageCollection=false`.
- One knob in both the csproj and `runtimeconfig.template.json`; `DOTNET_gcServer` as the only source.
- `GCSettings.LatencyMode =` outside `GcLatencyController`; `GCLatencyMode.LowLatency`; `TryStartNoGCRegion(`.
- `System.GC.ConserveMemory` ≠ 0; `System.GC.LOHThreshold` without a benchmark in `benchmarks/`.
- `DOTNET_TieredCompilation=0` or `DOTNET_TC_CallCountThreshold` in a manifest or unit file.
- Warm-up from uniform synthetic events; `Live` before the JIT method count settles.
- `Expression.Compile(`, `Assembly.LoadFile(`, `System.Reflection.Emit` in repository code.

## Sources

- GC configuration settings — https://learn.microsoft.com/en-us/dotnet/core/runtime-config/garbage-collector · DATAS — https://learn.microsoft.com/en-us/dotnet/standard/garbage-collection/datas
- Workstation and server GC — https://learn.microsoft.com/en-us/dotnet/standard/garbage-collection/workstation-server-gc · Latency modes — https://learn.microsoft.com/en-us/dotnet/standard/garbage-collection/latency
- Preparing for the .NET 10 GC — https://devblogs.microsoft.com/dotnet/preparing-for-dotnet-10-gc/ · Large object heap — https://learn.microsoft.com/en-us/dotnet/standard/garbage-collection/large-object-heap
- Compilation settings — https://learn.microsoft.com/en-us/dotnet/core/runtime-config/compilation · clrconfigvalues.h (TC_*, OSR_* defaults) — https://github.com/dotnet/runtime/blob/main/src/coreclr/inc/clrconfigvalues.h
- Performance Improvements in .NET 7 (OSR) — https://devblogs.microsoft.com/dotnet/performance_improvements_in_net_7/ · Threading settings — https://learn.microsoft.com/en-us/dotnet/core/runtime-config/threading
- ReadyToRun — https://learn.microsoft.com/en-us/dotnet/core/deploying/ready-to-run · Native AOT — https://learn.microsoft.com/en-us/dotnet/core/deploying/native-aot/ · Trimming options — https://learn.microsoft.com/en-us/dotnet/core/deploying/trimming/trimming-options
- Performance best practices with gRPC (Server GC in ASP.NET Core) — https://learn.microsoft.com/en-us/aspnet/core/grpc/performance

See also: [build/containers-and-deployment.md](build/containers-and-deployment.md) ·
[standards/memory-and-allocation.md](standards/memory-and-allocation.md) ·
[standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) ·
[standards/latency-measurement.md](standards/latency-measurement.md) ·
[examples/runtimeconfig-engine.md](examples/runtimeconfig-engine.md)
