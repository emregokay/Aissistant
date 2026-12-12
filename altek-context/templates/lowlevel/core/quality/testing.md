# Testing

The unit-testing contract: framework, test kinds and names, test doubles, property and mutation tests,
hermeticity and coverage gates. NOT here: sanitizer lanes and fuzzing
([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)), job wiring
([quality/ci-pipeline.md](quality/ci-pipeline.md)), performance
([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)).

## 1. Framework

Chosen for this repo: **{{TEST_FRAMEWORK}}** — a `mixed` repo names one C and one C++ framework.

| Language · need | Framework (pinned version, release date) | Why |
|---|---|---|
| C++, default | GoogleTest + gMock 1.18.0 (2026-08-10; needs C++17) | mocks, `gtest_discover_tests`, widest tooling |
| C++ header-only or compile-time-sensitive library | doctest 2.5.3 (2026-07-06) or Catch2 3.16.0 (2026-08-25) | compile cost: doctest < Catch2 < GoogleTest |
| C on MCUs, mocks generated from headers | Unity 2.7.0 + CMock 2.7.0 (2026-07-16) via Ceedling 1.1.9 (2026-09-20; Ruby ≥ 3.0) | header-driven mocks, no heap |
| C where Ruby is not allowed in the toolchain | cmocka 2.0.1 (2025-12-19) | standard C only; TAP 14 and xUnit XML output |
| C fakes under any runner | FFF 1.1 (2020; stable, low activity) | one header |
| property tests (§4) | FuzzTest (rolling tags; 2026-06-29) on Clang · RapidCheck (no tags: pin a commit) on GCC and MSVC | generated inputs with shrinking |
| mutation (§4) | mull 0.34.1 (2026-09-13; Clang, LLVM IR, SARIF output) | measures whether the tests notice a changed program |

- Pin one release (`v1.18.0`) through the repository's channel — an exact package version, or that release's
  commit SHA or hashed archive in FetchContent — never a branch ([build/dependencies.md](build/dependencies.md)).
- CTest registration and per-test timeouts: [build/cmake.md](build/cmake.md); test file placement:
  [architecture/project-structure.md](architecture/project-structure.md).

HARD RULE: one unit-test framework per language, pinned to one release; a second one needs an ADR
([development/documentation.md](development/documentation.md)).

## 2. Kinds and names

| Kind (CTest label) | Scope | May touch |
|---|---|---|
| `unit` · `property` | one module with doubles at its ports · invariants over generated inputs (§4) | process memory only |
| `integration` | several modules with real host adapters | loopback sockets, a per-test `mkdtemp` directory, emulators |
| `stress` | ≥ 2 threads on one concurrent structure; run by the `tsan` lane | process memory only |

| Framework | File | Test name |
|---|---|---|
| GoogleTest | `<unit>_test.cpp` | `TEST(<Unit>Test, <Behavior>When<Condition>)`; no `_` anywhere — underscores can collide in generated class names |
| Catch2 / doctest | `<unit>_test.cpp` | `TEST_CASE("<unit>: <behavior> when <condition>", "[unit][<lib>]")` |
| Unity (Ceedling) / cmocka | `test_<unit>.c` — Ceedling discovers the prefix | Unity: `void test_<unit>_<behavior>_when_<condition>(void)`; cmocka: the same name as `static void …(void **state)` |

- Every function declared in a public header has ≥ 1 unit test.
- A regression test carries the issue id: `Regression<IssueId>` (GoogleTest), tag `[regression][#<id>]`
  (Catch2, doctest), `_regression_<id>` suffix (C).
- One behaviour per test; `EXPECT_EQ(a, b)`, never `EXPECT_TRUE(a == b)`; `ASSERT_*` only where the test
  would otherwise dereference a failed result.

HARD RULE: every bug fix lands with a regression test that fails on the parent commit.

## 3. Test doubles

| Double | Use when | C | C++ |
|---|---|---|---|
| fake: the port's host twin | the test needs working behaviour — `fake_clock`, `mem_storage`, `paper_gateway` | adapter library linked by the test | adapter object passed to the constructor or as template argument |
| stub | one canned value or error | FFF `FAKE_VALUE_FUNC` wired into an ops table | small class implementing the port |
| mock | the interaction is the behaviour: one cancel sent, no write after an error | CMock generated from the port header, or an FFF fake's call history | gMock `MOCK_METHOD` on the abstract port |

- Prefer real code, then a fake, then a stub, then a mock; state is asserted through fakes, mocks assert
  interactions only.
