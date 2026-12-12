# Architecture

Records the profile, language, target and execution model of {{PROJECT_NAME}} and fixes the layer model every
component maps onto: allowed dependency edges, ports and adapters in C and C++, and the composition root.
NOT here: folders and files ([architecture/project-structure.md](architecture/project-structure.md)), module
mechanics ([standards/modular-design-c.md](standards/modular-design-c.md),
[standards/modular-design-cpp.md](standards/modular-design-cpp.md)), the profile's concrete stack (§5).

## 1. Architecture record

| Field | Value |
|---|---|
| Project | {{PROJECT_NAME}} — {{ONE_LINE_DESCRIPTION}} |
| Profile · language | `{{LOWLEVEL_PROFILE}}` · `{{LOWLEVEL_LANGUAGE}}` (C{{C_STD}}<!-- IF:lowlevel.language=cpp --> · C++{{CPP_STD}}<!-- /IF -->) — pin: [standards/language-editions.md](standards/language-editions.md) |
| Target | <!-- IF:lowlevel.target=mcu-baremetal -->`mcu-baremetal` — {{TARGET_MCU}}, {{FLASH_KB}} KB flash, {{RAM_KB}} KB RAM<!-- /IF --><!-- IF:lowlevel.target=mcu-rtos -->`mcu-rtos` — {{TARGET_MCU}} on {{RTOS_NAME}}, {{FLASH_KB}} KB flash, {{RAM_KB}} KB RAM<!-- /IF --><!-- IF:lowlevel.target=embedded-linux -->`embedded-linux` — {{TARGET_MCU}}<!-- /IF --><!-- IF:lowlevel.target=linux-server -->`linux-server`<!-- /IF --> |
| Execution model | <!-- IF:lowlevel.target=mcu-baremetal -->superloop, cooperative scheduler or active objects<!-- /IF --><!-- IF:lowlevel.target=mcu-rtos -->preemptive {{RTOS_NAME}} tasks<!-- /IF --><!-- IF:lowlevel.target=embedded-linux -->Linux processes and threads under systemd<!-- /IF --><!-- IF:lowlevel.target=linux-server -->one single-writer business thread fed by SPSC rings; one pinned thread per core<!-- /IF --> — owner doc in §5 |
| Budget | <!-- IF:lowlevel.profile=embedded -->control loop {{CONTROL_LOOP_HZ}} Hz, ≤ {{TICK_BUDGET_MS}} ms per tick<!-- /IF --><!-- IF:lowlevel.profile=trading -->tick-to-trade ≤ {{LATENCY_BUDGET_US}} µs p99 on {{EXCHANGE}}: {{FEED_PROTOCOL}} in, {{ORDER_PROTOCOL}} out<!-- /IF --> |
| Toolchain · build | {{TOOLCHAIN}} · {{BUILD_SYSTEM}} · {{PACKAGE_MANAGER}} · tests: {{TEST_FRAMEWORK}} |
| Decision record | `docs/adr/0001-architecture.md`; a new layer, edge or port is a new ADR landing with its `cmake/layers.cmake` change ([development/documentation.md](development/documentation.md)) |

## 2. Layers and dependency edges

Every component — one CMake target under `libs/`
([architecture/project-structure.md](architecture/project-structure.md)) — belongs to exactly one layer and
declares it in the target property `ARCH_LAYER`.

| Layer | Holds | May link |
|---|---|---|
| `common` | fixed-width value types, error codes, pure functions, fixed-capacity containers; no I/O, no OS call | language-support libraries only |
| `ports` | the interfaces services consume (C ops tables, C++ abstract classes or concepts) and the types they carry | `common` |
| `services` | domain state and rules: state machines, calculations, work schedulers | `ports`, `common`, other `services` (acyclic) |
| `platform` | technology without domain knowledge: CMSIS, vendor HAL/SDK, OS and socket wrappers, codecs, protocol engines | `common`, other `platform` |
| `adapters` | port implementations on `platform`: drivers, gateways, storage, clocks, fakes, simulators | `ports`, `platform`, `common` |
| `app` | composition root, entry point, thread and task start, board wiring | every layer |

- Language-support libraries — the C and C++ standard libraries, GSL, ETL, `tl::expected` — are linkable
  from every layer; every other third-party library is a `platform` component.
