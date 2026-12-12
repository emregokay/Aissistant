# Buffers and Strings

How every contiguous buffer and string is passed, copied, formatted and parsed in C and C++. It is not
the integer and UB rulebook
([standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md)) and not
the flag catalog ([build/warnings-and-hardening.md](build/warnings-and-hardening.md)).

## Sequence and string vocabulary

| Need | C++{{CPP_STD}} | C{{C_STD}} |
|---|---|---|
| Read-only sequence parameter | `std::span<const T>` | `const T* ptr, size_t len`, or `bytes_view_t` |
| Writable sequence parameter | `std::span<T>` (capacity = `size()`) | `T* ptr, size_t cap` + `size_t* out_len`, or `bytes_buf_t` |
| Read-only string parameter | `std::string_view` | `const char* s, size_t len` |
| Owning string, hosted cold code | `std::string` | caller-provided `char buf[N]` plus a length |
| Owning, no heap | `std::array<T, N>`, `etl::string<N>`, `etl::vector<T, N>` | `T buf[N]` with a named `N` |
| Owning, C++26 library | `std::inplace_vector<T, N>` behind `__cpp_lib_inplace_vector`; `try_push_back` only (`push_back` throws when full) | — |

HARD RULE: a sequence crosses a function boundary as `std::span`/`std::string_view` (C++) or as a
pointer with its length beside it (C); a bare pointer to an array is forbidden in new code (F.24, I.13).

<!-- IF:lowlevel.language=c -->
- One project-wide slice pair lives in a common header, both borrowed: `bytes_view_t { const uint8_t* ptr;
  size_t len; }` and `bytes_buf_t { uint8_t* ptr; size_t len; size_t cap; }` with `len <= cap`.
<!-- /IF -->
- A view never outlives its source: no `std::span`/`std::string_view` member, global or return value
  bound to a temporary or to a container that can reallocate (clang-tidy `bugprone-dangling-handle`).
- `std::string_view` is not NUL-terminated: `sv.data()` never reaches an API that expects a C string —
  copy into a bounded buffer and terminate it first (CERT STR32-C).
- Every capacity is a named constant (`kMaxSymbolLen`, `MOD_MAX_FRAME`) used by the declaration and by
  every bound check; a literal size inside a `memcpy`/`snprintf` call is forbidden.
- An index or offset derived from input is range-checked before `[]`; the hardened library is the
  safety net, not the validation.

## Bounded C library calls

| Forbidden | Why | Use instead |
|---|---|---|
| `gets(` `scanf("%s"` | unbounded input (`gets` was removed in C11) | `fgets(buf, sizeof buf, f)`; width-limited `%31s` |
| `strcpy(` `strcat(` | unbounded (CERT STR31-C) | `memcpy` with a checked length, or `snprintf(dst, cap, "%s", src)` + check |
| `sprintf(` `vsprintf(` | unbounded | `snprintf` / `vsnprintf` + return check |
| `strncpy(` as a "safe copy" | leaves no terminator on truncation | the bounded copy above; allowed only for fixed-width zero-padded wire fields |
| `strlen(` on input not proven terminated | reads past the buffer | `strnlen(s, cap)` |
| `atoi(` `atol(` `atof(` | no error report; out-of-range is UB | `strtol`/`strtoul` + `errno` + end-pointer check (CERT ERR34-C); C++ `std::from_chars` (floating-point: GCC ≥ 12) |
| `strtok(` | hidden static state, not re-entrant | a tokenizer over pointer + length, or `std::string_view::find` |
| Annex K `*_s(` (`strcpy_s(`, `sprintf_s(`, `memcpy_s(`) | optional; absent from glibc and musl; the MSVC variant is non-conforming (WG14 N1967) | the explicit-length calls above |
| `tmpnam(` `rand(` `system(` | race / weak PRNG / shell injection (CERT FIO21-C, MSC30-C, ENV33-C) | `mkstemp`, the project PRNG or CSPRNG API, `posix_spawn` with an argv array |
| `memset(` on key material, passwords, tokens | the compiler may elide it | `memset_explicit` (C23), `explicit_bzero` (glibc, BSD), `SecureZeroMemory` (Windows) |

HARD RULE: `gets(`, `strcpy(`, `strcat(`, `sprintf(`, `vsprintf(` and every Annex K `*_s(` call are
absent from first-party code — a CI grep fails the build on any hit.

- Every `snprintf`/`vsnprintf` result is checked: `n < 0` is an encoding error, `(size_t)n >= cap` is
  truncation and returns `<MOD>_TRUNCATED` unless the call site carries `// truncation-ok: <reason>`.
