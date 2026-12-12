# Modular Design in C++

How C++ components expose and bind behaviour: interfaces, concepts, policies, `std::variant`, pImpl, type
erasure, modules and header-only code. NOT here: layers, ports and the composition root
([architecture/architecture.md](architecture/architecture.md)), C modules
([standards/modular-design-c.md](standards/modular-design-c.md)), a library's exported surface
([standards/api-and-abi.md](standards/api-and-abi.md)).

## 1. Choose the mechanism

| Need | Use | Avoid |
|---|---|---|
| Implementation picked at boot (adapter, board variant, plugin); an owner holding mixed types | abstract interface (§2) | template parameters threaded through every layer |
| Implementation fixed at compile time: codecs, drivers, strategies, per-event paths | concept-constrained template, ≤ 3 policies (§3) | a `virtual` call per event, runtime flags |
| Closed set of alternatives: message kinds, commands, states | `std::variant` + `std::visit` (§4) | a class hierarchy plus downcasts |
| Exported class with an ABI promise; a vendor or OS header to hide | pImpl (§5) | pImpl on value types |
| Callback | template parameter › `function_ref` › `inplace_function<Sig, 32>` (§6) | `std::function` on per-event paths |

Per-event code (every tick, sample, message or interrupt-driven call) binds statically. When one binary runs
≥ 2 implementations there (live and paper, board and simulator), the composition root picks once between
instantiations — `Pipeline<LiveSource>` or `Pipeline<ReplaySource>` — and every call inside is direct.

<!-- IF:lowlevel.profile=trading -->
Hot-path bans and their grep gate: [standards/hot-path-discipline.md](standards/hot-path-discipline.md).
<!-- /IF -->

## 2. Abstract interfaces

```cpp
class Sink {  // namespace app::ports — bound at boot, consumers hold app::ports::Sink&
 public:
  Sink(const Sink&) = delete;  Sink& operator=(const Sink&) = delete;  // C.67; moves suppressed too
  [[nodiscard]] virtual app::expected<std::size_t, app::ErrorCode>
  write(std::span<const std::byte> data) noexcept = 0;
 protected:
  Sink() = default;  ~Sink() = default;  // C.35: nobody deletes through the port
};
```

HARD RULE: an interface class has no data members and no function bodies besides its defaulted special
members; every operation is pure virtual (C.121); the destructor is protected and non-virtual, or public and
virtual when an owner deletes through the interface (C.35).

- The composition root owns adapters by concrete type and hands out `Interface&`
  ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)).
- Interfaces are empty abstract classes, one per role (I.25); a class inherits interfaces only — code shared
  by two implementations is a member or a free function, never an implementation base class (C.129).
- A consumer never downcasts a port to its adapter (`dynamic_cast`, `static_cast<Adapter&>`); a missing
  operation is added to the port; RTTI policy: [standards/error-handling.md](standards/error-handling.md).
- A class whose construction can fail has a private constructor and a `static app::expected<T,
  app::ErrorCode> create(const Config&) noexcept` factory that validates first, so a `-fno-exceptions`
  build never holds a half-built object ([standards/error-handling.md](standards/error-handling.md)).

## 3. Concepts, CRTP and policies

```cpp
template <class T>  // namespace app::ports — the same port as a compile-time contract
concept ByteSink = requires(T& sink, std::span<const std::byte> data) {
  { sink.write(data) } noexcept -> std::same_as<app::expected<std::size_t, app::ErrorCode>>;
};
template <app::ports::ByteSink S>
[[nodiscard]] app::expected<std::size_t, app::ErrorCode> encode(S& sink, const Frame& frame) noexcept;
static_assert(app::ports::ByteSink<app::adapters::UartSink>);  // beside UartSink's definition
```

HARD RULE: a template parameter that stands for a component — sink, clock, codec, policy, strategy,
adapter — is constrained by a named concept (T.10); an unconstrained `class T` for a component fails review.

- Every type written to model a concept carries `static_assert(Concept<Type>)` beside its definition, so a
  broken contract fails where the type is written, not at a distant instantiation.
- Standard concepts come first — `std::integral`, `std::invocable<F, Args...>`, `std::ranges::range` (T.11);
  a project concept lives in the `ports` component beside the interface it mirrors.
