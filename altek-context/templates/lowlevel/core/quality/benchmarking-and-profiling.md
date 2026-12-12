# Benchmarking and Profiling

How performance is measured, reported and gated: the evidence rule, microbenchmarks, latency
distributions, the profiling toolkit and the CI regression gate. NOT here: compiler flags
([build/optimization-flags.md](build/optimization-flags.md)), clock sources
([standards/time-and-clocks.md](standards/time-and-clocks.md)), the profile's budgets (§6).

## 1. Evidence rule

HARD RULE: a change made for performance merges only with before/after numbers for the same benchmark,
host and preset in its PR — the `compare.py` table (§5) plus, on a hot path, the profile's system-level
measurement (§6).

- The numbers name the commit pair, benchmark, preset, compiler and version, CPU model, `uname -r`,
  `/proc/cmdline`, scaling governor and SMT state.
- A profile (flame graph, counter delta) locates a cost; only a benchmark or a system measurement closes
  a performance ticket.
- A compiler, flag, allocator or standard-library upgrade is a performance change: rerun the benchmark
  suite and attach the comparison.

HARD RULE: performance evidence comes from release-flag builds on a pinned, dedicated host; Debug,
sanitizer and coverage builds never produce a performance number, and results from different hosts,
kernel command lines or BIOS settings are never compared.

## 2. Microbenchmarks

| Tool | Use | Pin |
|---|---|---|
| google/benchmark | every CI-tracked benchmark; `compare.py` | 1.9.5 (2026-01-21) |
| nanobench | quick component checks: ns/op, instructions/op, cycles/op, IPC, branch-miss % | release tag |
| llvm-mca | static throughput estimate of one loop, confirmed on hardware (§4) | LLVM of the pinned toolchain |

- Setup stays outside the timed loop; every result goes through `benchmark::DoNotOptimize`, and
  `benchmark::ClobberMemory()` follows the stores a benchmark measures.
- Every hot-path benchmark has a warm and a cold-cache variant (working set evicted between iterations):
  a production hot path runs ~0.01 % of the time, so its caches start cold.
- Parameters span production sizes (`->Arg()`, `->Range()`); throughput is reported with
  `state.SetItemsProcessed()` or `state.SetBytesProcessed()`.
- C modules are measured from a C++ google/benchmark harness that calls the C API; host numbers for MCU
  code measure algorithmic cost only.
- One isolated core, `performance` governor; a run that prints google/benchmark's "CPU scaling is
  enabled" warning is discarded.

```cpp
// tests/bench/codec/frame_codec_bench.cpp — the shape of every CI-tracked benchmark
static void BM_FrameDecode(benchmark::State& state)
{
    const auto frames = make_frames(4096, state.range(0));  // setup: outside the timed loop
    std::size_t i = 0;
    for (auto _ : state) {
        auto frame = app::codec::decode(frames[i++ & 4095]); // power-of-two index, no modulo
        benchmark::DoNotOptimize(frame);
    }
    state.SetItemsProcessed(state.iterations());
}
BENCHMARK(BM_FrameDecode)->Arg(64)->Arg(1024);              // payload bytes: typical and maximum
```

```sh
taskset -c "$BENCH_CORE" ./frame_codec_bench --benchmark_repetitions=10 \
  --benchmark_min_warmup_time=0.5 --benchmark_min_time=0.5s --benchmark_enable_random_interleaving=true \
  --benchmark_display_aggregates_only=true --benchmark_out=head.json --benchmark_out_format=json
```

## 3. Latency distributions

HARD RULE: latency is a distribution — p50, p90, p99, p99.9 and max from an HdrHistogram, quoted with its
sample count; a mean, a mean ± σ or a single run is never a latency result.

- HdrHistogram_c 0.11.10 (2026-06-29): `hdr_init(1, 3600000000, 3, &h)` — 1 ns to 3.6 s at 3 significant
  figures; values are integer nanoseconds.
- A closed-loop (synchronous) load generator records with `hdr_record_corrected_value(h, v, interval_ns)`
  to correct coordinated omission.
- Histograms from threads, runs and hosts are merged with `hdr_add`; percentiles are never averaged.

## 4. Profiling toolkit (Linux)

| Question | Tool | Rule |
|---|---|---|
| where CPU time goes | `perf record -F 99 -g`, `perf report` | on a frame-pointer build ([build/optimization-flags.md](build/optimization-flags.md)) |
| counter deltas of a change | `perf stat -r 10 -e cycles,instructions,branch-misses,L1-dcache-load-misses,dTLB-load-misses` | before and after on one host; `perf stat --topdown -a -I 1000` names the bottleneck class |
| false sharing | `perf c2c record -F 60000 -a --all-user`, then `perf c2c report -NN -c pid,iaddr --stdio` | any HITM on a hot cache line is a defect ([standards/data-layout-and-cache.md](standards/data-layout-and-cache.md)) |
| blocking and scheduling | `perf sched latency`, off-CPU flame graphs | — |
| syscalls of a live process | `perf trace` | never `strace` on a latency-critical process |
| loop micro-architecture | llvm-mca, then uarch-bench or VTune Profiler 2026 (Microarchitecture Exploration, Memory Access) | a static estimate is confirmed on hardware |
| instruction latency and throughput | Agner Fog instruction tables | — |
| OS jitter on an isolated core | `hiccups` (5 s, threshold 8× the minimum delta) | record p99, p99.9 and max per core |