- Call direction is not include direction: at run time a service calls an adapter through a port; at build
  time both point at `ports` and neither sees the other's headers.

HARD RULE: a component links only what its layer row allows; `check_layers()` (defined in
`cmake/layers.cmake`, called last in the top-level `CMakeLists.txt`) fails configure on any other edge.

HARD RULE: `services` components contain no hardware, network, file or clock access — no vendor HAL/SDK
header, no socket or file API, no `clock_gettime(` or `std::chrono::*_clock::now(`; they call ports.

```cmake
# libs/controller/CMakeLists.txt — the layer sits beside the links it constrains (sources: build/cmake.md)
add_library(controller STATIC)
set_target_properties(controller PROPERTIES ARCH_LAYER services)
target_link_libraries(controller PUBLIC ports PRIVATE common)   # + uart_hal (platform) → configure error
```

## 3. Ports and adapters

| Rule | Value |
|---|---|
| Port name | the capability a service needs — `clock`, `storage`, `sensor`, `gateway`, `journal` — never a technology |
| Port owner | a `ports` component, changed with its consumers — never reshaped to suit one adapter |
| Port size | an operation exists only when a consumer calls it: a SPI device port is one `transfer()`, not a bus API |
| Port signature | `common` types, fixed-width integers and the project error type ([standards/error-handling.md](standards/error-handling.md)) |
| Adapter name | `<technology>_<capability>` — `fix_gateway`, `flash_storage`, `i2c_sensor`, `paper_gateway`, `fake_clock` — or `<venue>_<capability>` when one venue needs its own adapter |
| Adapter scope | one port, one technology; adapters never link each other — shared technology (a codec, a session engine) is a `platform` component |
| Host twin | every port has ≥ 1 adapter that builds and runs on the CI host with no hardware and no network |
| Inbound flow | the adapter turns a tick, interrupt or venue message into an event on the service's inbound port (queue or callback); the service applies it |
| New venue, sensor, medium | a new adapter component plus one composition-root line; a diff that also edits a `services` component fails review |

| Binding time | C | C++ | Use for |
|---|---|---|---|
| Boot — composition root | `const struct <port>_ops*` + context handle | reference to an abstract port class | live vs paper/sim, board variants, venue selection |
| Build — preset | link seam: the preset links one adapter library | same | host tests vs target image |
| Compile | — | concept-constrained template parameter | hot paths with one adapter per binary |

Mechanics and trade-offs of each binding: [standards/modular-design-c.md](standards/modular-design-c.md) ·
[standards/modular-design-cpp.md](standards/modular-design-cpp.md).

HARD RULE: a port signature names no vendor, OS or SDK type — no HAL handle, file descriptor, `FILE*`,
socket address, venue SDK struct or `std::` stream.

HARD RULE: an adapter never writes service state; it reports an event and the owning service applies the
transition — one writer per state.

## 4. Composition root

| Rule | Value |
|---|---|
| Location | the `app` component: `main()` (hosted) or the post-reset entry (MCU); one per executable |
| Boot order | 1 validate configuration · 2 create adapters · 3 create services with their ports · 4 self-test adapters · 5 start threads/tasks |
| Invalid configuration | hosted: exit code ≠ 0 before any thread starts; MCU: the boot-failure path of the fault policy |
| Storage | static storage or init-time allocation only ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)) |
| Mode switches | live/paper, board variant, simulator — resolved here once; never `#ifdef` or `if (mode)` inside services |
| Shutdown (hosted) | reverse of boot: stop inbound adapters → drain queues → stop services → close outbound adapters |

HARD RULE: only the composition root names a concrete adapter, binds a port or starts a thread or task;
services and adapters receive dependencies as `*_create`/`*_init` parameters or constructor arguments — no
service locator, name registry or mutable singleton.

