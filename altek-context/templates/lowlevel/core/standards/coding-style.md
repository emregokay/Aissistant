# Coding Style

The single style contract for C and C++ in {{PROJECT_NAME}}: formatting, naming, headers and includes,
comments, function size and macros — enforced by pinned tools, never argued in review. NOT here: the
`.clang-tidy` check list and suppression policy ([quality/static-analysis.md](quality/static-analysis.md)),
file naming and length ([architecture/project-structure.md](architecture/project-structure.md)), the full
config files ([examples/tooling-configs.md](examples/tooling-configs.md)).

## 1. Tools and pins

| Artifact | Enforces | Pin and gate |
|---|---|---|
| `.clang-format` (repo root) | layout, include order | clang-format 23 (LLVM 23.1.2, 2026-09-22); CI runs `clang-format --dry-run -Werror` on changed files |
| `.editorconfig` (repo root) | every file type: `root = true`; `[*]` `charset = utf-8`, `end_of_line = lf`, `insert_final_newline = true`, `trim_trailing_whitespace = true`, `indent_style = space`, `indent_size = 4`; `[*.{json,yml,yaml}]` `indent_size = 2`; `[Makefile]` `indent_style = tab` | editors; C/C++ re-checked by clang-format |
| `.clang-tidy` `CheckOptions` | naming (§3), function size (§6) | clang-tidy 23; zero new findings per PR — [quality/static-analysis.md](quality/static-analysis.md) |
| `misc-include-cleaner`, include-what-you-use | include hygiene (§4) | include-cleaner on every PR; IWYU 0.26 weekly, run with the Clang major it is built against (22) |
| `.pre-commit-config.yaml` | format and tidy before each commit | cpp-linter-hooks 1.6.0 with `--version=23`, the CI version |
| CMake formatter | `CMakeLists.txt`, `*.cmake` | `gersemi` or `cmake-format` — one per repo, same pinned version in pre-commit and CI |

HARD RULE: layout is what the pinned clang-format emits — a diff that `clang-format --dry-run -Werror` rejects
never merges, and a layout disagreement is settled by a PR to `.clang-format`, not in review.

## 2. Formatting

| `.clang-format` key | Value |
|---|---|
| `BasedOnStyle` | `LLVM` (`Google` allowed) — one base per repo |
| `ColumnLimit` | `100`, for code and comments |
| `IndentWidth` · `UseTab` | `4` · `Never` |
| `PointerAlignment` | `Left` — `T* p`, `T& r`, in C and C++ |
| `InsertBraces` | `true` — every `if`, `else`, `for`, `while` and `do` body is a braced block |
| `InsertNewlineAtEOF` | `true` |
| `SortIncludes` · `IncludeBlocks` | `CaseSensitive` · `Regroup`, with the five `IncludeCategories` of §4 |
| `// clang-format off` regions | tables and register maps only: ≤ 30 lines, the reason on the same line (`// clang-format off: register map`), closed by `// clang-format on` |
| Nested `.clang-format` | only `external/.clang-format` (`DisableFormat: true`, `SortIncludes: Never`) — vendored code keeps its upstream layout ([build/dependencies.md](build/dependencies.md)) |

## 3. Naming

