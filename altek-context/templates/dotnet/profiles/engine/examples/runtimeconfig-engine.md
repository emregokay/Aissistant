# Example: engine runtime configuration

Reference content of the engine host's project file and `runtimeconfig.template.json`, the GC latency-mode
controller, the start-up fingerprint and the CI check that proves a publish carries the declared values.
Every value and its reason is owned by
[standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md) (sections in the file map); root
build properties by [examples/directory-build-props.md](examples/directory-build-props.md); image, unit and
container limits by [build/containers-and-deployment.md](build/containers-and-deployment.md).

## 1. File map

| Path (from `{{REPO_ROOT}}`) | § | Owned by gc-and-runtime-config |
|---|---|---|
| `src/{{ROOT_NAMESPACE}}.Host/{{ROOT_NAMESPACE}}.Host.csproj` | 2 | §1 placement · §2 GC mode · §5 tiering · §6 deployment |
| `src/{{ROOT_NAMESPACE}}.Host/runtimeconfig.template.json` | 3 | §1 placement · §4 heap knobs |
| `src/{{ROOT_NAMESPACE}}.Host/Runtime/GcLatencyController.cs` | 4 | §3 latency mode |
| `src/{{ROOT_NAMESPACE}}.Host/Runtime/RuntimeFingerprint.cs` · `Log.cs` | 4 | §7 proof at runtime |
| `build/check-runtimeconfig.sh` | 5 | §1 published-file assertion; job order in [build/ci-pipeline.md](build/ci-pipeline.md) |

HARD RULE: the blocks are copied with their knob set intact; a knob changes only in the same PR as its row in
gc-and-runtime-config and its line in the §5 check.

## 2. Host project file

```xml
<!-- src/{{ROOT_NAMESPACE}}.Host/{{ROOT_NAMESPACE}}.Host.csproj -->
<Project Sdk="Microsoft.NET.Sdk.Web">                     <!-- Web: gRPC and the management port -->
  <PropertyGroup Label="GC mode: written out, never inherited from the SDK">
    <ServerGarbageCollection>true</ServerGarbageCollection>
    <ConcurrentGarbageCollection>true</ConcurrentGarbageCollection>
    <GarbageCollectionAdaptationMode>1</GarbageCollectionAdaptationMode>        <!-- DATAS -->
  </PropertyGroup>
  <PropertyGroup Label="Tiering and globalization">
    <TieredCompilation>true</TieredCompilation>
    <TieredPGO>true</TieredPGO>
    <InvariantGlobalization>true</InvariantGlobalization>
  </PropertyGroup>
<!-- IF:dotnet.aot -->
  <PropertyGroup Label="Native AOT: every trim feature switch decided">
    <PublishAot>true</PublishAot>
    <UseSystemResourceKeys>false</UseSystemResourceKeys>                        <!-- full messages -->
    <EventSourceSupport>true</EventSourceSupport>                               <!-- counters, traces -->
    <MetricsSupport>true</MetricsSupport>                                       <!-- Meter export -->
  </PropertyGroup>
<!-- /IF -->
  <!-- ItemGroup with the ProjectReferences of architecture/project-structure.md §2 follows -->
</Project>
```

- TFM, `LangVersion` and analyzer gates come from `Directory.Build.props`. The Web SDK switches Server GC on
  by itself, so the three GC-mode properties are written out anyway; a `.Worker` host carries the same groups.
- Every knob with an MSBuild property lives here and nowhere else; `ThreadPoolMinThreads` and
  `PublishReadyToRun` join this file only through the §3 variant rows.
- Image properties (`ContainerBaseImage`, `ContainerFamily`, user, ports):
  [build/containers-and-deployment.md](build/containers-and-deployment.md) §2.

## 3. `runtimeconfig.template.json`

```json
{
  "configProperties": {
    "System.GC.HeapHardLimitPercent": 75,
    "System.GC.ConserveMemory": 0
  }
}
```

Only knobs without an MSBuild property belong here. The SDK merges csproj and template into
`{{ROOT_NAMESPACE}}.Host.runtimeconfig.json` beside the binary — the file the runtime reads and §5 checks.
JSON values are decimal; a `DOTNET_*` override in a manifest or unit is hexadecimal
(`DOTNET_GCHeapHardLimitPercent=0x3C` is 60 %) and never the only declaration.

