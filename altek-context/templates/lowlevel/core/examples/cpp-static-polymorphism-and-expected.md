# C++ static polymorphism and `expected` — reference implementation

A C++20 component whose clock is a concept-constrained template parameter, whose errors travel as
`app::expected<T, app::ErrorCode>` under `[[nodiscard]]`, and whose pure core is tested without doubles —
demonstrating [standards/modular-design-cpp.md](standards/modular-design-cpp.md) and
[standards/error-handling.md](standards/error-handling.md). The one rule this file adds is how to reuse it.

## 1. How to adapt it

- Files: two `ErrorCode` enumerators in `common`, the `MonoTimeSource` concept in `ports`, the header-only
  `throttle` component (`services`), the `mono_clock` adapter, the test and the root alias; each listing
  starts with its path.
- `app` stands for the package name in [PROJECT_MAP.md](PROJECT_MAP.md). `app::expected`, `app::fail` and
  `app::ErrorCode` are the alias header of standards/error-handling.md; `app::MonoTime`, `app::Nanos`,
  `ports::Clock` and the `fake_clock` host twin are those of
  [standards/time-and-clocks.md](standards/time-and-clocks.md).
- The component is a GCRA rate limiter — one permit per interval, `burst` permits back to back — for venue
  message limits or telemetry publish rates. Rename `throttle`/`kThrottle`/`THROTTLE_`; keep the split: a pure value
  type that takes time as an argument, and a thin template edge that reads the port.
- C++23 pin: no change — `app::expected` resolves to `std::expected`. C++17 pin (MISRA C++:2023): the
  concept becomes a trait checked by `static_assert` in the class, designated initializers become positional
  and `std::ranges::for_each` becomes `std::for_each`
  ([standards/language-editions.md](standards/language-editions.md) §6).
<!-- IF:lowlevel.profile=trading -->
- On the order path a venue message limit is a risk-chain check that reports a `RISK_*` code
  ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)); this component is the mechanism behind it, and
  its hot-path use follows [standards/hot-path-discipline.md](standards/hot-path-discipline.md).
<!-- /IF -->
- Reuse: a new C++ component with a compile-time dependency copies this shape — a pure value type whose
  functions take time and inputs as arguments, a template edge constrained by a `ports` concept, a `create()`
  returning `app::expected` behind a private constructor, and tests that cover the core without doubles; its
  header carries the full Doxygen blocks of [development/documentation.md](development/documentation.md) §2.

## 2. Error codes

```cpp
// libs/common/include/app/common/expected.hpp (excerpt) — the binary's one ErrorCode
enum class [[nodiscard]] ErrorCode : std::uint16_t {
  kCoreOverflow = 1,
  kThrottleBadConfig = APP_BLOCK_THROTTLE + 1,  // error_blocks.h: APP_BLOCK_THROTTLE = 8000
  kThrottleLimited = APP_BLOCK_THROTTLE + 2,
};

// libs/common/src/expected.cpp (excerpt) — to_string() gains one case per code: its PREFIX_CAUSE wire name
case ErrorCode::kThrottleBadConfig: return "THROTTLE_BAD_CONFIG";
case ErrorCode::kThrottleLimited: return "THROTTLE_LIMITED";

// libs/common/tests/expected_test.cpp (excerpt) — lands in the same change as the enumerators
TEST(ErrorCodeTest, ToStringReturnsWireNameWhenCodeIsThrottle) {
  EXPECT_STREQ(to_string(ErrorCode::kThrottleBadConfig), "THROTTLE_BAD_CONFIG");
  EXPECT_STREQ(to_string(ErrorCode::kThrottleLimited), "THROTTLE_LIMITED");
}
```

## 3. The port as a concept

```cpp
// libs/ports/include/app/ports/clock.hpp (addition) — the compile-time twin of the ports::Clock interface
#include <concepts>
#include <app/common/time.hpp>

namespace app::ports {
template <class T>
concept MonoTimeSource = requires(T& clock) {
  { clock.mono_now() } noexcept -> std::same_as<MonoTime>;  // typed time, and the read cannot throw
};
}  // namespace app::ports
```

`ports::Clock` models the concept too: `Throttle<ports::Clock>` binds at boot and pays one virtual call per
`try_acquire()` — cold paths only; per-event code instantiates the concrete adapter
([standards/modular-design-cpp.md](standards/modular-design-cpp.md) §1).

