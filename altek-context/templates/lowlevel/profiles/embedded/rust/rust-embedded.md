# Embedded Rust

Rust firmware for {{TARGET_MCU}}: `no_std` crates, the Embassy-or-RTIC decision, HAL crates and peripheral
ownership, defmt and probe-rs, panics, the size profile and Ferrocene for certified images. NOT here: when
Rust is chosen, the toolchain pin, lints, gates and the C ABI boundary
([rust/rust-components.md](rust/rust-components.md)).

## 1. Owner map

Every firmware rule of this repository applies to Rust unchanged; this doc adds only the Rust mechanics.

| Topic | Owner doc |
|---|---|
| Layers; `embedded-hal` traits play the role of the HAL function table | [architecture/firmware-architecture.md](architecture/firmware-architecture.md) |
| Scheduling model: Embassy = cooperative async, RTIC 2 = preemptive static priorities | [architecture/execution-model.md](architecture/execution-model.md) |
| ISR duration, interrupt priorities, deferred work | [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) |
| No heap after init, stack high-water marks, flash/RAM budget | [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) |
| Watchdog, fault handler, reset cause | [standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) |
| Log levels, byte budgets, no logging in an ISR | [standards/logging-and-tracing.md](standards/logging-and-tracing.md) |
| Host tests, emulation, HIL rig | [quality/testing-and-hil.md](quality/testing-and-hil.md) |

## 2. Crate shape

| Crate | Attributes | Uses |
|---|---|---|
| firmware binary (`libs/app/`) | `#![no_std]` + `#![no_main]`; entry `#[embassy_executor::main]` or `#[rtic::app]` | every crate below |
| driver or service library | `#![cfg_attr(not(test), no_std)]` — `std` only in its host tests | `core`, `embedded-hal` traits, `heapless` |
| HAL or board crate | `#![no_std]`; besides `ffi.rs` modules the only home of `unsafe`; hosts the panic and fault handlers and the interrupt-executor wiring | the chip HAL and PAC |

- Fixed-capacity containers come from `heapless`, the `no_std` counterpart of ETL.
- `rust-toolchain.toml` adds the MCU triple, e.g. `targets = ["thumbv7em-none-eabihf"]` for a Cortex-M4F/M7.

HARD RULE: firmware crates are `#![no_std]` and never link `std`; `alloc` links only with a
`#[global_allocator]` over a fixed-size static heap that appears in the flash/RAM budget.

## 3. Execution framework

| Requirement | Embassy — executor 0.10.0, time 0.5.1 (2026-03-20) | RTIC 2 — 2.3.1 (2026-08-20) |
|---|---|---|
| Model | cooperative async; one `InterruptExecutor` per extra priority level | Stack Resource Policy: hardware-scheduled tasks plus async software tasks |
| Heap | none | none |
| Real-time argument | informal, through executor priorities | compile-time priority ceilings; race- and deadlock-free by construction |
| Ecosystem | HALs for STM32, nRF, RP, ESP, NXP, TI; networking, USB, bootloader | thin; pairs with `embedded-hal` driver crates |
| Pick when | connectivity-heavy IoT — the default for new firmware | verified priorities are mandatory; ISR-centric control |

- Tasks are allocated statically: `#[embassy_executor::task(pool_size = N)]` with a literal `N`, or RTIC
  tasks with `#[shared]`/`#[local]` resources; nothing is spawned from a heap.
- State shared between tasks or with an interrupt uses RTIC resources (`lock()`), `embassy-sync`
  (`Mutex`, `Channel`, `Signal`) or atomics — never `static mut`.
<!-- IF:lowlevel.rtos in (freertos, zephyr, threadx) -->
- In this C RTOS image a Rust crate is a `no_std` `staticlib` called from C tasks through the boundary of
  [rust/rust-components.md](rust/rust-components.md); it runs no executor and creates no task.
<!-- /IF -->

HARD RULE: one scheduler per image — Embassy, RTIC 2 or the C RTOS; Embassy and RTIC never share a binary.

## 4. HAL crates and peripherals

| Layer | Crates | Rule |
|---|---|---|
| Portable driver | `embedded-hal`, `embedded-hal-async` traits | generic over the traits, never names a chip crate; host fakes implement the same traits |
| Chip HAL | `embassy-stm32`, `embassy-nrf`, `embassy-rp`, `esp-hal` or the HAL of {{TARGET_MCU}} | used only by the board crate and `main` |
| PAC (register level) | the chip's peripheral access crate | only inside the HAL or board crate |

- `main`, the composition root, takes the peripherals once (`embassy_stm32::init(…)`, `Peripherals::take()`)
  and moves each into exactly one owning driver.

HARD RULE: `steal()` on peripherals appears only in the panic and fault handlers — every peripheral has
exactly one owner.

## 5. Logging, flashing and debugging

| Tool | Version (date) | Rule |
|---|---|---|
| defmt over `defmt-rtt` | defmt 1.1.1 (2026-07-03) | `DEFMT_LOG=info` for release builds, `trace` for debug builds; logged types derive `defmt::Format`; decoder and firmware agree on the `defmt` version — `defmt` from `Cargo.lock`, probe-rs pinned in CI |
| probe-rs | 0.32.0 (2026-07-22) | the Cargo runner for flash, run and debug; OpenOCD/GDB only for a chip probe-rs does not support |

