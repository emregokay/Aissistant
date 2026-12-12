# Undefined Behaviour and Integers

Which undefined-behaviour (UB) classes are banned, how each is prevented and detected, and the integer
rules: fixed-width types, checked arithmetic, signedness, conversions, shifts, casts, aliasing,
initialization and enums. Bounds-safe buffer and string APIs belong to
[standards/buffers-and-strings.md](standards/buffers-and-strings.md); sanitizer lanes and their options
to [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md).

## 1. Banned UB classes

| Class | Prevention | Runtime detector (UBSan check unless noted) |
|---|---|---|
| signed overflow, `INT_MIN / -1` | checked arithmetic (§3) | `signed-integer-overflow` |
| unintended unsigned wrap (defined, still a defect) | checked arithmetic (§3) | `unsigned-integer-overflow` (Clang `integer` group) |
| implicit truncation or sign change | checked narrowing (§4) | `implicit-conversion` (Clang) |
| shift count ≥ width or negative; shifting a negative value or into the sign bit (C) | unsigned operands, checked count (§5) | `shift` |
| integer division or remainder by zero | divisor check (§3) | `integer-divide-by-zero` |
| float → integer out of range | range check first (§4) | `float-cast-overflow` |
| misaligned access | `memcpy` / `std::bit_cast` (§6) | `alignment` |
| strict-aliasing violation, union punning | §6 | review and the analyzer lane |
| null dereference, `nonnull` violation | check at the API boundary | `null`, `nonnull-attribute`, `nullability` (Clang) |
| out-of-bounds index, pointer overflow | [standards/buffers-and-strings.md](standards/buffers-and-strings.md) | `bounds`, `pointer-overflow`; ASan |
| invalid `bool` or enum value | validated conversion (§7) | `bool`, `enum` |
| missing `return`; reaching `unreachable()` | §9 | `return`, `unreachable` |
| VLA bound ≤ 0 (VLAs are banned) | `-Werror=vla` | `vla-bound` |
| uninitialized read | §8 | MSan |
| data race | [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) | TSan |

HARD RULE: product code runs clean under UBSan with `-fsanitize=undefined` plus the Clang `integer` and
`nullability` groups and `-fno-sanitize-recover=all`; intentional modular arithmetic lives only in
functions marked `APP_MODULAR` from `<app/common/compiler.h>` (Clang:
`__attribute__((no_sanitize("unsigned-integer-overflow")))`) and carries a `// modular:` comment.

- `-fno-strict-overflow`, `-fno-strict-aliasing` and `-fno-delete-null-pointer-checks` are hardening
  backstops owned by [build/warnings-and-hardening.md](build/warnings-and-hardening.md); code never
  depends on the behaviour they define.

## 2. Integer types

| Quantity | Type |
|---|---|
| stored, serialized, wire, flash or register-mapped | `<stdint.h>` fixed width: `uint8_t` … `int64_t` |
| object sizes and indices | `size_t`; signed index arithmetic through `ptrdiff_t` or `std::ssize()` (C++20) |
| loop counters, return values of APIs typed `int` | `int` |
| raw bytes | `uint8_t` (C), `std::byte` (C++); plain `char` only for text |
| bit masks, modular arithmetic | unsigned (ES.101) |
| truth values | `bool` (C23 keyword; `<stdbool.h>` in C17) |

- `long`, `unsigned long`, `short` and plain `int` never appear in stored or serialized data (MISRA Dir
  4.6): `long` is 32 bits on ILP32 and LLP64 targets and 64 bits on LP64.
<!-- IF:lowlevel.profile=trading -->
- Prices, quantities and money are `int64_t` fixed point, never `double`:
  [standards/numerics-and-time.md](standards/numerics-and-time.md).
<!-- /IF -->

## 3. Checked arithmetic

| Build | Mechanism | Result |
|---|---|---|
| C23 | `ckd_add(&r, a, b)`, `ckd_sub`, `ckd_mul` from `<stdckdint.h>` | `true` on overflow |
| C17, or C++ on GCC/Clang | `__builtin_add_overflow(a, b, &r)`, `__builtin_sub_overflow`, `__builtin_mul_overflow` — computed as if with infinite precision | `true` on overflow |
| C++ project API | `app::checked_add` / `checked_sub` / `checked_mul` / `narrow` in `<app/common/checked.hpp>`, built on the builtins | `app::expected<T, ErrorCode>`, error `ErrorCode::kCoreOverflow` (`CORE_OVERFLOW`) |
| saturation demanded by a specification (sensor scaling) | named `sat_add()` / `sat_mul()` helpers | clamped value |