## 4. The component

```cpp
// libs/throttle/include/app/throttle/throttle.hpp — services layer, header-only
// Allocation: static — value members only, never allocates.
#pragma once  // guard style: standards/coding-style.md
#include <algorithm>
#include <cstdint>
#include <functional>
#include <app/common/expected.hpp>
#include <app/common/time.hpp>
#include <app/ports/clock.hpp>

namespace app::throttle {

struct ThrottleConfig {         // plain data: loaded and validated at boot
  std::uint32_t permits_per_s;  // sustained rate: 1..1'000'000
  std::uint32_t burst;          // permits allowed back to back: 1..10'000
};

// Pure GCRA state: time comes in as an argument, the next state goes out as a value.
class Gcra {
 public:
  [[nodiscard]] static constexpr expected<Gcra, ErrorCode> create(const ThrottleConfig& cfg,
                                                                  MonoTime now) noexcept {
    if (cfg.permits_per_s == 0U || cfg.permits_per_s > kMaxPermitsPerS || cfg.burst == 0U ||
        cfg.burst > kMaxBurst) {
      return fail(ErrorCode::kThrottleBadConfig);
    }
    const std::int64_t rate = cfg.permits_per_s;         // widened once: no signed/unsigned mixing
    const Nanos interval{(kNsPerS + rate - 1) / rate};  // rounded up: never faster than configured
    return Gcra{interval, interval * (std::int64_t{cfg.burst} - 1), now};
  }

  // One permit at `now`: the next state, or kThrottleLimited with *this unchanged.
  [[nodiscard]] constexpr expected<Gcra, ErrorCode> taken(MonoTime now) const noexcept {
    const MonoTime tat = std::max(tat_, now);  // theoretical arrival time of the next permit
    if (tat - now > tolerance_) {
      return fail(ErrorCode::kThrottleLimited);
    }
    return Gcra{interval_, tolerance_, tat + interval_};
  }

 private:
  static constexpr std::int64_t kNsPerS = 1'000'000'000;
  static constexpr std::uint32_t kMaxPermitsPerS = 1'000'000;  // interval >= 1 us
  static constexpr std::uint32_t kMaxBurst = 10'000;           // tolerance < 2^44 ns: no overflow

  constexpr Gcra(Nanos interval, Nanos tolerance, MonoTime tat) noexcept
      : interval_{interval}, tolerance_{tolerance}, tat_{tat} {}

  Nanos interval_;
  Nanos tolerance_;  // interval * (burst - 1): how far the schedule may run ahead of `now`
  MonoTime tat_;
};

// Edge: binds the clock at compile time; reading it and storing the next state are its only effects.
template <ports::MonoTimeSource Clock>
class Throttle {
 public:
  /** @sideeffect reads the clock once. */
  [[nodiscard]] static expected<Throttle, ErrorCode> create(const ThrottleConfig& cfg,
                                                            Clock& clock) noexcept {
    return Gcra::create(cfg, clock.mono_now()).transform([&clock](const Gcra& g) {
      return Throttle{clock, g};
    });
  }

  /** Takes one permit or fails with kThrottleLimited. @sideeffect reads the clock; stores the next state. */
  [[nodiscard]] expected<void, ErrorCode> try_acquire() noexcept {
    return gcra_.taken(clock_.get().mono_now()).transform([this](const Gcra& next) { gcra_ = next; });
  }

 private:
  Throttle(Clock& clock, const Gcra& gcra) noexcept : clock_{clock}, gcra_{gcra} {}

  std::reference_wrapper<Clock> clock_;  // borrowed, never null; the composition root owns the adapter
  Gcra gcra_;
};

}  // namespace app::throttle
```

## 5. Binding and use