- Format strings are string literals (`-Wformat=2` includes `-Wformat-nonliteral`; `-Werror=format-security`).
<!-- IF:lowlevel.language=cpp -->
- C++ formats into fixed buffers with `std::format_to_n` (check `result.size` against the capacity) and
  `std::to_chars` (check `ec == std::errc{}`); `std::format` returns a heap `std::string` and is used only
  in `general`-tier code ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)).
<!-- /IF -->

## Stack buffers and struct tails

HARD RULE: variable-length arrays and `alloca(` are forbidden in first-party code (`-Werror=vla`, grep
`alloca(`); every stack array has a compile-time bound.

- A variable-length struct tail is a flexible array member `T data[];`; the struct hack (`char data[1];`
  or `[0];`) is forbidden because `-fstrict-flex-arrays=3` treats it as a fixed array.
<!-- IF:lowlevel.profile=embedded -->
- Stack budgets per function and per ISR, and the `-fstack-usage` gate:
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md).
<!-- /IF -->

## Hardened libraries

<!-- IF:lowlevel.language=cpp -->
| Build | libc++ `_LIBCPP_HARDENING_MODE=` | libstdc++ | MSVC STL (VS 17.14+, unverified) |
|---|---|---|---|
| Release | `_LIBCPP_HARDENING_MODE_FAST` | `-D_GLIBCXX_ASSERTIONS` | `_MSVC_STL_HARDENING=1` |
| CI test and sanitizer lanes | `_LIBCPP_HARDENING_MODE_EXTENSIVE` | `-D_GLIBCXX_ASSERTIONS` | `_MSVC_STL_HARDENING=1` |
| Local debug | `_LIBCPP_HARDENING_MODE_DEBUG` | `-D_GLIBCXX_ASSERTIONS` | `_MSVC_STL_HARDENING=1` |
| Never in a shipped binary | `_LIBCPP_HARDENING_MODE_NONE` | macro absent | macro absent |

HARD RULE: every shipped hosted C++ binary uses the Release row and MCU firmware keeps ETL checks on; the
only exemption is a whole executable listed as `exe <target>` in `cmake/hotpath.txt`, never a single
translation unit ([build/warnings-and-hardening.md](build/warnings-and-hardening.md) owns the list and flags).

- FAST checks `valid-element-access` and `valid-input-range` in constant time (`[]`, `front`, `back`);
  EXTENSIVE adds null, overlap and deallocation checks; DEBUG adds costly semantic checks; no ABI change.
- Evidence: hardened libc++ fleet-wide at Google cost 0.30 % average CPU, found > 1,000 bugs and cut
  production segfaults by 30 %; OpenSSF measures `_GLIBCXX_ASSERTIONS` at up to 6 %.
- A failed check terminates and is never caught or logged-and-continued (fault path:
  [standards/error-handling.md](standards/error-handling.md)). MCU builds without a hardened hosted
  library use ETL containers with checks routed to the project assert; `ETL_NO_CHECKS` is forbidden.
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
- Hosted glibc builds get `_FORTIFY_SOURCE=3` from the flag catalog linked above; MCU builds do not set
  it, so the explicit checks in this doc are the only guard there.
<!-- /IF -->

<!-- IF:lowlevel.language=cpp -->
## Clang Safe Buffers

- New and modified C++ TUs compile clean under `-Wunsafe-buffer-usage` in the Clang CI lane (pointer
  arithmetic and `[]` on raw pointers are diagnosed).
- Code that cannot migrate yet is fenced by `#pragma clang unsafe_buffer_usage begin`/`end` with a
  debt-ticket comment; CI fails a PR that raises the fence count above `main` (a roadmap metric:
  [security/memory-safety-roadmap.md](security/memory-safety-roadmap.md)).
- A pointer API kept for compatibility is marked `[[clang::unsafe_buffer_usage]]` and gains a
  `std::span` overload for new callers. Repos without a Clang lane enforce the intent with clang-tidy
  `cppcoreguidelines-pro-bounds-pointer-arithmetic` and `cppcoreguidelines-pro-bounds-constant-array-index`.
<!-- /IF -->

## Wire, file and flash buffers

HARD RULE: every length, index, count and offset read from a wire, file or flash buffer is checked
against the bytes remaining before it is used to copy, index or bound a loop.

- A parser is a pure function over the input bytes: no allocation, no recursion, loops bounded by the
  input length, `remaining` tracked by the parser — totals from the caller or the sender are never
  trusted. Frames above a compile-time maximum (`MOD_MAX_FRAME`) are rejected before parsing starts.