- CRTP is for mixins only — a base supplying an algorithm that calls hooks of the derived class; the base
  constructor is private with `friend Derived` (`bugprone-crtp-constructor-accessibility`). C++23 builds
  replace the CRTP cast with an explicit object parameter (`void run(this auto& self)`).
- Members of a class template that do not depend on its parameters move to a non-template base or to free
  functions (T.62), so each instantiation adds only type-specific code.
- A class takes ≤ 3 policy parameters (allocator, lock, clock, sink), each concept-constrained with a
  documented default — a 4th means a second responsibility: split the class. Empty policies are
  `[[no_unique_address]]` members (MSVC: `[[msvc::no_unique_address]]`); the combination is one root alias.
<!-- IF:lowlevel.profile=embedded -->
- Every instantiation costs flash: a change that adds instantiations re-checks the linker map budget
  ([standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md)).
<!-- /IF -->

## 4. Closed sets: `std::variant`

```cpp
using Command = std::variant<Start, Stop, SetRate>;
template <class... F> struct Overloaded : F... { using F::operator()...; };
template <class... F> Overloaded(F...) -> Overloaded<F...>;
[[nodiscard]] State apply(State s, const Command& cmd) noexcept {
  std::visit(Overloaded{[&](const Start&) { s.running = true; }, [&](const Stop&) { s.running = false; },
                        [&](const SetRate& r) { s.rate_hz = r.hz; }}, cmd);
  return s;
}
```

- A closed set of alternatives is one `std::variant` handled by `std::visit` over an overload set, so an
  unhandled alternative fails to compile; a `switch` on `index()` needs
  `static_assert(std::variant_size_v<V> == N)` beside it.
- `std::get<T>(v)` is test-only (it throws `std::bad_variant_access`); product code uses `std::get_if`.
- Variant or interface on a profiled loop: decide by benchmark — results go both ways (one measured
  `std::visit` 20 % slower on a single-type vector;
  [quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)).

## 5. pImpl

```cpp
class APP_CODEC_EXPORT Session {  // exported with an ABI promise; not copyable, not movable
 public:
  explicit Session(const SessionConfig& cfg);
  ~Session();  // "= default" in session.cpp, where Impl is complete
  [[nodiscard]] app::expected<void, app::ErrorCode> open() noexcept;
 private:
  struct Impl;  std::unique_ptr<Impl> impl_;
};
```

HARD RULE: pImpl appears only in a class exported from a shared library with an ABI promise (I.27) or in a
class that hides a vendor, OS or SDK header from its consumers — never in a value type or a per-event type.
<!-- IF:lowlevel.profile=embedded -->
- `Impl` is created during init only, or taken from a static pool
  ([standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md)).
<!-- /IF -->

## 6. Callbacks and type erasure

| Callable | Owns the target | Allocates | Use for |
|---|---|---|---|
| template parameter constrained by `std::invocable` | — | never | the default |
| `app::function_ref<Sig>` (C++26 `std::function_ref`, P0792R14) | no | never | callbacks through a non-template API |
| `inplace_function<Sig, 32>` (SG14 design, 32-byte buffer) | yes | never — an oversized capture fails to compile | callbacks stored on per-event paths |
| `std::function<Sig>` | yes | may — a 24-byte capture already called `operator new` in a measured library | cold paths: startup, config, CLI, tests |

- Templates come before type erasure (T.49); erase a type only where the API must stay non-template.
- `std::function_ref` ships in libstdc++ with GCC 16; cppreference lists libc++ 24, unreleased in 2026-09.
  Code names `app::function_ref` — one alias header that switches on `__cpp_lib_function_ref` and falls
  back to `tl::function_ref` ([standards/language-editions.md](standards/language-editions.md)).

HARD RULE: a `function_ref` is a parameter only — never a data member, container element or lambda
capture; it does not own the callable and dangles once the call returns.

## 7. C++20 modules

| Gate (2026) | Named modules | `import std;` |
|---|---|---|
| CMake | ≥ 3.28 | behind `CMAKE_EXPERIMENTAL_CXX_IMPORT_STD` (still in 4.4) |
| Generator | Ninja ≥ 1.11, Visual Studio 17 2022 / 18 2026 | Ninja only |
| GCC · Clang · MSVC | ≥ 14 · ≥ 16 · ≥ 14.34 | ≥ 15 · ≥ 18.1.2 · ≥ 14.36 |
| Kit decision | not adopted by default; a leaf library may use them when every compiler, clang-tidy and IDE in the matrix qualifies, recorded in an ADR | forbidden in shipped code |

