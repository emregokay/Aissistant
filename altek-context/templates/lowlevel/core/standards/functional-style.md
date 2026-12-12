# Functional Style

How logic is written in C and C++: pure functions, effects gathered at the edge of each component, value
semantics, `const` by default, algorithms over raw loops and compile-time data. NOT here: which layer may
touch hardware, files or clocks ([architecture/architecture.md](architecture/architecture.md)), sharing
state between threads ([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)),
ownership ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)).

## 1. Scope

| Code | Rules that apply |
|---|---|
| Everything outside `src/hot/` | all of this doc |
| Translation units under `src/hot/` ([architecture/project-structure.md](architecture/project-structure.md)) | §2, §5 and the HARD RULEs of §3; SoA/DOD kernels may loop by hand and mutate their arrays in place — each such kernel carries one `// hot-loop: <benchmark>` comment naming its benchmark in `tests/bench/<component>/` |

<!-- IF:lowlevel.profile=trading -->
Everything else about hot-path code: [standards/hot-path-discipline.md](standards/hot-path-discipline.md).
<!-- /IF -->

## 2. Pure core, effects at the edge

A pure function's result depends only on its arguments, and running it changes nothing else (F.8). Effects
— port calls, I/O, syscalls, clock reads, randomness, logging, writes to state not passed in — belong to
edge functions: event handlers, adapters and the composition root.

HARD RULE: decision logic — validation, calculation, state transitions, encoding and decoding — is written
as pure functions; inputs that come from effects (port reads, time, random state, configuration) are
fetched by the caller and passed in as values.

- An edge function reads its inputs, calls pure functions, then applies their results; a state-machine
  step is `next = transition(state, event)`, and the edge stores `next` and performs the actions it lists.
- A pure C++ function is `[[nodiscard]]`, and `constexpr` when the pinned edition allows its body
  ([standards/language-editions.md](standards/language-editions.md)); a pure C function carries
  `APP_NODISCARD` ([standards/error-handling.md](standards/error-handling.md)).
- A public function that is not pure lists its effects in a Doxygen `@sideeffect` line — an `ALIASES`
  entry of the Doxyfile ([development/documentation.md](development/documentation.md)).
- Pure functions are tested table-driven with no test doubles; doubles replace ports only
  ([quality/testing.md](quality/testing.md)). Clock reads stay in clock adapters
  ([standards/time-and-clocks.md](standards/time-and-clocks.md)).
<!-- IF:lowlevel.profile=trading -->
- Deterministic replay rests on this split:
  [architecture/trading-architecture.md](architecture/trading-architecture.md).
<!-- /IF -->

<!-- IF:lowlevel.language=cpp -->
```cpp
enum class Level : std::uint8_t { ok, low, high };
struct Limits { std::int32_t min; std::int32_t max; };

[[nodiscard]] constexpr Level classify(std::int32_t value, Limits lim) noexcept {  // pure
  return value < lim.min ? Level::low : (value > lim.max ? Level::high : Level::ok);
}
static_assert(classify(-1, {0, 10}) == Level::low && classify(5, {0, 10}) == Level::ok);

/** @sideeffect reads the sensor and clock ports; may publish one alarm */
void Monitor::on_tick() {  // edge: effects in, pure call, effects out
  const std::int32_t value = sensor_.read();
  if (const Level level = classify(value, cfg_.limits); level != Level::ok) {
    sink_.publish(Alarm{level, value, clock_.mono_now()});
  }
}
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
/* Pure: inputs first, pointers to const, result returned; no globals, no I/O. */
APP_NODISCARD static inline mon_level_t mon_classify(int32_t value, const mon_limits_t* lim)
{
    return (value < lim->min) ? MON_LEVEL_LOW : ((value > lim->max) ? MON_LEVEL_HIGH : MON_LEVEL_OK);
}
```
<!-- /IF -->

## 3. Values, `const` and immutability

- In-parameters that are cheap to copy (≤ 2 × `sizeof(void*)`) pass by value, others by `const T&` or
  `const T*` (F.16).
- Results are return values (F.20): several results form a struct, a fallible result is `app::expected` or
  a status code ([standards/error-handling.md](standards/error-handling.md)); C writes outputs through
  pointer parameters placed after the inputs.
- Value types follow the rule of zero (C.20) and default their comparison:
  `bool operator==(const T&) const = default;` (C++20).
- Configuration is parsed and validated at boot into one value, then passed as `const Config&` or
  `const app_config_t*`; a change builds a new value that an edge swaps in — never an in-place write.
- A published message or event is immutable; moving values between threads (cold paths may swap
  `std::shared_ptr<const T>` snapshots, hot paths may not) follows
  [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md).
- `const_cast` or a C cast that drops `const` in order to write is forbidden; `mutable` members are
  synchronisation objects only.

HARD RULE: `const` by default — every local that is not reassigned, every member function that does not
mutate and every pointer or reference parameter that is not written through is `const` (Con.1–Con.4);
`misc-const-correctness` stays enabled ([quality/static-analysis.md](quality/static-analysis.md)).

