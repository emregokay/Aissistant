# Modular Design in C

The C module pattern: file pair, prefixes and linkage, instance state behind opaque handles, dependency
injection through ports, link-time test seams and the public-header contract. It governs every C translation
unit, including C shims in C++ repos. NOT the layer model or composition root
([architecture/architecture.md](architecture/architecture.md)) and NOT C++ modularity
([standards/modular-design-cpp.md](standards/modular-design-cpp.md)).

## Module anatomy

| Part | Holds | Rule |
|---|---|---|
| Public header `<mod>.h` | opaque typedef, config, status and event types, API prototypes | the module's entire surface |
| Private header `<mod>_internal.h` (optional) | struct body and helpers shared by the module's own `.c` files | beside the sources; no other module includes it |
| Sources `<mod>.c`, `<mod>_*.c` | struct body, instance pool, `static` helpers | each file belongs to exactly one module |
| Build target `<mod>` | one CMake target per module | layer and allowed edges: [architecture/architecture.md](architecture/architecture.md) |

- `<mod>` is the component name: functions and types start with `<mod>_`, macros and enum constants with
  `<MOD>_`. Case rules and include order: [standards/coding-style.md](standards/coding-style.md); file
  placement and size limits: [architecture/project-structure.md](architecture/project-structure.md).
- Internal functions are `static`, appear in no header and need no prefix.

HARD RULE: every symbol with external linkage in module `<mod>` starts with `<mod>_` — an adapter that
implements a link-seam port uses that port's `<port>_` prefix; every other function and file-scope object is
`static`. CI runs `nm --defined-only --extern-only` on each module archive and fails on any other symbol
outside a reviewed allow-list (`main`, vector-table interrupt handlers).

## State without globals

- Module state lives in instances. The only mutable file-scope objects are the instance pool and its
  bookkeeping, both `static`; tables are `static const` (flash on MCUs).
- A header declares no object (`extern`), and a `.c` never declares another module's symbol — it includes that
  module's header (MISRA C:2025 Rules 8.18 and 8.19).
- An instance is used by one thread or task unless its header documents otherwise; shared use follows
  [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md).

HARD RULE: product code has no mutable object with external linkage and no function-scope `static` mutable
variable; state reachable without a handle is limited to a module's `static` instance pool.

## Opaque handles and lifecycle

| Kind | Header exposes | Storage | Lifecycle |
|---|---|---|---|
| Component — has ports, state or hardware | `typedef struct <mod> <mod>_t;` only | module-owned `static` pool of `<MOD>_MAX_INSTANCES` (build configuration) | `<mod>_create` / `<mod>_destroy` |
| Value type — no ports, no I/O (ring, filter, checksum state) | the full struct body | the caller's: stack, static, or a field of an instance | `<mod>_init`; no destroy |

- `<mod>_create(const <mod>_config_t* cfg, <port>_port_t …, <mod>_t** out)` returns `<mod>_status_t`
  ([standards/error-handling.md](standards/error-handling.md)): it validates every config field (failure:
  `<MOD>_BAD_CONFIG`), copies the config into the instance and writes `*out` only on `<MOD>_OK`; an empty pool
  returns `<MOD>_POOL_EXHAUSTED`. A NULL op in a port is a wiring bug: the project assertion fails.
- The config struct is plain data — no pointers, no ports — so it can be loaded, validated and logged; ports
  are separate `_create` parameters.
- Every other function takes the handle first, named `self`; `<mod>_destroy(NULL)` is a no-op.
- `_create` and `_destroy` run only in the composition root, at boot and shutdown, so the pool needs no lock.
- Where init-time heap is allowed ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)),
  `_create` may allocate its instance; the header does not change.

HARD RULE: a component's header names its instance type only as `typedef struct <mod> <mod>_t;` — the struct
body lives in the module's `.c` or private header, and no other module sees its fields.

## Dependency injection