```toml
# .cargo/config.toml — triple and chip name of {{TARGET_MCU}}
[build]
target = "thumbv7em-none-eabihf"
target-dir = "build/cargo"
[target.thumbv7em-none-eabihf]
runner = "probe-rs run --chip STM32H743ZITx"
# linker scripts: build.rs emits cargo:rustc-link-arg-bins=-Tlink.x and =-Tdefmt.x
```

- Log text is formatted on the host: `format!`, `write!` and `{:?}` never produce firmware log output.

## 6. Panics and faults

| Build | Panic handler |
|---|---|
| debug | `panic-probe` — prints through defmt and makes `probe-rs run` exit with an error |
| release | project `#[panic_handler]`: stores location and reset cause in no-init RAM, then resets through the `APP_ASSERT` path of [standards/error-handling.md](standards/error-handling.md) |
<!-- IF:lowlevel.rtos in (freertos, zephyr, threadx) -->
| Rust inside the C RTOS image | the Rust `#[panic_handler]` calls the project's C assertion-failure function — one reset path for C and Rust |
<!-- /IF -->

- `.unwrap()`/`.expect()` stay denied by the workspace lints of
  [rust/rust-components.md](rust/rust-components.md); an init function that cannot run without a resource
  carries `#[expect(clippy::unwrap_used, reason = "…")]`.
- The HardFault handler and the coredump follow the fault owner (§1).

HARD RULE: the release panic handler never spins — `panic-halt` and `loop {}` handlers are forbidden in
release images; every panic records its location and resets.

## 7. Release profile and size

```toml
# Cargo.toml (root) — the complete [profile.release] table of a firmware workspace
[profile.release]
panic = "abort"
opt-level = "s"     # "z" or 3 only with a before/after size or timing measurement
lto = "fat"
codegen-units = 1
debug = 2           # symbols stay in the ELF for probe-rs and defmt; nothing extra is flashed
```

- CI records text, data and bss of every release image with `llvm-size` (pinned `llvm-tools`) against the
  `{{FLASH_KB}}` KiB flash and `{{RAM_KB}}` KiB RAM budget of the memory owner (§1).

## 8. Certified images

- An image under a functional-safety claim is compiled with Ferrocene as the compiler of record: Ferrocene
  26.05.0 (2026-05) is TÜV SÜD-qualified for ISO 26262 ASIL D, IEC 61508 SIL 3 and IEC 62304 Class C on
  Armv8-A and Armv7E-M targets.
- The safety case records the Ferrocene release; the claim-to-standard mapping lives in
  [standards/safety-standards-map.md](standards/safety-standards-map.md).
- A target outside the qualified list has no certified Rust path; its safety-relevant code stays C/C++ under
  the claimed coding standard.

HARD RULE: a functional-safety image is built with a qualified Ferrocene release on a qualified target, and
the safety case names that release.

## 9. Tests

- In a firmware workspace the gates of [rust/rust-components.md](rust/rust-components.md) run per crate:
  library crates test on the host (`cargo test --locked -p <crate> --target <host-triple>`); the firmware
  binary is built and linted for the MCU triple without `--all-targets`.
<!-- IF:lowlevel.hil -->
- HIL: ≥ 1 test binary per board under `tests/hil/<board>/`, run with `probe-rs run` in CI on a self-hosted
  runner with the board attached; `embedded-test` or defmt-based assertions report pass/fail.
<!-- /IF -->

## Anti-patterns

- `use std::` in a `#![no_std]` crate — `core`, `alloc` over a fixed heap, `heapless`.
- `panic = "unwind"` in a firmware profile; `panic-halt` or `loop {}` as the release handler — reset path.
- `.steal()` on peripherals outside the panic or fault handler — take once in `main`, move to one owner.
- `#[embassy_executor::main]` and `#[rtic::app]` in one binary — one scheduler per image.
- `static mut` shared with a task or an interrupt — RTIC resources, `embassy-sync`, atomics.
- `println!`, `format!` or `write!(` for firmware log output — `defmt::info!` and its siblings.
- `embassy_stm32::` or another chip crate imported by a driver crate — take `embedded-hal` traits.
- `runner = "openocd` or a GDB script for a chip probe-rs supports — `probe-rs run`.
- A functional-safety image built with upstream `rustc` — Ferrocene.

## Sources

- The Embedded Rust Book, no_std — https://docs.rust-embedded.org/book/intro/no-std.html
- Embassy Book — https://embassy.dev/book/ · RTIC 2 Book — https://rtic.rs/2/book/en/
- defmt Book — https://defmt.ferrous-systems.com/ · probe-rs — https://probe.rs/
- Ferrocene — https://ferrocene.dev/en/
- Tweede golf, Async Rust vs RTOS showdown — https://tweedegolf.nl/en/blog/65/async-rust-vs-rtos-showdown/

See also: [rust/rust-components.md](rust/rust-components.md) ·
[standards/safety-standards-map.md](standards/safety-standards-map.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)