| Variant (gc-and-runtime-config §) | Change | File |
|---|---|---|
| Single-core host or a 1-CPU quota (§2) | `ServerGarbageCollection` → `false`; delete `GarbageCollectionAdaptationMode` | csproj |
| DATAS lost the recorded A/B (§2) | `GarbageCollectionAdaptationMode` → `0`, ADR with the numbers | csproj |
| Several engine processes on one host (§2, §4) | `"System.GC.NoAffinitize": true`; `HeapHardLimitPercent` → this process's share | template |
| Engine threads pinned to cores (§4) | `"System.GC.HeapAffinitizeRanges": "<cores not pinned>"`; unit `CPUAffinity=` | template, unit |
| Pool IO bursts measured (§4) | `<ThreadPoolMinThreads>` → the measured peak | csproj |
| Cold start to `Live` over the startup-probe budget (§6) | `<PublishReadyToRun>true</PublishReadyToRun>`; publish with `-r <rid>` | csproj |

Every changed row also changes the §5 assertion in the same PR.

## 4. Latency mode and fingerprint

```csharp
// src/{{ROOT_NAMESPACE}}.Host/Runtime/GcLatencyController.cs — singleton; lifecycle worker only
using System.Runtime;

namespace {{ROOT_NAMESPACE}}.Host.Runtime;

public sealed class GcLatencyController(ILogger<GcLatencyController> logger)
{
    /// <summary>Armed → Live; false when the runtime kept another mode — the engine stays Armed.</summary>
    public bool EnterLive() => Set(GCLatencyMode.SustainedLowLatency);

    /// <summary>Every exit from Live: halt, drain, shutdown.</summary>
    public void LeaveLive() => Set(GCLatencyMode.Interactive);

    private bool Set(GCLatencyMode wanted)
    {
        var before = GCSettings.LatencyMode;
        GCSettings.LatencyMode = wanted;
        var actual = GCSettings.LatencyMode;                        // read back: needs concurrent GC
        logger.GcLatencyModeChanged(before, wanted, actual);
        return actual == wanted;
    }
}
```

```csharp
// src/{{ROOT_NAMESPACE}}.Host/Runtime/RuntimeFingerprint.cs — StartingAsync runs before any worker starts
using System.Runtime;
using System.Runtime.InteropServices;

namespace {{ROOT_NAMESPACE}}.Host.Runtime;

public sealed class RuntimeFingerprint(ILogger<RuntimeFingerprint> logger) : IHostedLifecycleService
{
    public Task StartingAsync(CancellationToken cancellationToken)
    {
        logger.RuntimeFingerprint(GCSettings.IsServerGC, GCSettings.LatencyMode, Environment.ProcessorCount,
            GC.GetGCMemoryInfo().TotalAvailableMemoryBytes,
            AppContext.GetData("System.GC.DynamicAdaptationMode"), RuntimeInformation.FrameworkDescription);
        return Task.CompletedTask;
    }

    public Task StartAsync(CancellationToken cancellationToken) => Task.CompletedTask;
    public Task StartedAsync(CancellationToken cancellationToken) => Task.CompletedTask;
    public Task StoppingAsync(CancellationToken cancellationToken) => Task.CompletedTask;
    public Task StopAsync(CancellationToken cancellationToken) => Task.CompletedTask;
    public Task StoppedAsync(CancellationToken cancellationToken) => Task.CompletedTask;
}
```

```csharp
// src/{{ROOT_NAMESPACE}}.Host/Runtime/Log.cs — host id range 1000–1999 (standards/logging.md §3)
using System.Runtime;

namespace {{ROOT_NAMESPACE}}.Host.Runtime;

internal static partial class Log
{
    [LoggerMessage(EventId = 1101, Level = LogLevel.Information, Message = "Runtime ServerGc {ServerGc} "
        + "LatencyMode {LatencyMode} Processors {Processors} GcAvailableBytes {GcAvailableBytes} "
        + "Datas {Datas} Framework {Framework}")]
    public static partial void RuntimeFingerprint(this ILogger logger, bool serverGc,
        GCLatencyMode latencyMode, int processors, long gcAvailableBytes, object? datas, string framework);

    [LoggerMessage(EventId = 1102, Level = LogLevel.Information,
        Message = "GC latency mode {Before} to {Wanted}; runtime reports {Actual}")]
    public static partial void GcLatencyModeChanged(
        this ILogger logger, GCLatencyMode before, GCLatencyMode wanted, GCLatencyMode actual);
}
```

- Host registration in `AddHost()` (called from `Program.cs`): `AddHostedService<RuntimeFingerprint>()` first,
  then `AddSingleton<GcLatencyController>()`
  ([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §1).
- The engine-lifecycle worker is the only caller: `EnterLive()` on `Armed → Live` (`false` keeps the
  engine `Armed`) and `LeaveLive()` on every exit from `Live`
  ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §6).
