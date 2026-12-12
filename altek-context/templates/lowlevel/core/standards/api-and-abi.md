# API and ABI

The contract of every surface another build consumes: public headers, symbol visibility and export macros,
the `extern "C"` boundary, ABI-stable types, SemVer with SOVERSION, and deprecation. NOT here: module
internals ([standards/modular-design-c.md](standards/modular-design-c.md),
[standards/modular-design-cpp.md](standards/modular-design-cpp.md)) or wire formats between processes.

## 1. Where each rule applies

| Artifact | Headers §2 | Visibility §3 | C ABI §4 | C++ ABI §5 | Versioning §6 |
|---|---|---|---|---|---|
| Component linked statically into one image (firmware, engine binary) | yes | — | — | — | repository version |
| Shared library (`.so`) on a Linux host, edge device or server | yes | yes | when C or foreign-language consumers exist | yes | SemVer + SOVERSION |
| `dlopen` plugin, foreign-language binding, consumer built by another toolchain | yes | yes | mandatory | forbidden | SemVer + SOVERSION |
| Struct shared by separately linked images (bootloader ↔ application, retained RAM, shared memory) | — | — | layout rules | — | `struct_size` or version field |

## 2. Public headers

- A public header lives in `include/<pkg>/<component>/`
  ([architecture/project-structure.md](architecture/project-structure.md)) and includes only standard
  headers, public headers of its own component and public headers of targets it links `PUBLIC`.
- It declares and does not define: no function body that is neither `inline` nor a template, no mutable
  variable, no `using namespace`; every macro it defines starts with `APP_`.
- A library shipped outside the repository offers one umbrella header `<component>.hpp` (`.h` for C) over
  its fine-grained headers; code inside the repository includes the fine-grained ones (IWYU pragmas:
  [standards/coding-style.md](standards/coding-style.md)).
- Every public declaration has a Doxygen comment
  ([development/documentation.md](development/documentation.md)).
- A header shared by C and C++ is a `.h` wrapped in the `extern "C"` guard of §4; nothing inside needs C++.

HARD RULE: a public header never includes a `src/` header or a header of a dependency linked `PRIVATE`.

## 3. Visibility and export macros

```cmake
# libs/codec/CMakeLists.txt — a shared component (generated include dir wiring: build/cmake.md)
add_library(codec SHARED)
set_target_properties(codec PROPERTIES
  C_VISIBILITY_PRESET hidden  CXX_VISIBILITY_PRESET hidden  VISIBILITY_INLINES_HIDDEN ON
  VERSION ${PROJECT_VERSION}  SOVERSION ${PROJECT_VERSION_MAJOR})
include(GenerateExportHeader)
generate_export_header(codec BASE_NAME APP_CODEC
  EXPORT_FILE_NAME ${CMAKE_CURRENT_BINARY_DIR}/include/app/codec/export.h)
```

HARD RULE: every shared library — and every static library linked into one — compiles with hidden
visibility (`C_VISIBILITY_PRESET`/`CXX_VISIBILITY_PRESET hidden`, `VISIBILITY_INLINES_HIDDEN ON`) and
exports a symbol only through its `generate_export_header()` macro (`APP_CODEC_EXPORT`).

- Hand-written `__attribute__((visibility("default")))` or `__declspec(dllexport)` is forbidden; a static
  build defines `APP_CODEC_STATIC_DEFINE`, which empties the macros. Firmware images need no export macros.
- Every PR diffs the sorted symbol names of `nm -D --defined-only libcodec.so` against the committed
  `docs/abi/codec.exports.txt`; a new or removed export updates that file in the same PR.
- Inline functions and templates in a public header compile into the consumer and stay out of the exported
  ABI (libc++ hides them on purpose); an ABI-stable library puts behaviour behind exported non-template
  functions (T.84).
- Hidden visibility is also a precondition of `-fsanitize=cfi`
  ([build/warnings-and-hardening.md](build/warnings-and-hardening.md)).

## 4. The C ABI (`extern "C"`)

Anything crossing compilers, standard libraries, languages or a `dlopen` boundary is a C-style subset
(I.26); opaque handles and `*_create`/`*_destroy` pairs follow
[standards/modular-design-c.md](standards/modular-design-c.md).