- Arithmetic on sizes, lengths, counts and offsets derived from untrusted input (wire, file, OTA image)
  is checked; raw `+`, `-` and `*` on those values are forbidden.
- Before `/` or `%`: the divisor is non-zero and, for signed operands, the pair is not (`INT_MIN`, `-1`).
- An overflow is an error (`CORE_OVERFLOW`, [standards/error-handling.md](standards/error-handling.md)),
  never a silent wrap or clamp.
- Operands narrower than `int` promote to signed `int`: `uint16_t * uint16_t` can overflow a 32-bit
  `int` — widen one operand to `uint32_t` first.
- C++ signatures: `template <std::integral T> [[nodiscard]] constexpr app::expected<T, app::ErrorCode>
  checked_add(T a, T b) noexcept;` and `narrow<To>(From v)`, which fails unless `std::in_range<To>(v)`.

HARD RULE: size, length, count and offset arithmetic on untrusted values goes through `ckd_*`,
`__builtin_*_overflow` or `app::checked_*` — never through raw operators.

## 4. Signedness and conversions

- Signed and unsigned operands never meet in one arithmetic expression, comparison or `?:` (ES.100);
  compare across signedness with `std::cmp_less` / `std::in_range` (C++20) or after one range-checked
  conversion.
- Every narrowing conversion is explicit and checked (ES.46): `app::narrow<T>()` in C++, a range check
  before the cast in C. An intended truncation is an explicit cast with a `// truncate:` comment.
- Convert once at the boundary: container sizes enter signed index arithmetic through `std::ssize()`, and
  `size()` never meets an `int` counter.
- A floating value converts to an integer only after `isfinite()` and a range check.
- `-Wconversion` and `-Wsign-conversion` stay on (warning tier T0 of
  [build/warnings-and-hardening.md](build/warnings-and-hardening.md)).

## 5. Shifts and bit operations

- Bitwise operators (`&`, `|`, `^`, `~`, `<<`, `>>`) take unsigned operands only (ES.101; the MISRA
  essential-type model).
- The shift count is below the bit width of the promoted left operand: checked, or masked (`n & 31u` for a
  32-bit operand).
- Widen before shifting — `(uint32_t)b << 24` in C, `std::uint32_t{b} << 24` in C++ — never `b << 24` on a
  `uint8_t` (it promotes to signed `int`); a literal that reaches bit 31 is unsigned (`1u << 31`).
- C++20 code uses `<bit>` (`std::rotl`, `std::countl_zero`, `std::popcount`) instead of hand-written bit
  tricks.

## 6. Casts, aliasing and type punning

- C++ uses named casts only (ES.49); C-style casts are forbidden (`-Wold-style-cast`). `reinterpret_cast`
  and `const_cast` appear only in HAL/MMIO code with a `// why:` comment; MISRA C++:2023 forbids them, so
  a MISRA-claimed HAL uses permit DP-02 of
  [standards/safety-standards-map.md](standards/safety-standards-map.md).
- An object is read only through its own type or through `char`, `unsigned char` or `std::byte`; bytes
  become another type through `memcpy` or `std::bit_cast`, never through a cast pointer (`*(float*)&u`);
  receive buffers follow [standards/buffers-and-strings.md](standards/buffers-and-strings.md).
- Type punning uses `memcpy` (C) or `std::bit_cast` (C++20); reading a union member other than the one
  last written is forbidden (MISRA C:2025 Rule 19.3).
- Integer ↔ pointer conversions go through `uintptr_t` and appear only in HAL/MMIO code.
- `volatile` marks MMIO only; state shared between threads or with an ISR follows
  [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) (CP.8).

HARD RULE: type punning goes through `memcpy` or `std::bit_cast`; union punning and reads through a
pointer cast to another type are forbidden.

## 7. Enums and bool

- C++: every enum is `enum class` with an explicit underlying type (`enum class Mode : std::uint8_t`).
- C: wire, flash and register structs hold enumerations in fixed-width integer fields — a C `enum` without
  a C23 fixed underlying type (`enum mode : uint8_t`) has an implementation-defined size.
- An integer becomes an enum only through a validating conversion (`mode_from_u8()`) that switches over
  the known values and returns an error code for anything else; `static_cast<Mode>(byte)` on untrusted
  input is forbidden.