HARD RULE: `import std;` never appears in shipped code, and `export module` appears only in a leaf library
admitted by an ADR ([development/documentation.md](development/documentation.md)).

- Default: headers, plus precompiled headers where build time needs them ([build/cmake.md](build/cmake.md));
  the decision is revisited at each yearly toolchain upgrade. Reason: the ecosystem is thin (fmt 12.2 ships
  a module, Boost a prototype, Abseil, Folly and Catch2 none) and IDE support is experimental in 2026.
- A translation unit that includes and imports the same library puts every `#include` before the `import`.

## 8. Header-only code

- Header-only suits templates, `constexpr`/`consteval` functions, concepts and value types whose functions
  are all `inline` or templates; third-party header-only libraries are pinned per
  [build/dependencies.md](build/dependencies.md).
- OS, vendor-SDK or HAL includes, mutable state and ABI-stable library code live in a `.cpp`.
- A non-template function defined in a header is `inline`; a namespace-scope constant is `inline constexpr`;
  a header holds no `static` function and no unnamed namespace (SF.21, `misc-definitions-in-headers`).
- Trace build-time regressions with Clang `-ftime-trace`; fix them by moving non-template code into a `.cpp`
  or by `extern template` for the known instantiations.

## Anti-patterns

- `virtual` on a function called per tick, sample or message — a constrained template or `std::variant`.
- `template <typename T>` / `template <class T>` for a component — a named concept + `static_assert`.
- `dynamic_cast<` / `static_cast<…Adapter&>` on a port — extend the port.
- A `std::function<` member in a per-event type — a template, `app::function_ref` or `inplace_function`.
- `std::get<` on a variant in product code — `std::get_if`; a 4th policy parameter — split the class.
- `std::unique_ptr<Impl>` in a value type or a per-message type — plain members.
- `static` functions, `namespace {` or non-`inline` definitions in a `.hpp` — `inline`, or the `.cpp`.

## Sources

- C++ Core Guidelines (I.25, I.27, C.35, C.67, C.121, C.129, T.10, T.11, T.49, T.62, SF.21) — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines
- cmake-cxxmodules(7) — https://cmake.org/cmake/help/latest/manual/cmake-cxxmodules.7.html
- M. Ropert, Can we finally use C++ Modules in 2026? — https://mropert.github.io/2026/04/13/modules_in_2026/ · wrocpp, C++ modules in 2026 — https://wrocpp.github.io/posts/modules-2026/
- P0792R14, function_ref — https://www.open-std.org/jtc1/sc22/wg21/docs/papers/2023/p0792r14.html · cppreference, C++26 compiler support — https://en.cppreference.com/w/cpp/compiler_support/26
- C++ Stories, Runtime Polymorphism with std::variant and std::visit — https://www.cppstories.com/2020/04/variant-virtual-polymorphism.html/ · Modernes C++, C++23: Syntactic Sugar with Deducing This — https://www.modernescpp.com/index.php/c23-syntactic-sugar-with-deducing-this/
- M. Hanwell, PIMPL, Stability and C++ Libraries — https://cryos.net/2023/04/pimpl-stability-and-c-libraries/ · Clang-Tidy checks list — https://clang.llvm.org/extra/clang-tidy/checks/list.html
- Carl Cook, When a Microsecond Is an Eternity (CppCon 2017) — https://github.com/CppCon/CppCon2017/blob/master/Presentations/When%20a%20Microsecond%20Is%20an%20Eternity/When%20a%20Microsecond%20Is%20an%20Eternity%20-%20Carl%20Cook%20-%20CppCon%202017.pdf

See also: [architecture/architecture.md](architecture/architecture.md) ·
[standards/modular-design-c.md](standards/modular-design-c.md) ·
[standards/api-and-abi.md](standards/api-and-abi.md) ·
[standards/functional-style.md](standards/functional-style.md) ·
[examples/cpp-static-polymorphism-and-expected.md](examples/cpp-static-polymorphism-and-expected.md)