```c
/* <app/codec/codec.h> in libs/codec/include/<pkg>/codec/ — guard per standards/coding-style.md */
#include <stdint.h>
#include <app/codec/export.h>        /* generated: APP_CODEC_EXPORT */
#include <app/common/compiler.h>     /* APP_NODISCARD */
#include <app/common/error_blocks.h> /* APP_BLOCK_CODEC */
#ifdef __cplusplus
extern "C" {
#endif

typedef uint16_t codec_status_t; /* fixed width: an enum type never crosses the C ABI */
enum { CODEC_OK = 0, CODEC_TOO_LARGE = APP_BLOCK_CODEC + 1 }; /* codes: error-handling.md */
typedef struct codec codec_t;                 /* opaque handle */
typedef struct codec_config {
    uint32_t struct_size;                     /* caller sets sizeof(codec_config_t); fields append-only */
    uint32_t max_frame_bytes;
    uint32_t flags;                           /* CODEC_FLAG_* constants, never an enum-typed field */
} codec_config_t;

APP_NODISCARD APP_CODEC_EXPORT codec_status_t codec_create(const codec_config_t* cfg, codec_t** out);
APP_CODEC_EXPORT void codec_destroy(codec_t* codec);
APP_CODEC_EXPORT uint32_t codec_version(void); /* MAJOR << 16 | MINOR << 8 | PATCH */

#ifdef __cplusplus
}
#endif
```

| Crosses the C ABI | Never crosses it |
|---|---|
| fixed-width integers, `size_t`, `bool`, pointers to opaque handles | `std::` types, classes, references, templates, overloads, default arguments |
| status codes: `typedef uint16_t <mod>_status_t` plus constants (Rust side: `#[repr(u16)]`) | enum types as parameter, return type or field — C17 leaves an enum's type to the compiler and `-fshort-enums` changes it |
| pointer + length (`const uint8_t* data, size_t len`); NUL-terminated UTF-8 `const char*` | `long` / `unsigned long` — 32-bit on Windows x64, 64-bit on Linux x86-64 |
| POD structs — frozen forever, or extensible through a first field `uint32_t struct_size` | bit-fields |
| C function pointers taking a `void* user` context | exceptions and `longjmp` ([standards/error-handling.md](standards/error-handling.md)) |

HARD RULE: an API that crosses compilers, standard libraries, languages or a `dlopen` boundary is
`extern "C"` and uses only the left column above.

HARD RULE: every ABI struct pins its layout with `static_assert` / `_Static_assert` on `sizeof` and on each
field's `offsetof`, compiled for every target in CI; a failing assert means a MAJOR bump or a revert.

- Versioned structs: the caller sets `struct_size`; fields are only appended; the library reads a field
  only when `struct_size` covers it and applies the field's default otherwise.
- Memory returns to its allocator: the library frees what it allocates (`codec_destroy`); a consumer never
  calls `free()` on library memory — the two sides may link different allocators.
<!-- IF:lowlevel.rust -->
- A Rust boundary generated with bindgen or cbindgen is a C ABI under this section; tool choice:
  [rust/rust-components.md](rust/rust-components.md).
<!-- /IF -->

<!-- IF:lowlevel.language=cpp -->
## 5. C++ ABI

- A C++ class crosses a shared-library boundary only when every consumer uses the same compiler family,
  standard library and ABI-relevant flags (libstdc++: one `_GLIBCXX_USE_CXX11_ABI` value); otherwise §4.
- An exported class carries its `*_EXPORT` macro and keeps its data behind pImpl (I.27; mechanics:
  [standards/modular-design-cpp.md](standards/modular-design-cpp.md)).
- ABI freeze — each of these is a MAJOR bump: adding, removing or reordering virtual functions; adding,
  removing, reordering or resizing data members of an exported type; moving a function between inline and
  out-of-line; changing a parameter or return type.
- An exception type thrown across a library boundary is exported too — with hidden typeinfo, `catch` by
  type fails; by default no exception crosses ([standards/error-handling.md](standards/error-handling.md)).
- Interference-size constants never size an exported type
  ([standards/data-layout-and-cache.md](standards/data-layout-and-cache.md)).