HARD RULE: no mutable variable has external linkage and no function holds a mutable local `static`;
file-scope `static` state belongs to one module and is reached only through that module's functions
(I.2, CP.3; [standards/modular-design-c.md](standards/modular-design-c.md)).

<!-- IF:lowlevel.language=cpp -->
## 4. Algorithms and ranges

```cpp
const auto ids = devices | std::views::filter(&Device::online) | std::views::transform(&Device::id)
               | std::ranges::to<std::vector>();  // C++23; C++20: reserve() + std::ranges::copy
```

- Standard algorithms and `std::ranges` pipelines come before hand-written loops (ES.1, ES.2).
- Materialise with `std::ranges::to` in C++23 builds; C++20 builds call `reserve()` before
  `std::ranges::copy`/`transform` — `performance-inefficient-vector-operation` flags a `push_back` loop
  without `reserve`.
- A view never outlives its range: no function returns a view over a local or a temporary, and a view
  stored as a member names the owner of its range in a comment.
- `[&]` captures are for lambdas consumed on the spot, such as algorithm arguments (F.52).
- Expression templates exist only in a dedicated numeric library whose benchmark shows ≥ 20 % over eager
  evaluation.

HARD RULE: outside `src/hot/`, every raw `for`/`while` loop carries
`// raw-loop: perf|early-exit|index-pairing`, and `perf` names a benchmark
([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)).

HARD RULE: a lambda that outlives the full expression creating it — stored, returned, registered as a
callback or run on another thread — captures nothing by reference (F.53).
<!-- /IF -->

## 5. Compile-time data

- Constants and lookup tables are `constexpr` objects (C++) or `static const` objects (C); a computation is
  a function — a function-like macro that computes a value is forbidden (Power of 10, rule 8).
- Tables are computed at compile time by `constexpr`/`consteval` functions and checked by `static_assert`
  (entry count, ordering, value ranges).
- C++ namespace-scope objects and static data members are `constexpr` or `constinit` (C++20): no dynamic
  initialisation runs before `main()`.
- C tables use designated initialisers indexed by their enum plus a `_Static_assert` on the entry count;
  they land in `.rodata`, which is flash on MCU targets. C23 builds use `constexpr` objects and
  `static_assert`.

<!-- IF:lowlevel.language=cpp -->
```cpp
inline constexpr std::array<std::uint32_t, 4> kRetryDelayMs{10, 50, 250, 1000};
static_assert(std::ranges::is_sorted(kRetryDelayMs));
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
static const uint16_t k_timeout_ms[] = {
    [LINK_IDLE] = 0u, [LINK_CONNECTING] = 5000u, [LINK_ONLINE] = 30000u,
};
_Static_assert(sizeof k_timeout_ms / sizeof k_timeout_ms[0] == LINK_STATE_COUNT, "one entry per state");
```
<!-- /IF -->

## Anti-patterns

- `extern int g_`, a non-`const` namespace-scope variable, `static int count;` inside a function — state
  reached through its owning module.
- `rand(`, a log call or a port read inside a decision function — pass the value in; keep the effect at
  the edge.
- A raw `for (` without `// raw-loop:` outside `src/hot/` — an algorithm, or annotate the reason.
- `push_back(` in a loop with no `reserve(` — `reserve`, or `std::ranges::to`.
- `const_cast<` used to write — fix the ownership or the signature.
- `[&]` in a lambda handed to `std::thread`, stored in a member or returned — capture by value.
- `bool get_x(T& out)` for a single C++ result — return the value or `app::expected`.
- `#define SQUARE(x)`, `#define MAX(a, b)` — a `constexpr` or `static inline` function.
- `return std::views::filter(local, …)` — return a container, or filter a range the caller owns.
- `cfg.limit = …` after boot — build a new configuration value and swap it in at the edge.

## Sources

- C++ Core Guidelines (F.8, F.16, F.20, F.52, F.53, Con.1–Con.4, ES.1, ES.2, I.2, CP.3, C.20) — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines
- Sean Parent, C++ Seasoning (no raw loops) — https://sean-parent.stlab.cc/papers-and-presentations/
- S. Dargo, Raw loops for performance? — https://www.sandordargo.com/blog/2025/04/16/raw-loops-for-performance
- C++ Stories, Three Benchmarks of C++20 Ranges vs Standard Algorithms — https://www.cppstories.com/2022/ranges-perf/ · C++20 Ranges: Algorithm Composition — https://www.cppstories.com/2022/ranges-composition/
- Memfault Interrupt, Practical Design Patterns: Opaque Pointers and Objects in C — https://interrupt.memfault.com/blog/opaque-pointers
- G. Holzmann, The Power of Ten — https://spinroot.com/gerard/pdf/P10.pdf
- Clang-Tidy checks list — https://clang.llvm.org/extra/clang-tidy/checks/list.html

See also: [standards/modular-design-cpp.md](standards/modular-design-cpp.md) ·
[standards/modular-design-c.md](standards/modular-design-c.md) ·
[standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/time-and-clocks.md](standards/time-and-clocks.md) · [quality/testing.md](quality/testing.md)
