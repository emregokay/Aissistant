# Rust components

When a component of {{PROJECT_NAME}} is written in Rust, how the Rust toolchain is pinned and gated, and the
contract of every C/C++ ↔ Rust boundary. NOT here: which components the memory-safety roadmap nominates
([security/memory-safety-roadmap.md](security/memory-safety-roadmap.md)) and the C header and ABI conventions
([standards/api-and-abi.md](standards/api-and-abi.md)).

## 1. When a component is Rust

The roadmap names the candidates — new network-facing parsers first; this table decides. Rust is chosen only
when every row holds, recorded in an ADR ([development/documentation.md](development/documentation.md)).

| # | Criterion | Evidence in the ADR |
|---|---|---|
| 1 | a new component, or a rewrite listed in the memory-safety roadmap | roadmap row |
| 2 | no hard dependency on a C++-only SDK, venue API, kernel-bypass library or FPGA toolchain | dependency list |
| 3 | off the order-execution and ISR hot paths — unless the team has shipped Rust on such a path before and the Rust variant meets the same wire-to-wire or timing harness within the p99 budget | harness report |
| 4 | every target triple is Rust Tier 1 or Tier 2, or Ferrocene-qualified for a certified image | target list |
| 5 | every performance claim comes from this repository's own harness | benchmark output |

- Otherwise the component stays C/C++; a new C/C++ component that may gain Rust callers exposes a C ABI.
- Published ratios ("Rust at 98.7 % of C++", "C++ 15–20 % faster") state no methodology and are never
  evidence; a production operator of hybrid Rust/C++ services reports comparable performance and a choice
  driven by ecosystem and team.

HARD RULE: a Rust crate lands only with an accepted ADR that answers all five rows.

## 2. Toolchain and workspace

| Item | Rule |
|---|---|
| Toolchain | `rust-toolchain.toml` at the root pins the exact release — Rust 1.98.1 (2026-09-03) — with components `clippy`, `rustfmt`, `llvm-tools`; a bump is its own PR with every gate green |
| Edition | `2024` (stable since Rust 1.85, 2025-02) for every crate |
| Crate | one crate per component at `libs/<component>/` (`Cargo.toml`, `src/`, `tests/`, `benches/`) under [architecture/project-structure.md](architecture/project-structure.md), with the Cargo mapping: unit tests are `#[cfg(test)]` modules beside the code (compiled only by `cargo test`, never into a product), benchmarks sit in the crate's `benches/` |
| Workspace | one root `Cargo.toml` lists every crate; each crate sets `edition.workspace = true` and `[lints] workspace = true` |
| Lock | one root `Cargo.lock`, committed; every CI cargo command passes `--locked` |
| Output | `.cargo/config.toml` sets `[build] target-dir = "build/cargo"` — no `target/` outside `build/` |
| Third-party crates | crates.io or its mirror, vetted by `cargo deny` (§5); acquisition [build/dependencies.md](build/dependencies.md), SBOM [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) |

HARD RULE: `rust-toolchain.toml` names an exact release — the `stable`, `beta` and `nightly` channels are
forbidden — and CI builds only from the committed `Cargo.lock` (`--locked`).

```toml
# Cargo.toml (repository root)
[workspace]
members = ["libs/frame"]
resolver = "3"
[workspace.package]
edition = "2024"
[workspace.lints.rust]
unsafe_op_in_unsafe_fn = "deny"
[workspace.lints.clippy]
unwrap_used = "deny"                      # clippy.toml: allow-unwrap-in-tests = true
expect_used = "deny"                      # clippy.toml: allow-expect-in-tests = true
allow_attributes_without_reason = "deny"  # suppress only with #[expect(<lint>, reason = "…")]
[profile.dev]
panic = "abort"
[profile.release]
panic = "abort"
```

## 3. Interop tools and build integration

| Need | Tool — version (date) | Rule |
|---|---|---|
| crate → CMake target | Corrosion 0.6.1 (2026-01-17), CMake ≥ 3.22 | one `corrosion_import_crate(… LOCKED)` in the top-level `CMakeLists.txt`; the imported target carries `ARCH_LAYER` like any component |
| Rust ↔ C++, typed, both directions (C++ repositories; a C repository uses the two rows below) | CXX 1.0.202 (2026-09-12) | no official CMake recipe: the `cxxbridge` step is a documented `add_custom_command` writing into `build/`; `cxxbridge-cmd` pinned to the `cxx` crate version |
| Rust calls an existing C header | bindgen 0.73.2 (date unverified) | runs in `build.rs` into `OUT_DIR`; C headers only (C++ input is best-effort); generated layout tests stay on |
| C/C++ calls a Rust crate | cbindgen 0.29.4 (date unverified) | header generated into `build/` from a committed `cbindgen.toml`; exported items carry no generics and no trait objects |