| Entity | C++ | C | `readability-identifier-naming.<key>` |
|---|---|---|---|
| Namespace | `lower_snake` (`app::net`) | — | `NamespaceCase: lower_case` |
| Class, struct, enum, type alias, concept, template parameter | `PascalCase` | `<mod>_<name>_t`, typedef of `struct <mod>_<name>` | `ClassCase`, `StructCase`, `EnumCase`, `TypeAliasCase`, `TemplateParameterCase: CamelCase`; C: `TypedefSuffix: _t` |
| Function, member function | `lower_snake` | `<mod>_<verb>[_<object>]` (`uart_sink_write`) | `FunctionCase`, `MethodCase: lower_case` |
| Variable, parameter, public field | `lower_snake` | `lower_snake` | `VariableCase`, `ParameterCase`, `MemberCase: lower_case` |
| Private / protected data member | `lower_snake_` (trailing `_`; a repo already on `m_` keeps `m_`) | — | `PrivateMemberSuffix`, `ProtectedMemberSuffix: _` |
| `constexpr` or namespace-scope constant | `kPascalCase` | enum constant or macro | `ConstexprVariableCase: CamelCase`, `ConstexprVariablePrefix: k` |
| Enumerator | `kPascalCase` — never ALL_CAPS (Core Guidelines Enum.5) | `<MOD>_UPPER_SNAKE` (`FRAME_TRUNCATED`) | `ScopedEnumConstantCase: CamelCase` + prefix `k`; C: `EnumConstantCase: UPPER_CASE` |
| Macro | `APP_UPPER_SNAKE` | `<MOD>_UPPER_SNAKE`; project-wide `APP_` | `MacroDefinitionCase: UPPER_CASE` |
| Integer holding a physical quantity | unit suffix: `deadline_ns`, `timeout_ms`, `len_bytes` (a `std::chrono` type carries the unit instead) | same | review |

- `<mod>` is the module prefix of [standards/modular-design-c.md](standards/modular-design-c.md); `app` /
  `APP_` stand in for the project's short name (PROJECT_MAP). A mixed C/C++ repo sets the C column in a
  `.clang-tidy` with `InheritParentConfig: true` in each C component; reserved names fail
  `bugprone-reserved-identifier`.

HARD RULE: every new identifier is English and matches the table — a naming finding on a changed
line fails the PR; renaming existing identifiers happens in a separate rename-only PR.

## 4. Headers and includes

<!-- IF:lowlevel.safety_standard in (misra-c, misra-cpp) -->
HARD RULE: every header uses an `#ifndef`/`#define`/`#endif` guard `APP_<PATH>_<FILE>_H` (`_HPP` in C++)
to meet MISRA C Dir 4.10 without a compiler extension — `#pragma once` never appears:
`git grep -l '#pragma once' -- '*.h' '*.hpp' ':!external'` is empty.
<!-- /IF -->
<!-- IF:lowlevel.safety_standard in (cert, core-guidelines, none) -->
HARD RULE: every header's first directive is `#pragma once` and no `#ifndef` include guard exists —
`git grep -L '#pragma once' -- '*.h' '*.hpp' ':!external'` prints nothing.
<!-- /IF -->