- A `switch` over an enum lists every enumerator (`-Wswitch-enum`); its `default:` — required by MISRA C
  Rule 16.4 (number: verify against the licensed standard) — traps through the assertion macro first.
- A `bool` is never filled by `memcpy` or a cast from raw bytes; a wire flag is a `uint8_t` checked to be
  0 or 1.

HARD RULE: untrusted integers become enums or `bool` only through a validating conversion that returns an
error code for any other value.

## 8. Initialization

- Every object is initialized at its declaration (ES.20): `T x{};` in C++, `= {0}` in C17, `= {}` in C23.
- `-ftrivial-auto-var-init=zero` in production builds
  ([build/warnings-and-hardening.md](build/warnings-and-hardening.md)) is a backstop, never the
  initialization; test builds use `=pattern` so stale reads fail deterministically, and the MSan lane
  builds without auto-init so that it can report them.

HARD RULE: every object is initialized where it is declared; `-ftrivial-auto-var-init` never counts as
initialization.

## 9. Control flow

- `setjmp` and `longjmp` are forbidden. `goto` and recursion (direct or indirect) are forbidden in
  embedded code (Power of 10 rule 1) and in trading hot-path code; MISRA C++:2023 bans both and MISRA
  C:2025 Rule 17.2 (number: verify against the licensed standard) bans recursion. Gate:
  `misc-no-recursion` plus a grep for `goto `.
- Every path of a non-void function returns a value (`-Werror=return-type`).
- `unreachable()` (C23), `std::unreachable()` (C++23) and `__builtin_unreachable()` are UB when reached:
  they appear only where [standards/language-editions.md](standards/language-editions.md) allows them, each
  directly after an assertion macro ([standards/error-handling.md](standards/error-handling.md)).

## Anti-patterns

- `long ` / `unsigned long ` / `short ` in a struct, wire format or public API — `<stdint.h>` fixed width.
- `a + b` / `n * size` on lengths from the wire — `ckd_add`, `__builtin_add_overflow`, `app::checked_add`.
- `for (int i = 0; i < v.size();` — `std::ssize(v)`, or `std::size_t` throughout.
- `(int)x` / `(uint8_t*)p` in a `.cpp` file — named casts.
- `*(float*)&` / `*(uint32_t*)&` pointer-cast punning; a union written as `float` and read as `uint32_t`
  — `std::bit_cast` / `memcpy`.
- `static_cast<Mode>(` on a received byte — a validating `mode_from_u8()`.
- `1 << 31`, or `x << n` with a signed `x` or an unchecked `n` — `1u << 31`, unsigned operands, a checked
  count.
- `volatile bool` shared between threads or with an ISR — atomics.
- `-fwrapv` / `-fno-strict-aliasing` added to silence a finding — fix the code.
- `int x;` / `struct cfg c;` without an initializer — `int x{};`, `= {0}`.
- `memcpy(&flag, p, 1)` into a `bool` — decode 0/1 explicitly.
- `std::unreachable()` / `__builtin_unreachable()` with no assertion right before it — assert first.

## Sources

- Clang UndefinedBehaviorSanitizer — https://clang.llvm.org/docs/UndefinedBehaviorSanitizer.html · Clang MemorySanitizer — https://clang.llvm.org/docs/MemorySanitizer.html
- GCC integer overflow builtins — https://gcc.gnu.org/onlinedocs/gcc/Integer-Overflow-Builtins.html · C23 (cppreference) — https://en.cppreference.com/w/c/23
- C++ Core Guidelines (ES.20, ES.46, ES.49, ES.100–ES.102, CP.8) — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines
- SEI CERT C (INT and EXP sections) — https://cmu-sei.github.io/secure-coding-standards/sei-cert-c-coding-standard/
- OpenSSF Compiler Options Hardening Guide (2026-08-20) — https://best.openssf.org/Compiler-Hardening-Guides/Compiler-Options-Hardening-Guide-for-C-and-C++.html
- Qt, MISRA C:2025 changes — https://www.qt.io/software-insights/misra-c2025-a-closer-look-at-some-of-the-changes · MathWorks, MISRA C++:2023 — https://www.mathworks.com/help/bugfinder/misra-cpp-2023-rules-and-directives.html
- Holzmann, The Power of Ten — https://spinroot.com/gerard/pdf/P10.pdf

See also: [standards/buffers-and-strings.md](standards/buffers-and-strings.md) ·
[quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) ·
[build/warnings-and-hardening.md](build/warnings-and-hardening.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) ·
[standards/safety-standards-map.md](standards/safety-standards-map.md)