- `count * size` and `offset + len` use checked arithmetic
  ([standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md)).
- Multi-byte fields are read with `memcpy` into fixed-width integers, then converted explicitly
  (`std::endian` C++20, `std::byteswap` C++23; C: a project `load_be32()`-style helper).

HARD RULE: a receive buffer is never cast to a struct pointer (`reinterpret_cast`, C cast); wire and
flash structs are filled by `memcpy` and carry `static_assert(sizeof(T) == N)` (`_Static_assert` in
C17); C++ also asserts `std::is_trivially_copyable_v<T>`.

<!-- IF:lowlevel.language=cpp -->
```cpp
[[nodiscard]] app::expected<std::size_t, app::ErrorCode>  // alias: standards/error-handling.md
decode_header(std::span<const std::byte> in, Header& out) noexcept;   // bytes consumed or error
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
/* MOD_OK or a MOD_* code; *consumed = bytes read */
APP_NODISCARD mod_status_t mod_decode_header(bytes_view_t in, mod_header_t* out, size_t* consumed);
```
<!-- /IF -->

- Every parser has a fuzz target ([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)).
<!-- IF:lowlevel.profile=embedded -->
- Attacker model, parser isolation in unprivileged tasks, data minimisation:
  [security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md).
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- Venue codecs (zero-copy decode, no per-message allocation):
  [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md). Price and quantity
  strings become `int64_t` mantissas with no `double` step:
  [standards/numerics-and-time.md](standards/numerics-and-time.md).
<!-- /IF -->

## Anti-patterns

- `void f(const uint8_t* buf)` with no length — add the length or take `std::span`.
- A `std::string_view`/`std::span` member bound to a temporary or a growing container — own the data.
- `printf("%s", sv.data())`, `strlen(sv.data())` — `%.*s` with the size, or a terminated bounded copy.
- `strcpy(` `strcat(` `sprintf(` `vsprintf(` `gets(` `strcpy_s(` `sprintf_s(` — bounded calls + checks.
- `strncpy(dst, src, sizeof dst)` as a string copy; `atoi(` `atof(` `strtok(` — the table above.
- `snprintf(` with an ignored result; `printf(msg)` with a non-literal format — check `n`; use `"%s"`.
- `int buf[n]` (VLA), `alloca(`, `char data[1];` closing a struct — a fixed capacity; `char data[];`.
- `reinterpret_cast<const Header*>(buf` / `(struct hdr*)buf` — `memcpy` decode.
- `memcpy(dst, payload, len_from_wire)` without checks against `remaining` and `sizeof dst` — check both.
- `memset(key, 0, sizeof key)` — `memset_explicit` / `explicit_bzero`.
- `_LIBCPP_HARDENING_MODE_NONE`, or no `_GLIBCXX_ASSERTIONS`, in a release preset — the Release row.
- `#pragma clang unsafe_buffer_usage begin` without a debt-ticket comment — add the ticket or migrate.

## Sources

- C++ Core Guidelines (F.24, I.13, SL.str.2) — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines · SEI CERT C (STR31-C, STR32-C, ERR34-C, FIO21-C, MSC30-C, ENV33-C) — https://cmu-sei.github.io/secure-coding-standards/sei-cert-c-coding-standard/
- WG14 N1967, Field Experience With Annex K — https://www.open-std.org/jtc1/sc22/wg14/www/docs/n1967.htm · cppreference, C23 (`memset_explicit`) — https://en.cppreference.com/w/c/23 · cppreference, `std::inplace_vector` — https://en.cppreference.com/w/cpp/container/inplace_vector
- libc++ Hardening Modes — https://libcxx.llvm.org/Hardening.html · Google Security Blog, Retrofitting spatial safety to hundreds of millions of lines of C++ (2024) — https://security.googleblog.com/2024/11/retrofitting-spatial-safety-to-hundreds.html · Clang, C++ Safe Buffers — https://clang.llvm.org/docs/SafeBuffers.html
- OpenSSF Compiler Options Hardening Guide (rev. 2026-08-20) — https://best.openssf.org/Compiler-Hardening-Guides/Compiler-Options-Hardening-Guide-for-C-and-C++.html · Zephyr RFC #117126, fuzz harnesses for attacker-facing parsers — https://github.com/zephyrproject-rtos/zephyr/issues/117126 · Embedded Template Library — https://github.com/ETLCPP/etl

See also: [standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md) ·
[standards/memory-and-ownership.md](standards/memory-and-ownership.md) ·
[build/warnings-and-hardening.md](build/warnings-and-hardening.md) ·
[quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)