A dependency is a port ([architecture/architecture.md](architecture/architecture.md) §3); C binds it in one of
three ways.

| Binding | Mechanism | Call cost | Implementations per image | Use |
|---|---|---|---|---|
| Boot | port value `{ const <port>_ops_t* ops; void* ctx; }` passed to `<mod>_create` | one indirect call, not inlined | several at once | live vs paper, board variants, two sensor types |
| Build — link seam | free functions declared in the port header; the preset links exactly one adapter, built as a CMake `OBJECT` library so that 0 or 2 implementations fail the link | direct call; LTO may inline | one | one hardware implementation per image; host tests link a fake |
| Test only | `-Wl,--wrap=<symbol>` in a test target | — | — | vendor or libc calls no adapter wraps yet |

- Ops tables are `static const`, set with designated initializers for every member and never written; they
  are the project's one recorded deviation from Power of Ten rule 9 (no function pointers) — record per
  [standards/safety-standards-map.md](standards/safety-standards-map.md).
- Every op takes `void* ctx` first; the adapter converts it back to its own type in one place and exposes its
  port through `<adapter>_port(<adapter>_t* self)`.
- Events leave a module the same way: the consumer's port is a `_create` parameter, the header states the
  context (task or ISR) each call runs in, and the callee never re-enters the module that called it.
- Cross-module speed comes from LTO ([build/optimization-flags.md](build/optimization-flags.md)), never from
  publishing a struct body for inline accessors.
<!-- IF:lowlevel.profile=embedded -->
- Driver specifics (board wiring, one HAL API per peripheral instance):
  [architecture/firmware-architecture.md](architecture/firmware-architecture.md). An interrupt handler keeps
  its startup-file name (`USART1_IRQHandler`) and reaches its instance through the module's pool.
<!-- /IF -->

HARD RULE: ops tables are `static const`, fully initialized at compile time and never written at run time;
`#ifdef TEST`, `#ifdef UNIT_TEST` and `#ifdef BOARD_*` never appear in module sources — variants bind at the
composition root or through the preset's link seam.

## Test seams

- A module links alone: its unit-test executable holds the module's sources, its `common` and `ports`
  dependencies, fakes of the ports it uses and the test runner — any other module on the link line means a
  port is missing.
- Tests use the public header and ports only: no `#include` of a `.c` file, no macro that strips `static` in
  test builds (`#define STATIC`), no test-only API.
- Fakes and mocks are generated from port headers (FFF, CMock); framework choice and double policy:
  [quality/testing.md](quality/testing.md).

## Public-header contract

- A public header holds the opaque typedef, the config, status and event types, and prototypes — no component
  struct body, no `static` function, no object declaration.
- It includes only what its declarations need — `<stdint.h>`, `<stddef.h>`, `<stdbool.h>`, the headers of the
  ports in its signatures, the status-code header — never a vendor HAL or SDK header, another module's
  private header, or a header only the `.c` needs.
- Self-containment and guards: [standards/coding-style.md](standards/coding-style.md); `extern "C"` for C++
  consumers: [standards/api-and-abi.md](standards/api-and-abi.md).

