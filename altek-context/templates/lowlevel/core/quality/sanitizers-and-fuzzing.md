# Sanitizers and Fuzzing

The sanitizer lanes every change passes and the fuzzing every parser gets: flags, runtime options,
exclusions, cadence, targets, engines, corpus and budgets. NOT here: the flag-tier catalog and the
production UB-trap build ([build/warnings-and-hardening.md](build/warnings-and-hardening.md)), unit and
property tests ([quality/testing.md](quality/testing.md)), job wiring
([quality/ci-pipeline.md](quality/ci-pipeline.md)).

## 1. Sanitizer lanes

| Lane (preset) | Finds | Flags on top of `-O1 -g -fno-omit-frame-pointer` | Cost | Cadence |
|---|---|---|---|---|
| `asan-ubsan` | out-of-bounds, use-after-free/-return/-scope, double free, leaks (LSan), undefined behaviour | `-fsanitize=address,undefined -fno-sanitize-recover=all`; Clang adds `-fsanitize=integer,nullability` (checks `undefined` leaves out) | ~2× CPU, high memory | every PR, required |
| `tsan` | data races, lock-order inversions | `-fsanitize=thread` | 5–15× CPU, 5–10× memory | every PR, required |
| `msan` | reads of uninitialized memory | `-fsanitize=memory -stdlib=libc++`; libc++ and every dependency MSan-built | ~3× CPU, 2–3× memory | nightly, required; optional on PR |
| `hwasan` | ASan bug classes on AArch64, 1/256 miss probability | `-fsanitize=hwaddress` | 10–35 % memory | staging builds; never the only lane |

- Every lane builds the production sources and runs every `unit`, `integration` and `property` test;
  `tsan` also runs the `stress` tests ([quality/testing.md](quality/testing.md)).
- Lanes build with Clang — the `integer` and `nullability` groups, MSan and libFuzzer exist only there; a
  GCC `asan-ubsan` job may run in addition, never instead.
- `-fsanitize=integer` also reports well-defined unsigned wraparound: a function that relies on it (hash,
  CRC, sequence arithmetic) carries `APP_MODULAR` from `<app/common/compiler.h>` and a one-line reason
  ([standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md)).
- Runtime options live in each lane's test preset `environment` in `CMakePresets.json`, so a local run
  reproduces CI exactly; suppression paths are absolute — CTest runs tests inside the build tree:

| Variable | Value |
|---|---|
| `ASAN_OPTIONS` | `detect_leaks=1:detect_stack_use_after_return=1:check_initialization_order=1:strict_string_checks=1:halt_on_error=1` |
| `UBSAN_OPTIONS` | `print_stacktrace=1:halt_on_error=1` |
| `TSAN_OPTIONS` | `halt_on_error=1:second_deadlock_stack=1:suppressions=${sourceDir}/tools/sanitizers/tsan.supp` |
| `LSAN_OPTIONS` | `suppressions=${sourceDir}/tools/sanitizers/lsan.supp` |

HARD RULE: every PR passes `asan-ubsan` and `tsan` as required checks; one sanitizer report fails the lane —
no retry, no `-fsanitize-recover`, no `halt_on_error=0`, no suppression of first-party code.

## 2. Exclusions and lane hygiene

HARD RULE: one of ASan, TSan, MSan and HWASan per binary — never combined; UBSan rides in the ASan lane.

- MSan results count only when every linked library, the C++ standard library included, is MSan-built; the
  `msan` image builds them so, and a dependency it cannot build is an ADR-recorded gap, never a half lane.
- The `msan` preset never sets `-ftrivial-auto-var-init`: the flag hides the uninitialized reads MSan
  exists to find.
- TUs under the hot-path flag exemption of [build/warnings-and-hardening.md](build/warnings-and-hardening.md)
  (auto-var-init or UB-defining flags dropped) stay UBSan- and MSan-clean instead; no MSan gap covers them.
- Sanitizer presets never define `_FORTIFY_SOURCE`; that exclusion is owned by
  [build/warnings-and-hardening.md](build/warnings-and-hardening.md).
- Suppression files list third-party frames only; each entry names the library, the upstream issue URL
  and a review date ≤ 180 days out. First-party findings are fixed.
- Firmware and device code run every lane as a host build of the same sources with the host-twin adapters
  of [architecture/architecture.md](architecture/architecture.md); `tsan` needs a 64-bit host. HIL and
  on-target runs never replace a lane.

