# Error Handling

The error model for C and C++: how a failure is classified, returned, coded and caught, the exception
policy per profile and the assertion macros. It is NOT a component's recovery policy (retry, reject, safe
state — owned by its domain or profile doc) and NOT the overflow rules
([standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md)).

## Failure classes

| Class | Examples | Mechanism | Forbidden |
|---|---|---|---|
| Expected outcome | venue or risk reject, timeout, CRC mismatch, full queue, invalid wire input | error value carrying a semantic code | assertion, a log line alone, an exception crossing a port |
| Programming bug | violated precondition, broken invariant, impossible state | assertion macro → fail fast (see Assertions) | an error code the caller could ignore |
| Unrecoverable | invalid config at startup, allocation failure during init, corrupt persistent state | controlled stop: MCU safe reset; hosted process exits non-zero for a supervised restart | continuing |

- A reject is a result: it travels as a code to the component that owns the state (order state machine,
  retry policy). Input from outside the process (wire, file, config, OTA image) that fails validation is
  an expected outcome — never an assertion. Adapters convert driver and transport failures (HAL timeout,
  socket error, `-errno`) into component codes; raw platform errors never cross a port.
- An error is logged once, where it is handled, with its code string and correlation id (order or device
  id); across a process or wire boundary a code travels as number plus string, never as free text.

HARD RULE: every expected outcome reaches its caller as a value (C status code or `expected`), and every
caller handles, propagates or converts it — a failure is never dropped.

## Code catalog (`PREFIX_CAUSE`)

| Rule | Value |
|---|---|
| Name | `<PREFIX>_<CAUSE>` in ASCII upper snake case, no `ERR_` infix — `RISK_PRICE_COLLAR`, `FRAME_BAD_CRC`; prefix = owning component; no runtime values in a code (`OMS_UNKNOWN_ORDER`, never one code per order) |
| Blocks | `<app/common/error_blocks.h>` (C-compatible) defines `APP_BLOCK_<PREFIX>` = N × 1000, one registered block per prefix (table below); a component's codes are its base + 1…999; a new prefix takes the next free multiple of 1000 |
| Reserved | `0` = success (C `<MOD>_OK` only); 1–999 = `CORE_*` codes of shared utilities (`CORE_OVERFLOW`, `CORE_TIMEOUT`) |
| Type | C: one `<mod>_status_t` enum per module — `typedef uint16_t` plus constants where it crosses a C ABI ([standards/api-and-abi.md](standards/api-and-abi.md)); C++: one `enum class ErrorCode : std::uint16_t` per binary or public library, enumerators `kPascalCase` ([standards/coding-style.md](standards/coding-style.md)) |
| Text | `to_string()` / `<mod>_status_str()` return the code string — `"FRAME_BAD_CRC"` for C `FRAME_BAD_CRC` and C++ `ErrorCode::kFrameBadCrc`; a unit test walks every enumerator and fails on `"UNKNOWN"` |
| Change | a new code lands with its enum entry, string, boundary mapping and test in one change; a number is never reused or renumbered |

| Block | Prefix | Code catalog owner |
|---|---|---|
<!-- IF:lowlevel.profile=trading -->
| 1000–1999 | `RISK_` | [domain/pre-trade-risk.md](domain/pre-trade-risk.md) |
| 2000–2999 | `OMS_` | [domain/order-lifecycle.md](domain/order-lifecycle.md) |
| 3000–3999 | `VENUE_` — gateway and broker adapters, the paper adapter included; a venue's free-text reason is an attachment, never the discriminator | [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) |
| 4000–4999 | `SESSION_` | [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) |
<!-- /IF -->
<!-- IF:lowlevel.profile=embedded -->
| 1000–1999 | `SENSOR_` | [architecture/firmware-architecture.md](architecture/firmware-architecture.md) |
| 2000–2999 | `STORAGE_` | [standards/storage-and-nvm.md](standards/storage-and-nvm.md) |
| 3000–3999 | `WDT_SUP_` | [standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) |
<!-- /IF -->
<!-- IF:lowlevel.connectivity.mqtt -->
| 4000–4999 | `MQTT_UPLINK_` | [examples/mqtt-topic-contract.md](examples/mqtt-topic-contract.md) |
<!-- /IF -->
| 5000–8999 | *examples* (kit reference code; a repository without these components reuses the blocks): `FRAME_` (this doc), `SINK_` 6000, `BATCHER_` 7000, `THROTTLE_` 8000 | [examples/c-module-opaque-handle.md](examples/c-module-opaque-handle.md) · [examples/cpp-static-polymorphism-and-expected.md](examples/cpp-static-polymorphism-and-expected.md) |
<!-- IF:lowlevel.ota -->
| 9000–9999 | `OTA_` | [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md) |
<!-- /IF -->