| Rule | Contract |
|---|---|
| Self-contained | every header compiles alone: its own `.c`/`.cpp` includes it first (SF.5), and the `ci` preset compiles each public header alone (`CMAKE_VERIFY_INTERFACE_HEADER_SETS`, [build/cmake.md](build/cmake.md)) |
| Paths | public project headers `<app/<component>/<file>.hpp>` (`app` = the `<pkg>` directory under the component's `include/`); private headers `"<file>.hpp"` from the component's `src/`; third-party, SDK and system headers `<...>`; no `#include "../` |
| Include what you use | a file includes the header that declares each name it uses; relying on a transitive include is a `misc-include-cleaner` error |
| Forward declarations | own-project types used only by pointer or reference in a header are forward-declared; nothing is declared into `namespace std` (undefined behaviour) — include `<iosfwd>`-style headers |
| Header contents | declarations, `inline` and `constexpr` functions, templates; no `using namespace` (SF.7); no non-`inline` definition with external linkage |
| C objects | no object definition in a header (MISRA C:2025 Rule 8.18), no external declaration in a `.c` file (Rule 8.19); which objects may exist: [standards/modular-design-c.md](standards/modular-design-c.md) |
| C library from C++ | `<cstdint>`, `<cstring>` — never `<stdint.h>` in a `.cpp` (`modernize-deprecated-headers`) |
| C header used by C++ | carries the `extern "C"` wrapper of [standards/api-and-abi.md](standards/api-and-abi.md) |
| IWYU pragmas | umbrella header `// IWYU pragma: export`; include kept for a side effect `// IWYU pragma: keep`; internal header `// IWYU pragma: private, include <app/<component>/<public>.hpp>`; no `no_include` (include-cleaner ignores it) |
| IWYU run | weekly `iwyu` preset with `CMAKE_CXX_INCLUDE_WHAT_YOU_USE` = `include-what-you-use;-Xiwyu;--mapping_file=${sourceDir}/tools/iwyu.imp`; its findings land in one PR |

| `IncludeCategories` priority | Example |
|---|---|
| 1 · the file's own header | `<app/net/codec.hpp>` in `codec.cpp` |
| 2 · project headers | `<app/net/frame.hpp>`, private `"frame_internal.hpp"` |
| 3 · third-party and SDK headers | `<fmt/format.h>`, `<gtest/gtest.h>`, `<zephyr/kernel.h>` |
| 4 · C++ standard library | `<span>`, `<cstdint>` |
| 5 · C standard library and OS | `<stdint.h>` (C files), `<sys/socket.h>` |

<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/net/include/<pkg>/net/codec.hpp — guard (§4), includes, forward declaration, comment (§5)
#pragma once  // MISRA repos: the #ifndef guard of §4 instead
#include <cstddef>
#include <span>

namespace app::net {
inline constexpr std::size_t kMaxWireSize = 1500;  // bytes: one Ethernet MTU
struct Frame;  // used by reference only: forward-declared, not included
/**
 * @brief Writes the wire form of @p frame into @p out.
 * @param[in]  frame a validated frame; not retained after the call
 * @param[out] out   destination buffer
 * @return bytes written, 1..kMaxWireSize
 * @pre `out.size() >= kMaxWireSize`
 * @par Thread safety
 *   any thread
 */
[[nodiscard]] std::size_t encode_frame(const Frame& frame, std::span<std::byte> out) noexcept;
}  // namespace app::net
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
/* include/<pkg>/uart_sink.h (single-component library) — guard (§4), includes, opaque type, comment */
#pragma once /* MISRA repos: the #ifndef APP_UART_SINK_H guard of §4 instead */
#include <stddef.h>
#include <stdint.h>
#include <app/common/compiler.h>     /* APP_NODISCARD */
#include <app/common/error_blocks.h> /* APP_BLOCK_UART_SINK */
typedef struct uart_sink uart_sink_t;
typedef enum { UART_SINK_OK = 0, UART_SINK_RING_FULL = APP_BLOCK_UART_SINK + 1 } uart_sink_status_t;
/**
 * @brief Copies @p len bytes into the transmit ring of @p sink.
 * @param[in] sink handle from uart_sink_create()
 * @param[in] data bytes to send; not retained after the call
 * @param[in] len  1..UART_SINK_MAX_WRITE
 * @retval UART_SINK_OK        bytes queued
 * @retval UART_SINK_RING_FULL ring full; nothing queued
 * @par Thread safety
 *   task or ISR
 */
APP_NODISCARD uart_sink_status_t uart_sink_write(uart_sink_t* sink, const uint8_t* data, size_t len);
```
<!-- /IF -->

## 5. Comments

- API comments are Doxygen `/** … */` blocks on the declaration; the required commands (`@brief`,
  `@param`, `@retval`, `@pre`, `@par Thread safety`, `@deprecated`) are owned by
  [development/documentation.md](development/documentation.md).
- Implementation comments state why — a constraint, a measured number, a datasheet section;
  commented-out code is deleted.
- `TODO(<issue-id>): <action>` is the only marker —
  `git grep -nE 'TODO([^(]|$)|FIXME|XXX' -- '*.[ch]' '*.[ch]pp' ':!external'` prints nothing.

## 6. Function size and complexity

| Metric | Limit | `CheckOptions` key |
|---|---|---|
| Function length | ≤ 60 lines on `mcu-*` targets (Power of 10 rule 4); ≤ 80 lines elsewhere | `readability-function-size.LineThreshold` |
| Cyclomatic complexity | ≤ 15 per function | `readability-function-size.BranchThreshold: 15` as the mechanical proxy (it counts control statements, not `case` labels or `&&`/`||`); review applies the full count |
| Cognitive complexity | ≤ 25 per function | `readability-function-cognitive-complexity.Threshold: 25` |

- A table-driven protocol decoder `switch` may reach cyclomatic 20 (JSF AV rule 3 ceiling) with the reason in
  a comment above it; no other exemption exists.

## 7. Macros

- Allowed macros: include guards (MISRA repos), object-like switches `APP_CONFIG_<NAME>` set by the build,
  export and deprecation macros ([standards/api-and-abi.md](standards/api-and-abi.md)), assertion macros
  ([standards/error-handling.md](standards/error-handling.md)) and wrappers over the logging library.
- Every macro expands to one complete expression or statement (`do { … } while (0)`), each parameter use
  parenthesized; on hosted targets `##` and variadic definitions stay inside the logging and assert wrappers.

HARD RULE: no function-like macro where an `inline`, `constexpr` or template function works — `#define MAX(`,
`#define MIN(` and `#define SQUARE(` style helpers are forbidden.

<!-- IF:lowlevel.target in (mcu-baremetal, mcu-rtos) -->
HARD RULE: no macro defined in this repo uses token pasting `##`, a variadic list (`...`, `__VA_ARGS__`) or
recursion — Power of 10 rule 8, including assertion and logging wrappers.
<!-- /IF -->

## Anti-patterns

- `// clang-format off` without a reason or spanning > 30 lines — add the reason, shrink the region.
- A nested `.clang-format` outside `external/`, or per-directory `ColumnLimit`/`IndentWidth` — one root file.
- `#pragma once` and `#ifndef …_H` guards in one repo — the one style of §4.
- `#include "../`; `using namespace` in a `.h`/`.hpp`; `<stdint.h>` in a `.cpp` — include-root paths,
  qualified names, `<cstdint>`.
- `namespace std {` in project code — include the standard header (`<iosfwd>`).
- `#define _APP_X_H`, `__helper(`, `_Foo` — reserved identifiers; drop the underscores.
- `enum class Mode { FAST, SLOW }` — `kFast`, `kSlow`.
- Bare `TODO`/`FIXME`/`XXX`, blocks of commented-out code — `TODO(<issue-id>):`, delete dead code.

## Sources

- Clang-Format Style Options — https://clang.llvm.org/docs/ClangFormatStyleOptions.html · C++ Core Guidelines (SF.5, SF.7, Enum.5) — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines
- Clang-Tidy (`CheckOptions`, `InheritParentConfig`, `NOLINT`) — https://clang.llvm.org/extra/clang-tidy/ · checks list — https://clang.llvm.org/extra/clang-tidy/checks/list.html · cognitive complexity — https://clang.llvm.org/extra/clang-tidy/checks/readability/function-cognitive-complexity.html
- include-what-you-use — https://github.com/include-what-you-use/include-what-you-use · clangd Include Cleaner — https://clangd.llvm.org/design/include-cleaner
- EditorConfig — https://editorconfig.org/ · cpp-linter-hooks — https://github.com/cpp-linter/cpp-linter-hooks · LLVM releases (llvmorg-23.1.2) — https://github.com/llvm/llvm-project/releases
- MISRA C — https://misra.org.uk/misra-c/ · LDRA, MISRA C:2025 changes — https://ldra.com/ldra-blog/misra-c-2025-the-whys-and-wherefores-of-whats-new/ · Holzmann, The Power of Ten — https://spinroot.com/gerard/pdf/P10.pdf · JSF AV C++ — https://www.stroustrup.com/JSF-AV-rules.pdf

See also: [examples/tooling-configs.md](examples/tooling-configs.md) ·
[quality/static-analysis.md](quality/static-analysis.md) ·
[architecture/project-structure.md](architecture/project-structure.md) ·
[development/documentation.md](development/documentation.md)