<!-- IF:lowlevel.language=c -->
```c
/* libs/app/src/main.c — composition root: the only file that names concrete adapters */
int main(void)
{
    app_config_t cfg = {0};
    app_require(app_config_load(&cfg) == APP_OK, APP_CONFIG_INVALID); /* 1: noreturn on failure */
    uart_sink_t* uart = NULL;                                         /* 2: adapter from its pool */
    app_require(uart_sink_create(&cfg.uart, &uart) == UART_SINK_OK, APP_WIRING_FAILED);
    sampler_t* sampler = NULL;                                        /* 3: service gets ports only */
    const sampler_status_t st =
        sampler_create(&cfg.sampler, mono_clock_port(), uart_sink_port(uart), &sampler);
    app_require(st == SAMPLER_OK, APP_WIRING_FAILED);                 /* status + out-param, never NULL */
    app_run(sampler);                                                 /* 5: start tasks; MCU: no return */
    return 0;
}
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/app/src/main.cpp — composition root (hosted shape; an MCU entry takes no arguments)
int main(int argc, char** argv)
{
    const app::Config cfg = app::load_config_or_exit(argc, argv);  // 1: exit code != 0 when invalid
    static app::adapters::MonoClock clock;                          // 2: adapters in static storage
    static app::adapters::UdpSink sink{cfg.sink};
    static app::services::Sampler sampler{clock, sink, cfg.sampler}; // 3: holds port references
    return app::run(sampler, cfg);                                 // 5: start threads; stop in reverse
}
```
<!-- /IF -->

## 5. Where the profile takes over

| Owner doc | Takes over |
|---|---|
<!-- IF:lowlevel.profile=embedded -->
| [architecture/firmware-architecture.md](architecture/firmware-architecture.md) | concrete stack (HAL/OSAL = `ports`, drivers = `adapters`, CMSIS and vendor HAL = `platform`), driver contract; the BSP/board component (pin map, clock tree, driver instances) is the `app`-layer half of the composition root |
| [architecture/execution-model.md](architecture/execution-model.md) | superloop, RTOS or active objects; the task catalog the root starts |
| [standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) | the MCU boot-failure path |
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
| [architecture/edge-linux.md](architecture/edge-linux.md) | image, services and updates on the Linux device |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| [architecture/trading-architecture.md](architecture/trading-architecture.md) | sequencer core, journal, deterministic replay, the single order path through risk and the OMS, the paper adapter |
| [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) | pinned threads and SPSC hand-offs between stages |
| [standards/hot-path-discipline.md](standards/hot-path-discipline.md) | per-message dispatch: compile-time binding only on the hot path |
<!-- /IF -->

## Anti-patterns

- `#include "stm32`, `#include "nrfx_`, `<sys/socket.h>`, `clock_gettime(` in `services` — use a port.
- `target_link_libraries(<services target> … <adapter or platform target>)` — link `ports` instead.
- `extern uart_sink_t g_sink;` read by a service — pass the port at `*_create`/`*_init`.
- `static Registry& instance()`, `registry_get("gateway")` — inject from the composition root.
- `order->state =` or `book->levels[i] =` inside an adapter — emit an event; the service applies it.
- `#ifdef USE_SIM`, `if (cfg.paper_mode)` inside a service — bind the paper adapter at the root.
- `target_link_libraries(fix_gateway … ouch_gateway)` — move the shared code into a `platform` component.
- Business rules in `main()` beyond wiring — move them into a service.

## Sources

- Beningo, Embedded Basics: APIs vs HALs — https://www.beningo.com/embedded-basics-apis-vs-hals/
- Embedded Artistry, Practical decoupling techniques applied to a C-based radio driver — https://embeddedartistry.com/blog/2019/08/05/practical-decoupling-techniques-applied-to-a-c-based-radio-driver/
- Memfault Interrupt, Practical Design Patterns: Opaque Pointers and Objects in C — https://interrupt.memfault.com/blog/opaque-pointers
- C++ Core Guidelines (I.11, C.120–C.121, T.10–T.11) — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines
- CMake, Importing and Exporting Guide (usage requirements) — https://cmake.org/cmake/help/latest/guide/importing-exporting/index.html
- Martin Thompson, Single Writer Principle — https://mechanical-sympathy.blogspot.com/2011/09/single-writer-principle.html
- NautilusTrader (one strategy code path for backtest and live) — https://github.com/nautechsystems/nautilus_trader

See also: [architecture/project-structure.md](architecture/project-structure.md) ·
[standards/modular-design-c.md](standards/modular-design-c.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/memory-and-ownership.md](standards/memory-and-ownership.md) · [build/cmake.md](build/cmake.md) ·
[PROJECT_MAP.md](PROJECT_MAP.md)