<!-- IF:lowlevel.language=c -->
## C contract

```c
#include <stddef.h>
#include <stdint.h>
#include <app/common/compiler.h> /* APP_NODISCARD */
typedef enum {
    FRAME_OK = 0,
    FRAME_TRUNCATED = 5001, /* APP_BLOCK_FRAME + 1 */
    FRAME_BAD_CRC = 5002,
} frame_status_t;
struct frame; /* decoded frame, defined by the module */
APP_NODISCARD frame_status_t frame_decode(const uint8_t* buf, size_t len, struct frame* out);
const char* frame_status_str(frame_status_t status); /* "FRAME_BAD_CRC" */
```

- `APP_NODISCARD` (from `<app/common/compiler.h>`) is `[[nodiscard]]` under C23 and C++ and
  `__attribute__((warn_unused_result))` under C17; every status-returning function carries it.
- Outputs are pointer parameters after the inputs, written only on `<MOD>_OK`; a result struct
  `{ <scalar> value; <mod>_status_t status; }` is allowed for one-scalar results. `-1`, `false` or `NULL`
  as the only failure signal, and own `errno`-style globals, are forbidden.
- `errno` is read in the statement after the failing libc/POSIX call and converted there; every libc,
  POSIX and vendor-HAL return value is checked (CERT ERR33-C, `cert-err33-c`). A status is never
  discarded: a caller that cannot recover still branches on it (count, log, degrade).
<!-- /IF -->

<!-- IF:lowlevel.language=cpp -->
## C++ contract

```cpp
// <app/common/expected.hpp> — the only file naming std::expected / tl::expected
#include <cstdint>
#include <type_traits>
#include <version>
#if defined(__cpp_lib_expected) && __cpp_lib_expected >= 202211L  // monadic: libstdc++ 13, libc++ 17
#include <expected>
namespace app { namespace impl = std; }
#else
#include <tl/expected.hpp>  // tl::expected 1.3.1: and_then, transform, or_else, transform_error
namespace app { namespace impl = tl; }
#endif
namespace app {
template <class T, class E> using expected = impl::expected<T, E>;
template <class E> using unexpected = impl::unexpected<E>;
template <class E> [[nodiscard]] constexpr unexpected<E> fail(E e) noexcept { return unexpected<E>(e); }
enum class [[nodiscard]] ErrorCode : std::uint16_t { kCoreOverflow = 1, kFrameBadCrc = 5002 };
struct Error { ErrorCode code; std::int32_t detail; };  // detail: errno or venue reject id, 0 = none
static_assert(std::is_trivially_copyable_v<Error> && sizeof(Error) <= 16);
[[nodiscard]] const char* to_string(ErrorCode code) noexcept;  // kFrameBadCrc → "FRAME_BAD_CRC"
}  // namespace app
```

- `E` is `ErrorCode` or `Error` — trivially copyable, ≤ 16 bytes, `static_assert`ed beside the type;
  `std::string`, `std::exception_ptr` or any owning `E` is forbidden (text joins at the log edge).
- Every function returning `expected`, `ErrorCode` or a status is `[[nodiscard]]`; an intentional discard
  is `static_cast<void>(f()); // discard: <reason>`.