HARD RULE: sanitizer and fuzz builds are test artifacts — never installed, packaged or deployed; production
UB trapping is tier T3 of [build/warnings-and-hardening.md](build/warnings-and-hardening.md).

## 3. What gets fuzzed

HARD RULE: every function that parses bytes from outside the process — socket, serial or radio link, file,
flash record, IPC ring, update image, configuration — is reachable from a fuzz target that passed the
`fuzz-pr` lane (§5) before the parser's first merge.

| Input surface | The target exercises |
|---|---|
| wire codec | `decode` of arbitrary bytes; property: `decode(encode(m)) == m` for every decoded `m` |
| configuration and reference-data loaders | parse and validate one whole file; a rejected file leaves no partial state |
| persisted records (journal, settings, crash dumps) | the record reader, torn tail included; no record ends past the input |
<!-- IF:lowlevel.profile=embedded -->
| device inputs ([security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md)) | MQTT, CoAP and LwM2M payloads; BLE and Matter TLVs; Modbus and CAN frames; OTA manifest and image header |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| venue inputs ([standards/protocols-and-sessions.md](standards/protocols-and-sessions.md)) | `{{FEED_PROTOCOL}}` decoder, `{{ORDER_PROTOCOL}}` session and codec, drop-copy reader, journal replay input |
<!-- /IF -->

- One target per parser entry point: `tests/fuzz/<parser>_fuzz.c` or `.cc`, CMake target `<parser>_fuzz`,
  seeds in `tests/fuzz/corpus/<parser>/`, reproducers in `tests/fuzz/regressions/<parser>/`.
- The target calls the production entry point built from the production sources — never a copy.
- Deterministic and in-memory: no clock, no `rand`, no file or socket I/O, no state carried between
  inputs; bad input yields an error value — only a violated property traps.
- `-max_len` = the protocol's maximum message size; the seed corpus holds one valid sample of every
  message type the parser accepts.

<!-- IF:lowlevel.language=c -->
```c
/* tests/fuzz/frame_decode_fuzz.c — one entry point for libFuzzer, AFL++ and ClusterFuzzLite */
#include <app/codec/frame.h>
#include <stddef.h>
#include <stdint.h>

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    frame_t frame;
    if (frame_decode(data, size, &frame) == FRAME_OK && frame.payload_len > size) {
        __builtin_trap();                 /* property violated: reported as a crash */
    }
    return 0;                             /* an error return is expected; only crashes are findings */
}
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// tests/fuzz/frame_codec_fuzz.cc — FuzzTest: unit mode in every test run, fuzzing mode in the fuzz lanes
#include <app/codec/frame.hpp>
#include <fuzztest/fuzztest.h>
#include <gtest/gtest.h>

#include <cstdint>
#include <vector>

void DecodeRoundTrips(const std::vector<std::uint8_t>& bytes)
{
    const auto frame = app::codec::decode(bytes);    // app::expected<Frame, app::ErrorCode>
    if (!frame) { return; }                          // bad input: an error value, not a finding
    EXPECT_EQ(app::codec::decode(app::codec::encode(*frame)), frame);
}
FUZZ_TEST(FrameCodecFuzz, DecodeRoundTrips)
    .WithDomains(fuzztest::Arbitrary<std::vector<std::uint8_t>>().WithMaxSize(4096));
```
<!-- /IF -->

| Situation | Engine | Build and run |
|---|---|---|
| new C++ code | FuzzTest (rolling tags; 2026-06-29) | unit mode inside the test run; fuzzing mode `-DFUZZTEST_FUZZING_MODE=on`, `--fuzz=<Suite>.<Test> --fuzz_for=<duration>` |
| C code; OSS-Fuzz and ClusterFuzzLite compatibility | libFuzzer, `LLVMFuzzerTestOneInput` | `-fsanitize=fuzzer,address,undefined`; C++ targets structure input with `FuzzedDataProvider` |
| code built only by GCC, or maximum throughput | AFL++ 4.31c on the same entry point | `afl-clang-lto` (`afl-gcc-fast` for GCC-only code), CMPLOG, persistent mode (2–20× faster) |
| orchestration | ClusterFuzzLite | code-change mode on PRs, batch mode nightly, corpus pruning daily |

## 4. Corpus and crashes

- Seeds and reproducers are committed; the nightly-grown corpus lives in CI storage and is minimized daily
  with `-merge=1` (or `afl-cmin`); only `-merge=1` output is ever copied into the seed directory.