```cpp
// libs/mono_clock/include/app/mono_clock/mono_clock.hpp — adapters layer
namespace app::mono_clock {
class MonoClock final : public ports::Clock {  // final: calls through MonoClock& are direct calls
 public:
  [[nodiscard]] MonoTime mono_now() noexcept override;  // source per target: standards/time-and-clocks.md
  [[nodiscard]] WallTime wall_now() noexcept override;
};
static_assert(ports::MonoTimeSource<MonoClock>);  // beside the definition; fake_clock.hpp holds its own
}  // namespace app::mono_clock

// libs/app/src/main.cpp (excerpt) — the one alias that fixes the policy for this binary
using PublishThrottle = app::throttle::Throttle<app::mono_clock::MonoClock>;
app::mono_clock::MonoClock clock;                                  // lives until main returns
auto made = PublishThrottle::create(cfg.publish_throttle, clock);  // boot step 3
if (!made.has_value()) {
  return report_boot_failure(made.error());  // logs to_string(code); exit code != 0
}

// libs/telemetry/src/publish.hpp (excerpt) — a services consumer stays generic over the clock
template <app::ports::MonoTimeSource Clock>
[[nodiscard]] app::expected<void, app::ErrorCode> publish(app::throttle::Throttle<Clock>& throttle,
                                                          app::ports::Sink& sink,
                                                          std::span<const std::byte> frame) noexcept {
  return throttle.try_acquire()
      .and_then([&] { return sink.write(frame); })  // app::expected<std::size_t, app::ErrorCode>
      .transform([](std::size_t) {});               // the byte count is not needed here
}
```

| Mistake | Rejected by |
|---|---|
| `throttle.try_acquire();` with the result dropped | `[[nodiscard]]` → `-Wunused-result`, an error under [build/warnings-and-hardening.md](build/warnings-and-hardening.md) |
| `Throttle<RawClock>` — `mono_now()` may throw or returns `std::int64_t` | the `ports::MonoTimeSource` constraint, first at the `static_assert` beside the clock |
| `PublishThrottle{clock, gcra}` — skipping `create()` | private constructor: no unvalidated instance can exist |
| `std::max(tat_, clock.wall_now())` — mixing clock domains | compile error: `MonoTime` and `WallTime` are distinct types |
| `made.value()`, or `std::expected<` spelled in the component | the lint gate of [standards/error-handling.md](standards/error-handling.md) |

## 6. Unit test

```cpp
// libs/throttle/tests/throttle_test.cpp — GoogleTest 1.18.0; names and doubles: quality/testing.md
#include <algorithm>
#include <array>
#include <cstdint>
#include <gtest/gtest.h>
#include <app/fake_clock/fake_clock.hpp>  // host twin of the clock port: advance_ns()
#include <app/throttle/throttle.hpp>

namespace app::throttle {
namespace {

struct ThrowingClock {  // mono_now() may throw
  MonoTime mono_now() { return {}; }
};
struct RawClock {  // untyped integer time
  std::int64_t mono_now() noexcept { return 0; }
};
static_assert(!ports::MonoTimeSource<ThrowingClock>);
static_assert(!ports::MonoTimeSource<RawClock>);

constexpr ThrottleConfig kTenPerSecondBurstTwo{.permits_per_s = 10, .burst = 2};  // interval 100 ms

TEST(GcraTest, CreateFailsWhenRateOrBurstIsOutOfRange) {
  constexpr std::array kBad{ThrottleConfig{.permits_per_s = 0, .burst = 1},
                            ThrottleConfig{.permits_per_s = 1'000'001, .burst = 1},
                            ThrottleConfig{.permits_per_s = 10, .burst = 0},
                            ThrottleConfig{.permits_per_s = 10, .burst = 10'001}};
  std::ranges::for_each(kBad, [](const ThrottleConfig& cfg) {
    const auto made = Gcra::create(cfg, MonoTime{});
    ASSERT_FALSE(made.has_value()) << cfg.permits_per_s << '/' << cfg.burst;
    EXPECT_EQ(made.error(), ErrorCode::kThrottleBadConfig);
  });
}

TEST(GcraTest, TakenGrantsBurstThenOnePermitPerIntervalWhenTimeAdvances) {  // table-driven, no doubles
  struct Step {
    std::int64_t at_ns;
    bool granted;
  };
  constexpr std::array kSteps{Step{0, true},           Step{0, true},           Step{0, false},
                              Step{99'999'999, false}, Step{100'000'000, true}, Step{100'000'000, false}};
  auto state = Gcra::create(kTenPerSecondBurstTwo, MonoTime{});
  ASSERT_TRUE(state.has_value());
  std::ranges::for_each(kSteps, [&state](const Step& step) {
    const auto next = state->taken(MonoTime{Nanos{step.at_ns}});
    EXPECT_EQ(next.has_value(), step.granted) << "at_ns=" << step.at_ns;
    if (next.has_value()) {
      state = *next;
    }
  });
}

TEST(ThrottleTest, TryAcquireLimitsUntilTheClockAdvancesOneInterval) {
  fake_clock::FakeClock clock;
  auto throttle = Throttle<fake_clock::FakeClock>::create(kTenPerSecondBurstTwo, clock);
  ASSERT_TRUE(throttle.has_value());
  EXPECT_TRUE(throttle->try_acquire().has_value());
  EXPECT_TRUE(throttle->try_acquire().has_value());
  const auto limited = throttle->try_acquire();
  ASSERT_FALSE(limited.has_value());
  EXPECT_EQ(limited.error(), ErrorCode::kThrottleLimited);
  clock.advance_ns(100'000'000);
  EXPECT_TRUE(throttle->try_acquire().has_value());
}

}  // namespace
}  // namespace app::throttle
```

