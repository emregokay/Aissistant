# Benchmarking

Micro-benchmarks with BenchmarkDotNet, the `benchmarks/` project contract, how a result is read, the CI
regression gate and the load-test tool decision. NOT here: unit and integration tests
([quality/testing.md](quality/testing.md), [quality/testing-integration.md](quality/testing-integration.md)),
workflow wiring ([build/ci-pipeline.md](build/ci-pipeline.md)) and in-process latency histograms, the
per-entity latency line and the `{{LATENCY_BUDGET_US}}` budget table, which belong to the engine's
latency-measurement doc.

## 1. When a benchmark is required

| Claim or decision | Required artifact | Gate |
|---|---|---|
| "zero allocation" claim | `[MemoryDiagnoser]` benchmark of the path | `Allocated = 0 B` steady state |
| "faster" or "cheaper" in a PR | before/after table from one run | `Ratio` < 1.00, `Allocated` not higher |
| `decimal` → fixed-point `long` | benchmark of the arithmetic path | `decimal` is the measured bottleneck |
| `Channel<T>` → ring buffer | hand-off benchmark, p99 per item | p99 budget < 10 µs justifies the ring |
| `Vector256/512`, pooled `ValueTask`, `LOHThreshold` | method benchmark | beats the default, else revert |
| new per-event stage (engine) | benchmark class for the stage | `Mean`, `Allocated` within the budget |

- The artifact is the exporter output (markdown table in the PR, JSON in the run), not a sentence.
- A benchmark that justified a decision stays in `benchmarks/` and runs in the gate; deleting it reopens
  the decision (ADR).
- Cold code (startup, configuration, admin RPCs) is not benchmarked; the readable form wins there.

HARD RULE: a performance claim in a PR ("faster", "zero-alloc", "lock-free wins") carries a BenchmarkDotNet
result table; a claim without numbers is a defect and the simpler code stays.

## 2. Project layout

```text
benchmarks/{{ROOT_NAMESPACE}}.Benchmarks/
├── {{ROOT_NAMESPACE}}.Benchmarks.csproj   # OutputType Exe; ProjectReference to src/ projects only
├── Program.cs                             # BenchmarkSwitcher.FromAssembly(...).Run(args)
├── BenchmarkConfig.cs                     # shared IConfig: exporters, diagnosers (optional)
├── Fakes/                                 # hand-written doubles the benchmarks need
└── <Subsystem>/<Type>Benchmarks.cs        # one class per benchmarked type or stage
```

| Property / item | Value | Rule |
|---|---|---|
| `OutputType` | `Exe` | BenchmarkDotNet runs each job in a separate process |
| `PackageReference BenchmarkDotNet` | 0.15.8 (verified 2026-09-28) | only in `benchmarks/` projects |
| `ProjectReference` | `src/` projects under test | never a `tests/` project; doubles live in `Fakes/` |
| `IsPackable`, `IsTestProject` | `false`, `false` | not published, not discovered by `dotnet test` |
| `Optimize` | inherited from Release | the optimizations validator refuses a non-optimized assembly |
| CS1591 | `none` | per [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) §4 |
| GC mode, `TieredPGO` | the host's `runtimeconfig` values | another GC mode → informational only |

- Engine split: one project per hot subsystem (`{{ROOT_NAMESPACE}}.Benchmarks.<Subsystem>`) once a project
  holds more than 20 benchmark classes; every benchmark project stays under `benchmarks/`
  ([architecture/project-structure.md](architecture/project-structure.md) §1).

HARD RULE: `benchmarks/` projects reference `src/` projects only; a `PackageReference` to BenchmarkDotNet
in a `src/` or `tests/` project is a defect.

## 3. Benchmark class contract

```csharp
[MemoryDiagnoser]                        // mandatory on every class
[ThreadingDiagnoser]                     // pool-, lock- or channel-heavy code only
public class OrderBookBenchmarks
{
    [Params(1, 64, 1_024)] public int Depth;
    private OrderBook _book = null!;

    [GlobalSetup] public void Setup() => _book = OrderBookFixture.Build(Depth, seed: 42);

    [Benchmark(Baseline = true)] public decimal Current() => _book.BestBidLinear();
    [Benchmark] public decimal Candidate() => _book.BestBidIndexed();
}
```