- Compose with `and_then`, `transform`, `or_else`, `transform_error`. `.value()` is forbidden (throws
  `bad_expected_access`, or terminates without exceptions): read `*r` / `r.error()` after `has_value()`,
  or `value_or`. `std::optional<T>` means "absent", never a failure with a cause.
- A library boundary maps foreign codes with `transform_error` inside the adapter. `etl::expected` (ETL
  20.49.0, 2026-09-08) replaces `tl::expected` only where ETL is already the container library.

HARD RULE: user code names only `app::expected` and `app::unexpected`; spelling `std::expected` or
`tl::expected` outside `expected.hpp` fails the lint gate.

## Exceptions (C++)

| Profile | Build | `throw` allowed | Why |
|---|---|---|---|
| embedded (every target) | `-fno-exceptions -fno-rtti` by default | nowhere; opt-in only through `lowlevel.exceptions` and an ADR with measured flash and worst-case-latency deltas | deterministic size and timing; on Cortex-M4 exceptions can build smaller binaries than result types (ACCU 2024), hence an opt-in instead of a ban |
| trading | exceptions compiled in; `-fno-exceptions` when the whole binary is hot | cold paths only: a startup or config failure ends in a non-zero exit, a connect failure becomes a code inside the adapter — never in hot-path code | throw + catch ≈ 1.09 µs vs 11.5 ns for a code, ≥ 1.5 µs per throw; global unwinder lock (P2544R0: 12 threads, 10 % failures, 23 ms → 247 ms) |
| host tools, tests | exceptions on | anywhere | — |
| every build with exceptions on | — | purpose-built types derived from `std::exception`, thrown by value, caught by `const&` (E.14, E.15); `catch (...)` only in `main` and thread-entry functions, which log once, then rethrow or shut down; never an empty handler | one catch-all site per thread |

- Destructors, moves, `swap` and deallocation functions are `noexcept` and never throw (E.16); so are
  `extern "C"`, thread-entry, C-callback and RTOS-task functions — no exception crosses them.
- `std::set_terminate` installs the project handler at startup; it takes the assertion failure path.
- Code that must not throw (every `-fno-exceptions` build, trading hot paths) never calls APIs that report
  by throwing (`.at()`, `.value()`, `std::stoi`, an empty `std::function`) — use `find()` plus a check or
  `std::from_chars`. Under `-fno-rtti`, `dynamic_cast` and `typeid` give way to `std::variant` or a tag.

HARD RULE: embedded C++ compiles with `-fno-exceptions -fno-rtti` unless `lowlevel.exceptions` is enabled
by an ADR ([development/documentation.md](development/documentation.md)); trading hot-path code never
contains `throw`, `try` or `catch`, and every hot-path function is `noexcept`.
<!-- /IF -->

## Assertions

- Assertions check programming errors only, with side-effect-free constant-time predicates. `assert(`,
  `<assert.h>` and `<cassert>` are banned in product code; `<app/common/app_assert.h>` has the macros.
- C++26 `contract_assert`/`pre`/`post` may re-implement the macros, with one evaluation semantic for all
  TUs, only once [standards/language-editions.md](standards/language-editions.md) admits contracts.

<!-- IF:lowlevel.profile=embedded -->
| Macro | Release build | On failure | Use |
|---|---|---|---|
| `APP_ASSERT(cond)` | always compiled; `NDEBUG` is never defined | MCU: reason + PC + LR saved, reset cause stored, reset — never spin ([standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md)); edge Linux: log, `abort()`, systemd restarts the unit | everywhere, ISRs included; MCU firmware averages ≥ 2 per function (Power of 10 rule 5) |
<!-- /IF -->
<!-- IF:lowlevel.rtos=freertos -->
- `FreeRTOSConfig.h` defines `configASSERT(x)` as `APP_ASSERT(x)`; left undefined it expands to nothing.
<!-- /IF -->
<!-- IF:lowlevel.rtos=zephyr -->
- Every production `prj.conf` keeps `CONFIG_ASSERT=y`; `__ASSERT` failures reach the project's
  `k_sys_fatal_error_handler()`, which records and reboots instead of the default halt.
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| Macro | Release (`NDEBUG`) | Use | On failure |
|---|---|---|---|
| `EXPECT(cond)` | always on | cold paths, API boundaries, money invariants | flush the logger's panic buffer, `std::abort()` with a core dump; restart per [operations/trading-operations.md](operations/trading-operations.md) |
| `HOT_ASSERT(cond)` | compiled out | hot-path invariants — scope in [standards/hot-path-discipline.md](standards/hot-path-discipline.md) | as `EXPECT` in dev and CI presets |
<!-- /IF -->