```cmake
# CMakeLists.txt (top level); Corrosion itself is pinned per build/dependencies.md
corrosion_import_crate(MANIFEST_PATH Cargo.toml CRATES frame CRATE_TYPES staticlib LOCKED)
set_target_properties(frame PROPERTIES ARCH_LAYER platform)   # a codec (architecture/architecture.md)
target_link_libraries(<consumer> PRIVATE frame)
```

## 4. Boundary contract

| Rule | Value |
|---|---|
| Interop module | one per crate — `src/ffi.rs` (C ABI) or `src/bridge.rs` (CXX) — the only module with `#[allow(unsafe_code, reason = "…")]`; it converts and delegates, logic lives in safe modules |
| Types | `#[repr(C)]` structs, fixed-width integers, `bool`, raw pointer + `usize` length; through CXX also shared structs, `&[u8]`, `rust::Str`, `rust::Slice` |
| Layout pin | each `#[repr(C)]` struct asserts `size_of`/`align_of` in Rust (`const _: () = assert!(…)`) and the same numbers with `static_assert` (C++) / `_Static_assert` (C) on the consumer side |
| Status codes | the component's `<PREFIX>_<CAUSE>` codes ([standards/error-handling.md](standards/error-handling.md)) as a `#[repr(u16)]` enum; C sees `typedef uint16_t <mod>_status_t` plus the constants, because a C `enum` has an implementation-defined size; C++ sees `enum class : std::uint16_t` |
| Enums from C/C++ | arrive as the fixed-width integer and pass a validating `TryFrom` ([standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md)) |
| Preconditions | a null pointer or `len > isize::MAX` from the caller is a contract violation handled by the assertion policy of [standards/error-handling.md](standards/error-handling.md): `assert!` → panic → abort where checks stay on, `debug_assert!` on a trading hot path |
| CXX errors | bridge functions return status values, never `Result<T>` — CXX raises an `Err` as a `rust::Error` C++ exception |
| Ownership | a Rust-allocated object is released only by the crate's `<mod>_destroy` ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)) |
| Threads | an exported handle names its owning thread in the header comment; a type that is not `Send` never leaves that thread |

HARD RULE: `unsafe` appears only in an interop module or a named HAL crate — a crate with an interop module
has `#![deny(unsafe_code)]` at its root and the allow on that module alone, every other crate root has
`#![forbid(unsafe_code)]` — and each `unsafe` block follows a `// SAFETY:` comment naming its invariant.

HARD RULE: no Rust-only type crosses a C ABI — `String`, `Vec`, `&str`, slices, `Box`, trait objects,
generics and Rust `enum` parameters never appear in an `extern "C"` signature.

HARD RULE: no panic crosses the boundary: the workspace `dev` and `release` profiles of crates linked into a
C/C++ binary set `panic = "abort"`; unwinding across it (`extern "C-unwind"`, `catch_unwind`) needs an ADR.

```rust
// libs/frame/src/ffi.rs — Rust side of `frame_decode` (names and codes: standards/error-handling.md)
#[repr(u16)]
pub enum FrameStatus { Ok = 0, Truncated = 5001, BadCrc = 5002 } // C: FRAME_OK, FRAME_TRUNCATED, …
#[repr(C)]
pub struct Frame { pub seq: u64, pub len: u32, pub kind: u16, pub flags: u16, pub ts_ns: i64 }
const _: () = assert!(core::mem::size_of::<Frame>() == 24 && core::mem::align_of::<Frame>() == 8);

/// # Safety
/// `buf` is valid for `len` reads (unused when `len == 0`); `out` is valid for one write.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn frame_decode(buf: *const u8, len: usize, out: *mut Frame) -> FrameStatus {
    assert!(!out.is_null() && len <= isize::MAX as usize, "frame_decode: caller contract");
    assert!(len == 0 || !buf.is_null(), "frame_decode: caller contract");
    // SAFETY: `buf` is non-null when `len > 0`; the caller guarantees `len` readable bytes.
    let bytes: &[u8] = if len == 0 { &[] } else { unsafe { core::slice::from_raw_parts(buf, len) } };
    match crate::decode::frame(bytes) {
        // SAFETY: `out` is non-null and caller-owned; it is written only on success.
        Ok(frame) => { unsafe { out.write(frame) }; FrameStatus::Ok }
        Err(status) => status,
    }
}
```