| Rule | Value |
|---|---|
| Configuration | Release: `dotnet run -c Release --project benchmarks/<Project> -- --filter '*'` |
| Debugger, test runner | never; a `[Fact]` timing a `Stopwatch` is not a benchmark |
| `[MemoryDiagnoser]` | every class (allocated bytes accurate to 0.5 %) |
| `[ThreadingDiagnoser]` | classes exercising `ThreadPool`, `lock`, `SemaphoreSlim`, channels |
| Result consumption | return the value or `Consumer.Consume(...)`; a discarded result is dead code |
| Baseline | exactly one `[Benchmark(Baseline = true)]` per class, producing the `Ratio` column |
| Inputs | `[Params]` for sizes, `[Arguments]`/`[ArgumentsSource]` for values; seeded random only |
| Setup | `[GlobalSetup]` for state; `[IterationSetup]` only when the body mutates its input |
| Job | default job (`IterationTime` 500 ms, 15–100 iterations, `MaxRelativeError` 0.02) in CI |
| Local shortcuts | `--job short` on a developer machine only; `--job dry` never decides anything |
| Multi-runtime | `--runtimes net8.0 net10.0` with `[HideColumns("Error", "RatioSD")]` |
| Exporters | `--exporters json` (`*-report-full.json`) for the gate; GitHub markdown for the PR |

HARD RULE: benchmarks run in Release from the CLI; Debug, debugger-attached and in-test runs are forbidden
and `JitOptimizationsValidator.DontFailOnError` is never configured.

HARD RULE: every benchmark class carries `[MemoryDiagnoser]` and every benchmark method returns or consumes
its result.

## 4. Reading a result

| Column | Meaning | Rerun or investigate when |
|---|---|---|
| `Mean`, `Median` | the compared numbers | they differ by > 10 % (bimodal distribution) |
| `Error` | half of the 99.9 % confidence interval | `Error` > 5 % of `Mean` |
| `StdDev` | run noise | > 10 % of `Mean` on the dedicated runner |
| `Ratio`, `RatioSD` | decision column against the baseline | `RatioSD` > 0.10 |
| `Allocated`, `Gen0/1/2` | allocation gate | any increase on a zero-alloc benchmark |

- Compare `Ratio` within one run, never absolute nanoseconds across machines or days; a result that holds
  on only one of two runs is noise.

## 5. CI regression gate

| Item | Value |
|---|---|
| Workflow | `bench.yml`: merges to `main`, nightly schedule, manual dispatch, PRs labelled `perf` |
| Runner | one dedicated label (`runs-on: [self-hosted, bench]`), fixed hardware, one job at a time |
| Run | default job, Release, `--exporters json --filter '*'` (PR runs may filter to the touched subsystem) |
| Baseline | the last `main` run's `*-report-full.json`, stored by `github-action-benchmark` |
| Action | `tool: benchmarkdotnet`, `alert-threshold: '110%'`, `fail-on-alert: true` |
| Time gate | `Mean` more than 10 % above baseline fails |
| Allocation gate | JSON `Memory.BytesAllocatedPerOperation`: zero-alloc class any rise; others +10 % |
| Alternative | `ResultsComparer --base main.json --diff pr.json --threshold 10%` from dotnet/performance |
| Noise floor | the PR that adds the gate runs the baseline 3 times and records the spread in `bench.yml` |

- `github-action-benchmark` defaults to `alert-threshold: '200%'` — a doubled `Mean` before it alerts; the
  value is set explicitly. The action stores the time series only; the allocation gate is a script over
  the JSON `Memory` section.

HARD RULE: the gate compares against a baseline produced on the same runner label; a number from another
machine, a laptop or a shared `ubuntu-latest` runner is informational and never passes or fails the gate.

## 6. Load tests

| Need | Tool | Location |
|---|---|---|
| HTTP/gRPC/WebSocket black-box | k6 (Go binary, JS scripts, AGPL-3.0 — a tool, outside the package graph) | `tests/load/k6/<scenario>.js` |
| In-process or custom protocol | NBomber 6.6 (.NET, commercial tiers) | `benchmarks/{{ROOT_NAMESPACE}}.Load/` (Exe; a `*Tests` name under `tests/` would join `dotnet test`) |
| gRPC capacity check | ghz (`-O json`) | CI step, p99 parsed from JSON |