<!-- /IF -->

## 6. Versioning and deprecation

| Change | API | ABI | Bump |
|---|---|---|---|
| Bug fix, no declaration changed | compatible | compatible | PATCH |
| New function or header; field appended to a `struct_size` struct | compatible | compatible | MINOR |
| Field added to a non-versioned exported struct; virtual function added | compatible | break | MAJOR |
| Symbol removed or renamed; signature changed; published constant or code value changed | break | break | MAJOR |

- SemVer 2.0.0. The version lives once, in `project(<name> VERSION x.y.z)`; `configure_file()` generates
  the `APP_VERSION_MAJOR/_MINOR/_PATCH` macros and the value `<component>_version()` returns.
- `SOVERSION` is MAJOR from 1.0.0 on and `0.<MINOR>` before it (a 0.y.z release may break in any MINOR).
- A consumer of a shared library compares `<component>_version()` with the MAJOR it was compiled against
  at init and refuses to start on a mismatch.
- Deprecation: C++ and C23 mark `[[deprecated("use codec_open2(); removed in 3.0.0")]]`; C17 uses the
  generated `APP_CODEC_DEPRECATED` (it takes no message) plus a Doxygen `@deprecated` naming the
  replacement; the CHANGELOG lists it ([development/documentation.md](development/documentation.md)).
- Release branches run `abidiff` (libabigail) between the last release's `.so` and the candidate; a
  reported break without a MAJOR bump fails the job ([quality/ci-pipeline.md](quality/ci-pipeline.md)).

HARD RULE: `SOVERSION` changes exactly when the ABI breaks — never for an additive release.

HARD RULE: nothing public is removed before one MINOR release has shipped it deprecated, and removal
happens only in a MAJOR release.

## Anti-patterns

- `__attribute__((visibility("default")))`, `__declspec(dllexport)` by hand — the generated `*_EXPORT`.
- A shared library without `CXX_VISIBILITY_PRESET hidden` and `VISIBILITY_INLINES_HIDDEN ON` — set both.
- `std::string`, `std::vector`, `std::function` in an `extern "C"` signature or a plugin interface —
  pointer + length, an opaque handle, a C callback with `void* user`.
- `long`, a bit-field, or an enum type as ABI member, parameter or return — fixed-width integer + constants.
- An extensible ABI struct without `struct_size`, or any ABI struct without layout `static_assert`s.
- A `src/` header or a `PRIVATE` dependency's header included from a public header — forward-declare, or
  link the dependency `PUBLIC` deliberately.
- `free(` on memory a library returned — the library's `*_destroy` / `*_free`.
- A missing `SOVERSION`, or a SOVERSION bump in an additive release — §6.
- A function removed with no release that marked it deprecated — deprecate first.

## Sources

- CMake, GenerateExportHeader — https://cmake.org/cmake/help/latest/module/GenerateExportHeader.html
- CMake, Importing and Exporting Guide — https://cmake.org/cmake/help/latest/guide/importing-exporting/index.html
- U. Drepper, How To Write Shared Libraries — https://www.akkadia.org/drepper/dsohowto.pdf
- libc++, Symbol Visibility Macros — https://libcxx.llvm.org/DesignDocs/VisibilityMacros.html
- C++ Core Guidelines (I.26, I.27, T.84) — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines
- Semantic Versioning 2.0.0 — https://semver.org/
- MongoDB C++ Driver, ABI versioning — https://www.mongodb.com/docs/languages/cpp/cpp-driver/current/api-abi-versioning/abi-versioning/
- M. Hanwell, PIMPL, Stability and C++ Libraries — https://cryos.net/2023/04/pimpl-stability-and-c-libraries/
- KDE, Binary Compatibility Issues With C++ (further reading) — https://community.kde.org/Policies/Binary_Compatibility_Issues_With_C%2B%2B

See also: [standards/modular-design-c.md](standards/modular-design-c.md) ·
[standards/modular-design-cpp.md](standards/modular-design-cpp.md) ·
[standards/error-handling.md](standards/error-handling.md) · [build/cmake.md](build/cmake.md) ·
[architecture/project-structure.md](architecture/project-structure.md) ·
[development/documentation.md](development/documentation.md)