## 5. Quality gates

| Gate | Command (CI) |
|---|---|
| Format | `cargo fmt --all --check` — rustfmt defaults |
| Lint | `cargo clippy --locked --workspace --all-targets -- -D warnings` |
| Test | `cargo test --locked --workspace` — unit, integration and doc tests |
| Supply chain | `cargo deny check` (advisories, bans, licences, sources) and `cargo audit` |
| Coverage | `-C instrument-coverage` with the pinned `llvm-tools`; thresholds of [quality/testing.md](quality/testing.md) |

- The gates join the required checks of [quality/ci-pipeline.md](quality/ci-pipeline.md); Rust parsers keep
  the fuzz mandate and budgets of [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md).

HARD RULE: the five gates are required checks on every PR that changes a crate, `Cargo.toml`, `Cargo.lock`
or `rust-toolchain.toml`.

## 6. Profile specifics

<!-- IF:lowlevel.profile=embedded -->
- Firmware crates follow [rust/rust-embedded.md](rust/rust-embedded.md): `no_std`, Embassy or RTIC, defmt,
  probe-rs, the panic handler and host-target test runs.
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- Rust is permitted for market-data intake, session management, tooling and risk analytics; the order path
  stays C++ until row 3 of §1 holds, measured per
  [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md).
- Rust on a hot thread obeys [standards/hot-path-discipline.md](standards/hot-path-discipline.md): hot crates
  contain no `Box::new(`, `vec!`, `format!(`, `String::from(`, `Arc::clone(`, `Mutex<` or `println!(`, and
  their bridges pass `#[repr(C)]` events and slices only — no `rust::String`, `rust::Vec` or `UniquePtr`.
- Prices and quantities are `i64` mantissas and notionals `i128`, rounded once at the boundary
  ([standards/numerics-and-time.md](standards/numerics-and-time.md)).
<!-- /IF -->

## Anti-patterns

- `channel = "stable"` or `"nightly"` in `rust-toolchain.toml` — pin the exact release.
- `Cargo.lock` in `.gitignore`; `cargo build` in CI without `--locked` — commit the lock, build locked.
- `#![allow(unsafe_code)]` at a crate root; `unsafe {` with no `// SAFETY:` line above — confine, justify.
- `panic = "unwind"` in a profile of a crate linked into C/C++ — `panic = "abort"`.
- `String`, `&str`, `Vec<` or `Box<` in an `extern "C"` signature — pointer + length or an opaque handle.
- `extern "C" fn set_mode(mode: Mode)` with a Rust enum parameter — take `u16`, convert with `TryFrom`.
- `-> Result<` inside a `#[cxx::bridge]` module — return the shared status enum.
- `free(` or `delete` on memory a Rust crate returned — call its `<mod>_destroy`.
- `#[allow(clippy::` without `reason =` — `#[expect(<lint>, reason = "…")]`.
- Decoding or domain logic in `ffi.rs`/`bridge.rs`; a committed `bindings.rs` — safe module; `OUT_DIR`.

## Sources

- endoflife.date, Rust (1.98.1) — https://endoflife.date/rust · Databento, Rust vs C++ for trading systems — https://databento.com/blog/rust-vs-cpp
- CXX, Context — https://cxx.rs/context.html · CXX, CMake integration — https://cxx.rs/build/cmake.html
- The bindgen User Guide — https://rust-lang.github.io/rust-bindgen/ · cbindgen — https://github.com/mozilla/cbindgen
- Corrosion documentation, Usage — https://corrosion-rs.github.io/corrosion/usage.html
- KDAB, Tools to mix Rust and C++ — https://www.kdab.com/mixing-c-and-rust-for-fun-and-profit-part-3/
- CISA/NSA, Memory Safe Languages — https://www.cisa.gov/resources-tools/resources/memory-safe-languages-reducing-vulnerabilities-modern-software-development

See also: [security/memory-safety-roadmap.md](security/memory-safety-roadmap.md) ·
[standards/api-and-abi.md](standards/api-and-abi.md) ·
[standards/error-handling.md](standards/error-handling.md) · [build/cmake.md](build/cmake.md) ·
[quality/ci-pipeline.md](quality/ci-pipeline.md)