- `ServerGc`, `LatencyMode`, `Processors` and `GcAvailableBytes` are what the process runs with after any
  `DOTNET_*` override; `Processors` shows the integer CPU quota, `GcAvailableBytes` the heap limit the GC
  applies (container or machine memory × `HeapHardLimitPercent`).

## 5. Proof on the published output

```bash
#!/usr/bin/env bash
# build/check-runtimeconfig.sh <publish-dir> — CI publish job, after `dotnet publish -c Release -r <rid>`
set -euo pipefail
PUBLISH_DIR=${1:?usage: check-runtimeconfig.sh <publish-dir>}
jq -e '.runtimeOptions.configProperties
  | ."System.GC.Server" == true and ."System.GC.Concurrent" == true
    and ."System.GC.DynamicAdaptationMode" == 1 and ."System.GC.HeapHardLimitPercent" == 75
    and ."System.GC.ConserveMemory" == 0 and ."System.Runtime.TieredCompilation" == true
    and ."System.Runtime.TieredPGO" == true and ."System.Globalization.Invariant" == true' \
  "$PUBLISH_DIR/{{ROOT_NAMESPACE}}.Host.runtimeconfig.json"
```

- The generated file is checked, not the sources: it is what the runtime reads after the SDK merged its own
  defaults with the csproj and the template. A missing file fails the job as well (`jq` exit 2).
<!-- IF:dotnet.aot -->
- A Native AOT publish has no runtimeconfig to read: the job starts the binary once and asserts the
  `RuntimeFingerprint` line instead (gc-and-runtime-config §6).
<!-- /IF -->
- Benchmarks and load runs execute with these values ([quality/benchmarking.md](quality/benchmarking.md) §2);
  GC pause and allocation diagnostics:
  [standards/latency-measurement.md](standards/latency-measurement.md) §7.

## Anti-patterns

- Copying only the template — the GC mode and tiering live in the csproj block.
- `"System.GC.Server"` or `"System.Runtime.TieredPGO"` added to the template "to be safe" — one source
  per knob.
- A knob moved between files, or a variant row applied, with the §5 script unchanged.
- `GarbageCollectionAdaptationMode` kept after `ServerGarbageCollection` became `false`.
- `GCSettings.LatencyMode =` in a stage, a worker or `Program.cs` — `GcLatencyController` only.
- `<PublishReadyToRun>true</PublishReadyToRun>` without a measured start-up overrun;
  `PublishReadyToRunComposite` in any form.
- `DOTNET_GCHeapHardLimitPercent=75` in a manifest — hexadecimal (`0x4B`); the template already declares 75.
- A committed or hand-edited `*.runtimeconfig.json` — the SDK generates it from the csproj and the template.

## Sources

- GC runtime configuration settings —
  https://learn.microsoft.com/en-us/dotnet/core/runtime-config/garbage-collector
- Dynamic adaptation to application sizes (DATAS) —
  https://learn.microsoft.com/en-us/dotnet/standard/garbage-collection/datas
- Preparing for the .NET 10 GC — https://devblogs.microsoft.com/dotnet/preparing-for-dotnet-10-gc/
- GC latency modes — https://learn.microsoft.com/en-us/dotnet/standard/garbage-collection/latency
- Compilation settings (TieredCompilation, TieredPGO) —
  https://learn.microsoft.com/en-us/dotnet/core/runtime-config/compilation
- Threading settings — https://learn.microsoft.com/en-us/dotnet/core/runtime-config/threading
- ReadyToRun deployment — https://learn.microsoft.com/en-us/dotnet/core/deploying/ready-to-run
- Native AOT deployment — https://learn.microsoft.com/en-us/dotnet/core/deploying/native-aot/
- Trimming options (feature switches) —
  https://learn.microsoft.com/en-us/dotnet/core/deploying/trimming/trimming-options
- dotnet/sdk PR #746 (`ServerGarbageCollection` → runtimeconfig) — https://github.com/dotnet/sdk/pull/746
- Performance best practices with gRPC (Server GC in ASP.NET Core) —
  https://learn.microsoft.com/en-us/aspnet/core/grpc/performance

See also: [standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md) ·
[build/containers-and-deployment.md](build/containers-and-deployment.md) ·
[architecture/engine-pipeline.md](architecture/engine-pipeline.md) ·
[standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) ·
[examples/directory-build-props.md](examples/directory-build-props.md)