- Fakes are the ports' existing host twins ([architecture/architecture.md](architecture/architecture.md));
  tests reuse them — never a per-file re-implementation.
- Seam mechanics: [standards/modular-design-c.md](standards/modular-design-c.md) ·
  [standards/modular-design-cpp.md](standards/modular-design-cpp.md).
- Time enters through the clock port; tests advance a fake clock
  ([standards/time-and-clocks.md](standards/time-and-clocks.md)).

HARD RULE: production code carries no test hooks — no `#ifdef TEST`, `#define private public` or
`friend class …Test`; tests reach behaviour through public APIs, ports and link seams.

<!-- IF:lowlevel.language=c -->
```c
/* libs/sampler/tests/test_sampler.c — Unity + FFF (unity.h, fff.h, fake_clock.h, sampler.h included) */
DEFINE_FFF_GLOBALS;
FAKE_VOID_FUNC(sink_publish, void*, const frame_t*);            /* FFF fake; call history = the check */
static const sink_ops_t k_sink_stub = { .publish = sink_publish };
void setUp(void) { RESET_FAKE(sink_publish); fake_clock_set_ns(0u); }

void test_sampler_emits_one_frame_when_period_elapses(void)
{
    sampler_t* s = NULL; /* status + out-parameter: standards/modular-design-c.md */
    TEST_ASSERT_EQUAL_INT(SAMPLER_OK, sampler_create(&(sampler_config_t){ .period_ns = 1000000u },
                                                     fake_clock_port(), (sink_port_t){ &k_sink_stub, NULL }, &s));
    fake_clock_advance_ns(1000000u);
    sampler_poll(s);
    TEST_ASSERT_EQUAL_UINT(1u, sink_publish_fake.call_count);
}
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/sampler/tests/sampler_test.cpp — GoogleTest: host-twin clock for state, gMock only for the interaction
struct MockSink : app::ports::Sink { MOCK_METHOD(void, publish, (const app::ports::Frame& frame), (override)); };

TEST(SamplerTest, EmitsOneFrameWhenPeriodElapses)
{
    app::fake_clock::FakeClock clock;
    MockSink sink;
    auto sampler = app::sampler::Sampler::create(clock, sink, {.period_ns = 1'000'000});
    ASSERT_TRUE(sampler.has_value());
    EXPECT_CALL(sink, publish(testing::_)).Times(1);
    clock.advance_ns(1'000'000);
    sampler->poll();
}
```
<!-- /IF -->

## 4. Property and mutation tests

- Property tests are required for codecs and serializers (`decode(encode(x)) == x`), parsers (no crash;
  output lengths and counts ≤ input size and declared maxima), fixed-point and checked arithmetic (algebraic
  laws hold wherever no overflow is reported) and state machines, containers and rings (every generated
  operation sequence keeps the invariants; size ≤ capacity).
- C++: FuzzTest `FUZZ_TEST(…).WithDomains(…)` on Clang, RapidCheck `RC_GTEST_PROP` on GCC and MSVC. C: the
  property is asserted inside the module's fuzz target
  ([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)).
- Budget: ≥ 1000 generated cases per property on every test run and ≥ 60 s per property in fuzzing mode
  nightly; a property over untrusted bytes is a fuzz target and takes the fuzz budgets instead.
- mull runs weekly on the Clang build of every library and publishes SARIF. Where a §6 row names a
  mutation gate, the weekly run fails below it, and each surviving mutant is killed by a new test or listed
  in `docs/testing/equivalent-mutants.md` with a one-line reason.

## 5. Hermeticity and flakiness

HARD RULE: `unit`, `property` and `stress` tests are hermetic — no network, no wall clock, no `sleep`, no
shared filesystem path and no dependence on test order.

- Generated and random inputs come from a seeded generator that prints its seed on failure.
- A test that passes and fails on one commit is labelled `flaky`, leaves the required set and is fixed or
  deleted within 2 sprints; a nightly `ctest --repeat until-fail:3` run hunts new flakes.

## 6. Coverage gates

| Scope | Line | Branch | Also |
|---|---|---|---|
| every library (default) | ≥ 80 % | ≥ 70 % | a PR never lowers repo line or branch coverage |
<!-- IF:lowlevel.profile=embedded -->
| safety-relevant modules listed in [PROJECT_MAP.md](PROJECT_MAP.md) | ≥ 90 % | ≥ 80 % | — |
| modules under a functional-safety level ([standards/safety-standards-map.md](standards/safety-standards-map.md) §7) | 100 % where the level marks statement coverage HR, ++ or required | 100 % where it so marks branch coverage | MC/DC at 100 % where so marked; unmarked metrics keep the row above; each uncovered item justified in `docs/safety/coverage-justifications.md` |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| order path: OMS and risk ([domain/order-lifecycle.md](domain/order-lifecycle.md), [domain/pre-trade-risk.md](domain/pre-trade-risk.md)) | ≥ 90 % | ≥ 80 % | mutation score ≥ 60 % (§4) |
<!-- /IF -->