## 5. CI regression gate

| Item | Rule |
|---|---|
| Runner | dedicated, pinned host; shared CI runners never produce gating numbers |
| Pairing | merge-base and head: same preset, same job, same runner |
| Run | the §2 flags: 10 repetitions, random interleaving, JSON output |
| Test | `compare.py benchmarks base.json head.json --alpha 0.05`: Mann–Whitney U, needs ≥ 9 repetitions |
| Fail | any benchmark > 5 % slower with p < 0.05 |
| History | head results of every merge to the main branch are archived for trend tracking |

HARD RULE: the bench lane fails a PR when any benchmark regresses by more than 5 % at p < 0.05.

<!-- IF:lowlevel.profile=trading -->
## 6. Trading hand-off

- The tick-to-trade budget, its wire-to-wire measurement points, the per-order latency record and the
  budget regression threshold:
  [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md). Component
  benchmarks gate PRs; the acceptance number is the wire-to-wire measurement defined there.
- Hot-path constructs measured here: [standards/hot-path-discipline.md](standards/hot-path-discipline.md);
  preparing the host for measurement: [operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md).
<!-- /IF -->
<!-- IF:lowlevel.profile=embedded -->
## 6. Embedded hand-off

- On-target cycle counts (DWT `CYCCNT`), WCET and jitter limits:
  [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md); a host benchmark never
  replaces an on-target measurement.
- Trace capture (SystemView, Tracealyzer):
  [standards/logging-and-tracing.md](standards/logging-and-tracing.md).
<!-- /IF -->

## Anti-patterns

- A `for (auto _ : state)` body whose result is neither used nor passed to `DoNotOptimize` — the
  compiler deletes it.
- Allocation, file reads or fixture building inside the timed loop — move them to setup.
- `CMAKE_BUILD_TYPE=Debug`, `-O0`, `-fsanitize=` or `--coverage` in the bench preset.
- `--benchmark_repetitions` below 9 in the gate job; `--benchmark_report_aggregates_only=true` there (the
  U test needs every repetition).
- A bench log containing "CPU scaling is enabled" accepted as a result.
- `std::chrono::system_clock`, `CLOCK_REALTIME` or `clock()` timing a duration — use the monotonic clock.
- A mean-only latency figure; averaged p99 values — merge the histograms.
- Laptop or shared-runner numbers quoted as evidence; `strace -p` on a latency-critical process.
- An optimization PR with a flame graph but no before/after benchmark.

## Sources

- google/benchmark user guide — https://github.com/google/benchmark/blob/main/docs/user_guide.md
- google/benchmark tools (`compare.py`) — https://github.com/google/benchmark/blob/main/docs/tools.md · releases — https://github.com/google/benchmark/releases
- nanobench — https://github.com/martinus/nanobench · HdrHistogram_c — https://github.com/HdrHistogram/HdrHistogram_c
- perf-stat(1) — https://man7.org/linux/man-pages/man1/perf-stat.1.html · perf-c2c(1) — https://man7.org/linux/man-pages/man1/perf-c2c.1.html
- J. Mario, C2C false-sharing detection in Linux perf — https://joemario.github.io/blog/2016/09/01/c2c-blog/
- B. Gregg, Linux perf examples — https://www.brendangregg.com/perf.html · Off-CPU flame graphs — https://www.brendangregg.com/FlameGraphs/offcpuflamegraphs.html
- Abseil performance tip #99 (llvm-mca) — https://abseil.io/fast/99 · Agner Fog, optimization resources — https://www.agner.org/optimize/
- Intel VTune Profiler — https://www.intel.com/content/www/us/en/developer/tools/oneapi/vtune-profiler.html
- rigtorp/hiccups — https://github.com/rigtorp/hiccups
- Bencher, continuous benchmarking — https://bencher.dev/docs/explanation/continuous-benchmarking/
- C. Cook, When a Microsecond Is an Eternity (CppCon 2017) — https://www.youtube.com/watch?v=NH1Tta7purM

See also: [build/optimization-flags.md](build/optimization-flags.md) ·
[standards/time-and-clocks.md](standards/time-and-clocks.md) ·
[standards/data-layout-and-cache.md](standards/data-layout-and-cache.md) ·
[quality/testing.md](quality/testing.md) · [quality/ci-pipeline.md](quality/ci-pipeline.md) ·
[examples/spsc-ring-buffer.md](examples/spsc-ring-buffer.md)