```cmake
# libs/throttle/CMakeLists.txt — header-only component and its test; target contract: build/cmake.md §2
add_library(throttle INTERFACE)
add_library(app::throttle ALIAS throttle)
target_sources(throttle INTERFACE FILE_SET HEADERS BASE_DIRS include FILES include/app/throttle/throttle.hpp)
set_target_properties(throttle PROPERTIES ARCH_LAYER services)
target_link_libraries(throttle INTERFACE app::ports app::common)
if(BUILD_TESTING)
  include(GoogleTest)
  add_executable(throttle_test tests/throttle_test.cpp)
  target_link_libraries(throttle_test PRIVATE app::throttle app::fake_clock GTest::gtest_main
    $<BUILD_INTERFACE:app::warnings> $<BUILD_INTERFACE:app::hardening>)
  gtest_discover_tests(throttle_test PROPERTIES LABELS unit TIMEOUT 60)
endif()
```

## Anti-patterns

- `template <class Clock>` or `template <typename Clock>` — `template <ports::MonoTimeSource Clock>`.
- `std::chrono::steady_clock::now()` or `clock_gettime(` in `throttle.hpp` — time arrives through `Clock`.
- `Throttle<ports::Clock>` on a per-event path — instantiate the `final` concrete adapter.
- `kNsPerS / rate` for the interval — it rounds down, so the sustained rate exceeds the limit; round up.
- A `taken()` that mutates `*this`, or `mutable` in `Gcra` — return the next state; the edge stores it.
- `made.error()` before `ASSERT_FALSE(made.has_value())` — `error()` on a value is undefined behaviour.
- `Clock& clock_;` or `Clock* clock_;` — `std::reference_wrapper<Clock>`: never null, still assignable.
- `concept ThrottleClock` declared in `throttle.hpp` — one concept per port, in the `ports` component.

## Sources

- cppreference, std::expected — https://en.cppreference.com/w/cpp/utility/expected · C++23 compiler support — https://en.cppreference.com/w/cpp/compiler_support/23
- tl::expected — https://github.com/TartanLlama/expected · Microsoft C++ Team Blog, C++23's optional and expected — https://devblogs.microsoft.com/cppblog/cpp23s-optional-and-expected/
- C++ Core Guidelines (C.12, F.8, T.10, T.62) — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines
- GoogleTest releases (v1.18.0) — https://github.com/google/googletest/releases
- Carl Cook, When a Microsecond Is an Eternity (CppCon 2017) — https://github.com/CppCon/CppCon2017/blob/master/Presentations/When%20a%20Microsecond%20Is%20an%20Eternity/When%20a%20Microsecond%20Is%20an%20Eternity%20-%20Carl%20Cook%20-%20CppCon%202017.pdf
- GCC Warning Options (`-Wunused-result`) — https://gcc.gnu.org/onlinedocs/gcc/Warning-Options.html

See also: [standards/modular-design-cpp.md](standards/modular-design-cpp.md) ·
[standards/error-handling.md](standards/error-handling.md) · [quality/testing.md](quality/testing.md) ·
[standards/functional-style.md](standards/functional-style.md) ·
[standards/time-and-clocks.md](standards/time-and-clocks.md) ·
[examples/c-module-opaque-handle.md](examples/c-module-opaque-handle.md)