- Measured on the host `coverage` preset over first-party production code; `external/`, generated code
  and tests are excluded, and an exclusion marker (`GCOVR_EXCL_*`, `LCOV_EXCL_*`) carries a reason.
- GCC: gcovr 8.6 (2026-01-13), `gcovr --fail-under-line 80 --fail-under-branch 70 --cobertura cov.xml`
  (exit 2 = line, 4 = branch). Clang: `-fprofile-instr-generate -fcoverage-mapping`, `llvm-cov report`.
- MC/DC where a level asks for it: Clang `-fcoverage-mcdc` + `llvm-cov show --show-mcdc` (detail for
  decisions of ≤ 6 conditions — split larger ones); GCC `-fcondition-coverage` + `gcov --conditions`.
- Complexity and function-size limits: [standards/coding-style.md](standards/coding-style.md).

HARD RULE: the coverage job fails when a scope misses its gate or a PR lowers repo line or branch coverage.

<!-- IF:lowlevel.profile=embedded -->
Host tests with HAL fakes, emulation (Renode, QEMU, `native_sim`), Twister and HIL rigs:
[quality/testing-and-hil.md](quality/testing-and-hil.md); the §6 gates are measured on the host build.
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
Replay from the journal, the exchange simulator and paper-versus-live parity tests:
[standards/simulation-and-replay.md](standards/simulation-and-replay.md).
<!-- /IF -->

## Anti-patterns

- `EXPECT_TRUE(a == b)` — `EXPECT_EQ(a, b)`; `TEST(Frame_Decoder, …)` or any `_` in a GoogleTest name.
- `sleep(`, `usleep(`, `std::this_thread::sleep_for(` under `libs/*/tests/` — advance the fake clock.
- `#ifdef TEST`, `#ifdef UNIT_TEST`, `#define private public`, `friend class .*Test` in production code.
- `#include` of another module's `.c` file in a test — link the module and its seams.
- `GIT_TAG main` or `GIT_TAG master` for a test framework — the release's 40-character commit SHA.
- `DISABLED_`, `TEST_IGNORE()`, `SKIP(` without an issue id — label `flaky` and link the issue.
- A gMock `MOCK_METHOD` that only returns canned values for a port with a host twin — use the fake.
- `GCOVR_EXCL_LINE` or `LCOV_EXCL_LINE` without a reason on the same line.
- A coverage figure from a sanitizer, benchmark or on-target build — use the host `coverage` preset.

## Sources

- GoogleTest releases — https://github.com/google/googletest/releases · Catch2 releases — https://github.com/catchorg/Catch2/releases · doctest releases — https://github.com/doctest/doctest/releases
- Ceedling — https://github.com/ThrowTheSwitch/Ceedling · Unity — https://github.com/ThrowTheSwitch/Unity · CMock — https://github.com/ThrowTheSwitch/CMock
- cmocka — https://cmocka.org/ · FFF — https://github.com/meekrosoft/fff · RapidCheck — https://github.com/emil-e/rapidcheck · Google FuzzTest — https://github.com/google/fuzztest
- mull releases — https://github.com/mull-project/mull/releases · gcovr manual — https://gcovr.com/en/stable/manpage.html · llvm-cov — https://llvm.org/docs/CommandGuide/llvm-cov.html
- Clang source-based code coverage (MC/DC) — https://clang.llvm.org/docs/SourceBasedCodeCoverage.html · ctest(1) — https://cmake.org/cmake/help/latest/manual/ctest.1.html
- GCC instrumentation options (`-fcondition-coverage`) — https://gcc.gnu.org/onlinedocs/gcc/Instrumentation-Options.html

See also: [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) ·
[quality/ci-pipeline.md](quality/ci-pipeline.md) ·
[architecture/architecture.md](architecture/architecture.md) ·
[standards/safety-standards-map.md](standards/safety-standards-map.md) ·
[examples/c-module-opaque-handle.md](examples/c-module-opaque-handle.md) ·
[examples/cpp-static-polymorphism-and-expected.md](examples/cpp-static-polymorphism-and-expected.md)