HARD RULE: `assert(` never appears in product code, and no embedded build defines `NDEBUG`.

## Anti-patterns

- `std::expected<` / `tl::expected<` outside `expected.hpp` — `app::expected`.
- `.value()` on an `expected` or `optional` — `*r` after `has_value()`, or `value_or`.
- `catch (...) {}` / `catch (...) { }` — log once, then rethrow or shut down.
- `throw ` or `try {` in trading hot-path files — `app::expected` and `noexcept`.
- `assert(`, `#include <cassert>`, `-DNDEBUG` in an embedded preset — the project assertion macros.
- `dynamic_cast<` / `typeid(` in a `-fno-rtti` build — `std::variant` or a tag field.
- `expected<T, std::string>` / `expected<T, std::exception_ptr>` — `ErrorCode` or `Error`.
- `return -1;` / `return false;` as the only failure signal of a new API — a status enum or `expected`.
- An error enum without explicit values; a reused number; `"UNKNOWN"` from `to_string` — registry + test.
- `ErrorCode::FRAME_BAD_CRC`, `FRAME_ERR_BAD_CRC` — C++ `ErrorCode::kFrameBadCrc`; C and wire `FRAME_BAD_CRC`.
- `if (reason ==` / `strcmp(reason,` — branch on the code; `APP_ASSERT(` on a wire value — return a code.
- `static_cast<void>(` without `// discard:` — handle the result or state why it is ignored.

## Sources

- cppreference std::expected — https://en.cppreference.com/w/cpp/utility/expected · C++23 compiler support — https://en.cppreference.com/w/cpp/compiler_support/23 · tl::expected — https://github.com/TartanLlama/expected
- ETL expected.h — https://github.com/ETLCPP/etl/blob/master/include/etl/expected.h · C++ Core Guidelines (E, F.6) — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines
- SEI CERT C (ERR33-C) — https://cmu-sei.github.io/secure-coding-standards/sei-cert-c-coding-standard/ · P2544R0 — https://www.open-std.org/jtc1/sc22/wg21/docs/papers/2022/p2544r0.html
- Nutrient, exception overhead — https://www.nutrient.io/blog/performance-overhead-of-exceptions-in-cpp/ · Carl Cook, CppCon 2017 — https://github.com/CppCon/CppCon2017/tree/master/Presentations/When%20a%20Microsecond%20Is%20an%20Eternity
- Khalil Estell, ACCU 2024 — https://accuconference.org/2024/session/reducing-binary-sizes-in-embedded-systems-using-cpp-exceptions · man7 assert(3) — https://man7.org/linux/man-pages/man3/assert.3.html · FreeRTOS configASSERT — https://www.freertos.org/Documentation/02-Kernel/03-Supported-devices/02-Customization · Zephyr fatal errors — https://docs.zephyrproject.org/latest/kernel/services/other/fatal.html · Holzmann, The Power of Ten — https://spinroot.com/gerard/pdf/P10.pdf

See also: [standards/language-editions.md](standards/language-editions.md) ·
[standards/api-and-abi.md](standards/api-and-abi.md) ·
[standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md) ·
[standards/modular-design-c.md](standards/modular-design-c.md) ·
[examples/cpp-static-polymorphism-and-expected.md](examples/cpp-static-polymorphism-and-expected.md)