- Gates: k6 `thresholds` (non-zero exit on breach); NBomber scenario thresholds inside the test runner; ghz
  p99 against the budget. NBomber's licence tier is checked before it runs in CI.
- Every script declares `stages` and `thresholds`; a script without thresholds cannot fail and is a defect.
- Load runs target a Release build with the production `runtimeconfig` and GC mode, deployed to a
  non-production environment; never a Debug build, never production.
- A run summary (p50/p95/p99, error rate, throughput) is a workflow artifact; p99 more than 10 % above the
  previous nightly opens an issue automatically.
<!-- IF:dotnet.profile=service -->
- Service defaults: `http_req_duration: ['p(95)<200', 'p(99)<500']`, `http_req_failed: ['rate<0.001']`,
  `abortOnFail: true`, `delayAbortEval: '1m'`; a smoke stage (1 VU, 30 s) runs on every PR that touches an
  endpoint; the full stage profile runs nightly.
<!-- /IF -->
<!-- IF:dotnet.profile=engine -->
- Engine soak: nightly ≥ 8 h at the sustained event rate, stages 5 min ramp → 8 h plateau → 5 min
  ramp-down; gates: p99 within the `{{LATENCY_BUDGET_US}}` budget, error `rate<0.001`, working set growth
  ≤ 5 % between hour 1 and hour 8, Gen2 collection rate flat within ± 10 %, thread count flat.
<!-- /IF -->

HARD RULE: a load-test script without `thresholds` is a defect; a threshold breach fails the workflow.

## Anti-patterns

- `dotnet run --project benchmarks/...` without `-c Release`; `JitOptimizationsValidator.DontFailOnError`.
- `[Benchmark] public void Parse() { var r = decimal.Parse(_s); }` — result discarded; return it.
- A benchmark class without `[MemoryDiagnoser]`; a class with no `Baseline = true` sibling.
- `[Fact]` + `Stopwatch` + `elapsed.Should().BeLessThan(...)` — a timing assertion in a unit test.
- `--job dry` or `--job short` in `bench.yml`; `runs-on: ubuntu-latest` for the gate job.
- `alert-threshold: '200%'` (the action default) or a gate without `fail-on-alert: true`.
- `new Random()` in `[GlobalSetup]` without a seed; `Thread.Sleep(`/`Task.Delay(` inside a benchmark body.
- `PackageReference Include="BenchmarkDotNet"` in `src/` or `tests/`; a k6 script without `thresholds`.

## Sources

- BenchmarkDotNet good practices — https://benchmarkdotnet.org/articles/guides/good-practices.html
- BenchmarkDotNet diagnosers — https://benchmarkdotnet.org/articles/configs/diagnosers.html
- BenchmarkDotNet console arguments — https://benchmarkdotnet.org/articles/guides/console-args.html
- BenchmarkDotNet engine defaults (EngineResolver.cs) —
  https://github.com/dotnet/BenchmarkDotNet/blob/master/src/BenchmarkDotNet/Engines/EngineResolver.cs
- BenchmarkDotNet on NuGet (0.15.8) — https://www.nuget.org/packages/BenchmarkDotNet
- github-action-benchmark — https://github.com/benchmark-action/github-action-benchmark
- dotnet/performance ResultsComparer —
  https://github.com/dotnet/performance/blob/main/src/tools/ResultsComparer/README.md
- S. Toub, Performance improvements in .NET 10 —
  https://devblogs.microsoft.com/dotnet/performance-improvements-in-net-10/
- k6 thresholds — https://grafana.com/docs/k6/latest/using-k6/thresholds/
- k6 soak testing — https://grafana.com/docs/k6/latest/testing-guides/test-types/soak-testing/
- NBomber — https://nbomber.com/docs/getting-started/overview/
- ghz — https://github.com/bojand/ghz

See also: [quality/testing.md](quality/testing.md) ·
[quality/testing-integration.md](quality/testing-integration.md) ·
[build/ci-pipeline.md](build/ci-pipeline.md) · [development/ai-rules.md](development/ai-rules.md) ·
[development/feature-checklist.md](development/feature-checklist.md)