```c
/* sensor.h — the whole public surface of component "sensor" */
#pragma once                         /* guard style: standards/coding-style.md */
#include <stdint.h>
#include <app/common/compiler.h>     /* APP_NODISCARD: standards/error-handling.md */
#include <app/common/error_blocks.h> /* APP_BLOCK_SENSOR */
#include <app/ports/bus.h>           /* bus_port_t = { const bus_ops_t* ops; void* ctx; } */

typedef struct sensor sensor_t; /* opaque */
typedef struct sensor_config {  /* plain data */
    uint16_t bus_address;
    uint32_t sample_period_us;
} sensor_config_t;
typedef enum sensor_status {
    SENSOR_OK = 0,
    SENSOR_BAD_CONFIG = APP_BLOCK_SENSOR + 1,
    SENSOR_POOL_EXHAUSTED = APP_BLOCK_SENSOR + 2,
    SENSOR_BUS_FAULT = APP_BLOCK_SENSOR + 3,
} sensor_status_t;

APP_NODISCARD sensor_status_t sensor_create(const sensor_config_t* cfg, bus_port_t bus, sensor_t** out);
void sensor_destroy(sensor_t* self); /* NULL: no-op */
APP_NODISCARD sensor_status_t sensor_read_mdeg(sensor_t* self, int32_t* out_mdeg);

/* sensor.c (excerpt) */
struct sensor {
    sensor_config_t cfg; /* copied in sensor_create */
    bus_port_t bus;
    bool in_use;
};
static struct sensor s_pool[SENSOR_MAX_INSTANCES]; /* the only mutable file-scope object */

/* i2c_bus.c (excerpt) — adapter implementing the bus port */
static bus_status_t transfer(void* ctx, uint16_t addr, const uint8_t* tx, size_t tx_len,
                             uint8_t* rx, size_t rx_len);
static const bus_ops_t k_ops = { .transfer = transfer };
bus_port_t i2c_bus_port(i2c_bus_t* self) { return (bus_port_t){ .ops = &k_ops, .ctx = self }; }
```

Full module, fake port and test: [examples/c-module-opaque-handle.md](examples/c-module-opaque-handle.md).

## Anti-patterns

- An `extern` object declaration in a header, or `extern` in a `.c` — a port, or the owner's header.
- A `static` state variable inside a function body — a field of the instance.
- `#include "sensor.c"` or any `.c` include; `#define STATIC` for tests — test through the API and ports.
- `#ifdef TEST`, `#ifdef UNIT_TEST`, `#ifdef BOARD_` in a module — bind at the root or through the preset.
- A component struct body in a public header — `typedef struct <mod> <mod>_t;`.
- `malloc(` in `_create` on a target without init-time heap — the static pool.
- A writable ops table, or `ops.read =` at run time — a `static const` table.
- `sensor_instance()` or `get_sensor()` singleton accessors — the handle from `_create`, wired by the root.
- `_create` returning `NULL` as the only failure signal — `<mod>_status_t` plus an out-parameter.
- `#include "stm32…"` or another vendor header in a public header — an adapter behind a port.
- An exported function without the `<mod>_` prefix, or with the handle not first — rename; `self` first.

## Sources

- Memfault Interrupt, Practical Design Patterns: Opaque Pointers and Objects in C — https://interrupt.memfault.com/blog/opaque-pointers
- Embedded Artistry, Practical decoupling techniques applied to a C-based radio driver — https://embeddedartistry.com/blog/2019/08/05/practical-decoupling-techniques-applied-to-a-c-based-radio-driver/
- Beningo, Embedded Basics: APIs vs HALs — https://www.beningo.com/embedded-basics-apis-vs-hals/
- FFF — https://github.com/meekrosoft/fff · CMock — https://github.com/ThrowTheSwitch/CMock · Ceedling — https://github.com/ThrowTheSwitch/Ceedling
- Holzmann, The Power of Ten — https://spinroot.com/gerard/pdf/P10.pdf
- LDRA, MISRA C:2025: the whys and wherefores of what's new — https://ldra.com/ldra-blog/misra-c-2025-the-whys-and-wherefores-of-whats-new/
- SEI CERT C Coding Standard — https://cmu-sei.github.io/secure-coding-standards/sei-cert-c-coding-standard/

See also: [architecture/architecture.md](architecture/architecture.md) ·
[standards/error-handling.md](standards/error-handling.md) · [quality/testing.md](quality/testing.md) ·
[standards/coding-style.md](standards/coding-style.md) ·
[standards/api-and-abi.md](standards/api-and-abi.md) ·
[examples/c-module-opaque-handle.md](examples/c-module-opaque-handle.md)