- Progress is coverage read with `llvm-cov` or `afl-showmap -C` — never corpus size.
- A crash is minimized with `-minimize_crash=1`, stored as `tests/fuzz/regressions/<parser>/<issue-id>`
  and replayed by every `fuzz-pr` run from then on.

HARD RULE: the PR that fixes a fuzz crash commits the minimized reproducer and a unit regression test
([quality/testing.md](quality/testing.md)); a reproducer never leaves the corpus.

## 5. Budgets

| Lane | Trigger | Budget per target | Pass |
|---|---|---|---|
| `fuzz-pr` | every PR | replay seeds and reproducers (`-runs=0`), then fuzz ≥ 10 min (`-max_total_time=600`, FuzzTest `--fuzz_for=10m`) or ≥ 1000 executions, whichever is longer | 0 crashes, 0 timeouts, 0 out-of-memory |
| `fuzz-nightly` | nightly | ≥ 4 h (`-max_total_time=14400`, `--fuzz_for=4h`), targets in parallel, one sanitizer build per instance | no new crash; coverage delta logged |
| `fuzz-release` | release candidate | ≥ 24 h per parser, the last 24 h without a new path | 0 open fuzz crashes; recorded in the release checklist |

- libFuzzer limits stay at their defaults: `-timeout=1200` (seconds per input), `-rss_limit_mb=2048`.
- An open crash from any lane blocks the next release tag until its fix merges.

## Anti-patterns

- `-fsanitize=address,thread`, `-fsanitize=thread,memory` — one memory or thread sanitizer per lane (§2).
- `-fsanitize-recover`, `halt_on_error=0`, `detect_leaks=0` in a preset or CI file — halt on the first
  report.
- `-fsanitize=` in a release, install or package preset — sanitizer and fuzz builds are test-only.
- `race:` or `leak:` suppression lines naming first-party code — fix the code.
- `no_sanitize("address")`, `no_sanitize("thread")` — never; only `APP_MODULAR` exists.
- `-ftrivial-auto-var-init` in the `msan` preset; `-D_FORTIFY_SOURCE` in any sanitizer preset.
- `fopen(`, `socket(`, `time(`, `rand(`, `exit(` inside a fuzz target — in-memory and deterministic only.
- `-max_total_time` below 600 in `fuzz-pr`; `-rss_limit_mb=0` or `-timeout=0` anywhere.
- A parser merged without `tests/fuzz/<parser>_fuzz.*` — add the target first (§3).
- "The corpus grew to N files" offered as fuzzing evidence — report coverage.

## Sources

- Clang AddressSanitizer — https://clang.llvm.org/docs/AddressSanitizer.html · UndefinedBehaviorSanitizer — https://clang.llvm.org/docs/UndefinedBehaviorSanitizer.html
- Clang ThreadSanitizer — https://clang.llvm.org/docs/ThreadSanitizer.html · MemorySanitizer — https://clang.llvm.org/docs/MemorySanitizer.html
- Clang, Hardware-assisted AddressSanitizer design — https://clang.llvm.org/docs/HardwareAssistedAddressSanitizerDesign.html
- OpenSSF, Compiler Options Hardening Guide (2026-08-20) — https://best.openssf.org/Compiler-Hardening-Guides/Compiler-Options-Hardening-Guide-for-C-and-C++.html
- LLVM libFuzzer — https://llvm.org/docs/LibFuzzer.html
- Google FuzzTest — https://github.com/google/fuzztest · CMake quickstart — https://github.com/google/fuzztest/blob/main/doc/quickstart-cmake.md
- AFL++, Fuzzing in Depth — https://aflplus.plus/docs/fuzzing_in_depth/
- OSS-Fuzz — https://google.github.io/oss-fuzz/ · ClusterFuzzLite — https://google.github.io/clusterfuzzlite/running-clusterfuzzlite/
- google/benchmark sanitizer workflow — https://github.com/google/benchmark/blob/main/.github/workflows/sanitizer.yml

See also: [quality/testing.md](quality/testing.md) · [quality/ci-pipeline.md](quality/ci-pipeline.md) ·
[build/warnings-and-hardening.md](build/warnings-and-hardening.md) ·
[standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md) ·
[standards/buffers-and-strings.md](standards/buffers-and-strings.md) ·
[examples/ci-github-actions-matrix.md](examples/ci-github-actions-matrix.md)
