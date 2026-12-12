# Firmware Architecture

The concrete firmware stack of {{PROJECT_NAME}} — application, board support, services, HAL/OSAL ports,
drivers, vendor HAL and CMSIS — mapped onto the core layers, with the driver contract, the firmware port set
and the host-test seam. NOT here: the layer model, ports and adapters, and the composition root
([architecture/architecture.md](architecture/architecture.md)); tasks and scheduling
([architecture/execution-model.md](architecture/execution-model.md)).

## 1. Layer stack

| Firmware layer (call order ↓) | `ARCH_LAYER` | Holds | Components |
|---|---|---|---|
| Application | `app` | composition root, task catalog, executor glue | `libs/app/` |
| Board support (BSP) | `app` | pin map, clock tree, linker script, startup, vector-named handlers, driver instances and their config structs | `libs/board/`, `libs/board_<name>/` |
| Services | `services` | control laws, domain state machines, calculations | `libs/<service>/` |
| HAL / OSAL ports | `ports` | project-owned interfaces: device, bus and OS ports (§4) | `libs/ports/` |
| Drivers | `adapters` | chip drivers on bus ports; bus and kernel adapters on the vendor HAL or RTOS; `fake_*` twins | `libs/i2c_sensor/`, `libs/<vendor>_i2c_bus/` |
| Vendor HAL, RTOS, middleware | `platform` | vendor HAL/LL, CMSIS-Driver, RTOS kernel, TCP/IP, BLE host, USB, file systems | targets over `external/` |
| CMSIS / registers | `platform` | CMSIS-Core and the vendor device header (`<device>.h`) | targets over `external/` |

- The HAL of this stack is the project's port set. The vendor HAL is `platform` code, consumed only by bus
  and kernel adapters and kept unmodified ([build/dependencies.md](build/dependencies.md)).
- A chip driver (sensor, radio, display controller) consumes a bus port, never the vendor HAL, so it builds
  unchanged for the host and for every MCU family.
- CMSIS-RTOS2 and CMSIS-Driver are adapter technologies, never port types: a port names no vendor or OS type
  ([architecture/architecture.md](architecture/architecture.md) §3).

## 2. Dependency direction

| Code in | May include | Never includes (greppable) |
|---|---|---|
| services, chip drivers | own headers, `ports`, `common`; services also the public headers of services they link | vendor HAL/LL (`stm32`, `nrfx_`, `esp_`, `fsl_`), CMSIS (`core_cm`, `cmsis_`), RTOS (`FreeRTOS.h`, `zephyr/`, `tx_api.h`, `cmsis_os2.h`), board headers |
| bus and kernel adapters | `ports`, `common`, `platform` | services, board, other adapters |
| board component | every layer | — |
| `ports`, `common` | `common`, language-support libraries | everything else |

- Memory-mapped register access (permit DP-02 in
  [standards/safety-standards-map.md](standards/safety-standards-map.md)) happens only in `platform`, bus
  adapters and the board component; every address comes from the vendor device header.

HARD RULE: vendor HAL, LL, CMSIS and RTOS headers are included only by `platform` components, bus and kernel
adapters and the board component; the host build of §5 and a CI include grep over services, ports and chip
drivers enforce it.

## 3. Driver contract

| Element | Rule |
|---|---|
| Capability | a driver implements one port; it never exports a vendor handle, register pointer or IRQ number |
| Config struct | every board fact arrives in one `const` config struct built by the board component — a chip driver's bus port, 7-bit address, `gpio_line` ports and data-sheet timing; a bus adapter's peripheral instance, pin mux, IRQ and DMA channel numbers |
| Validation | C: `<drv>_create()` checks the config and returns a status; C++: `<Drv>::valid()` is `constexpr` — the board `static_assert`s it on a `constexpr` config, the composition root calls it on a loaded one |
| Instances | C: opaque handle from a static pool of `<DRV>_MAX_INSTANCES` ([examples/c-module-opaque-handle.md](examples/c-module-opaque-handle.md)); C++: an object in static storage owned by the board component |
| Timing class | every port operation is documented as `nonblocking ≤ <measured> µs`, `async → <SIG>` (completion event) or `blocking ≤ timeout` (thread context only) |
| Errors | port-owned codes (`SENSOR_TIMEOUT`); vendor HAL and bus failures are converted inside the driver ([standards/error-handling.md](standards/error-handling.md)) |
| Interrupts | the driver exports `<drv>_isr()` / `on_isr()`; the board's vector-named handler (`EXTI4_IRQHandler`) calls it for the instance it wired; ISR body rules: [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) |
<!-- IF:lowlevel.battery -->
| Power | suspend, resume and runtime PM operations follow [standards/power-management.md](standards/power-management.md) |
<!-- /IF -->

<!-- IF:lowlevel.language=c -->
```c
/* libs/ports/include/<pkg>/ports/sensor.h — device port consumed by services */
#include <stdint.h>
#include <app/common/error_blocks.h> /* APP_BLOCK_SENSOR */
typedef enum { SENSOR_OK = 0, SENSOR_BAD_CONFIG = APP_BLOCK_SENSOR + 1, SENSOR_BUS_FAULT = APP_BLOCK_SENSOR + 3,
               SENSOR_TIMEOUT = APP_BLOCK_SENSOR + 4 } sensor_status_t;  /* catalog: modular-design-c */
struct sensor_ops {           /* the driver's instance is static const (DP-01) */
    /* timing: blocking <= timeout_ms, thread context only */
    sensor_status_t (*read_mc)(void* ctx, uint32_t timeout_ms, int32_t* out_millicelsius);
};
typedef struct { const struct sensor_ops* ops; void* ctx; } sensor_port_t;

/* libs/i2c_sensor/include/<pkg>/i2c_sensor/i2c_sensor.h — chip driver on the i2c_bus port */
typedef struct {
    i2c_bus_port_t bus;       /* wired by the board component */
    uint8_t address;          /* 7-bit */
    uint16_t conversion_ms;   /* data sheet */
} i2c_sensor_config_t;
typedef struct i2c_sensor i2c_sensor_t;  /* opaque; static pool of I2C_SENSOR_MAX_INSTANCES */
APP_NODISCARD sensor_status_t i2c_sensor_create(const i2c_sensor_config_t* cfg, i2c_sensor_t** out);
sensor_port_t i2c_sensor_port(i2c_sensor_t* dev);
void i2c_sensor_isr(i2c_sensor_t* dev);  /* data-ready line; from the board's vector handler */
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/ports/include/<pkg>/ports/sensor.hpp — needs expected.hpp, <chrono>, <cstdint>
namespace app::ports {
class Sensor {
public:
    // timing: blocking <= timeout, thread context only
    [[nodiscard]] virtual expected<std::int32_t, Error> read_millicelsius(
        std::chrono::milliseconds timeout) noexcept = 0;
protected:
    ~Sensor() = default;  // never deleted through the port
};
}  // namespace app::ports
// libs/i2c_sensor/include/<pkg>/i2c_sensor/i2c_sensor.hpp — chip driver on the I2cBus port
namespace app::i2c_sensor {
struct Config { std::uint8_t address; std::uint16_t conversion_ms; };
class I2cSensor final : public ports::Sensor {
public:
    [[nodiscard]] static constexpr bool valid(const Config& c) noexcept {
        return c.address < 0x80U && c.conversion_ms > 0U;
    }
    I2cSensor(ports::I2cBus& bus, const Config& cfg) noexcept;  // board: static_assert(valid(kCfg))
    [[nodiscard]] expected<std::int32_t, Error> read_millicelsius(
        std::chrono::milliseconds timeout) noexcept override;
    void on_isr() noexcept;  // data-ready line; from the board's vector handler
};
}  // namespace app::i2c_sensor
```
<!-- /IF -->

<!-- IF:lowlevel.rtos=zephyr -->
- Zephyr's device model has this shape — `config` from devicetree, `api` as ops table, `data` — so new
  hardware gets a Zephyr driver (`DEVICE_DT_INST_DEFINE`, binding YAML) and an adapter wraps its
  `const struct device*` behind the port. Devicetree plays the board component: drivers take pins, addresses
  and IRQs (`IRQ_CONNECT` with `DT_INST_IRQN`) only from DT macros
  ([standards/platform-sdks.md](standards/platform-sdks.md)).
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
- On Linux the kernel owns registers and interrupts: bus adapters use `/dev/i2c-*`, `/dev/spidev*`, the GPIO
  character device (libgpiod) or IIO; `/dev/mem` mappings and the deprecated `/sys/class/gpio` are forbidden.
<!-- /IF -->

HARD RULE: driver and service sources contain no board fact — no pin, port or peripheral instance, bus
address, IRQ or DMA number, no `#ifdef BOARD_` or `#if defined(STM32` — every one arrives through a config
struct built by the board component.

HARD RULE: every `blocking` port operation takes an explicit timeout; `portMAX_DELAY`, `K_FOREVER`,
`osWaitForever`, `TX_WAIT_FOREVER` and `HAL_MAX_DELAY` never appear in drivers or services.

## 4. Firmware port set

| Port | Operations | Target adapter | Host twin |
|---|---|---|---|
| `clock` | `mono_now()`, `wall_now()` | `dwt_clock`, `<kernel>_clock` ([standards/time-and-clocks.md](standards/time-and-clocks.md)) | `fake_clock`: time moves only when the test advances it |
| `event_bus` | `post()`, `arm()` (time event) | `<kernel>_event_bus`, `qp_event_bus` ([architecture/execution-model.md](architecture/execution-model.md)) | `fake_event_bus`: records every post |
| `i2c_bus` · `spi_device` · `gpio_line` | `transfer()` · `transfer()` · `set()`, `get()` | `<vendor>_i2c_bus` · `<vendor>_spi_device` · `<vendor>_gpio_line` | `fake_i2c_bus` …: scripted transactions; fails on an unexpected or unconsumed one |
| `sensor` · `actuator` | `read_mc()` (C++ `read_millicelsius()`) · `apply()` | chip drivers (`i2c_sensor`) | `fake_sensor` · `fake_actuator` |
| `storage` | `get()`, `put()` | `flash_storage` ([standards/storage-and-nvm.md](standards/storage-and-nvm.md)) | `fake_storage` |
| `uplink` | `publish(class, payload)`; classes `telemetry`, `state`, `alert`, `reply` | `mqtt_uplink`<!-- IF:lowlevel.connectivity --> ([standards/connectivity-protocols.md](standards/connectivity-protocols.md))<!-- /IF --> | `fake_uplink` |
| `watchdog` | `start()`, `feed()` — called only by `wdt_sup` | `<vendor>_watchdog` ([standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md)) | `fake_watchdog` |
<!-- IF:lowlevel.ota -->
| `fw_slot` | `begin()`, `write()`, `verify()`, `request_test_boot()`, `running_unconfirmed()`, `confirm_running()`, `reject_running()` | `mcuboot_fw_slot`, `idf_fw_slot` ([standards/bootloader-and-ota.md](standards/bootloader-and-ota.md)) | `fake_fw_slot` |
<!-- /IF -->

## 5. Host-test seam

- The host preset builds `common`, `ports`, services, chip drivers and `fake_*` adapters with the host
  compiler; vendor HAL, CMSIS, RTOS, bus and kernel adapters and board components are not part of it.
- Chip drivers are tested against scripted bus fakes (address, bytes written, bytes returned), services
  against device-port fakes; frameworks and doubles: [quality/testing.md](quality/testing.md).
- Bus and kernel adapters and the board component are verified on target, in emulation (Renode, QEMU,
  `native_sim`) or on the HIL rig ([quality/testing-and-hil.md](quality/testing-and-hil.md)).

HARD RULE: services, ports and chip drivers build and pass their unit tests in the host preset with no
vendor, CMSIS or RTOS header on the include path; a change that breaks that build is rejected.

## Anti-patterns

- `#include "stm32`, `"nrfx_`, `"esp_`, `"FreeRTOS.h"` in a service or chip driver — consume a port.
- `HAL_I2C_Master_Transmit(` inside a chip driver — call `transfer()` on the `i2c_bus` port.
- `#ifdef BOARD_`, `#if defined(STM32`, `#define LED_PIN` in a driver — config struct from the board.
- `*(volatile uint32_t*)0x4` — the register definition from the vendor device header (DP-02).
- `void USART2_IRQHandler(void)` defined in a driver — define it in the board, call `<drv>_isr()`.
- `portMAX_DELAY`, `K_FOREVER`, `HAL_MAX_DELAY` in a driver or service — pass a timeout.
- A port returning `HAL_StatusTypeDef`, `esp_err_t` or `-errno` — return the port's own codes.
- `const struct device*`, `hal_uart_handle_t` or `I2C_HandleTypeDef*` in a port — wrap it in an adapter.
- `target_link_libraries(i2c_sensor … <vendor>_i2c_bus)` — take the `i2c_bus` port in the config struct.

## Sources

- Beningo, Embedded Basics: APIs vs HALs — https://www.beningo.com/embedded-basics-apis-vs-hals/
- Embedded Artistry, Practical decoupling techniques applied to a C-based radio driver — https://embeddedartistry.com/blog/2019/08/05/practical-decoupling-techniques-applied-to-a-c-based-radio-driver/
- Memfault Interrupt, Practical Design Patterns: Opaque Pointers and Objects in C — https://interrupt.memfault.com/blog/opaque-pointers
- CMSIS 6 releases — https://github.com/ARM-software/CMSIS_6/releases
- STM32Cube 2.0, HAL2 architecture — https://dev.st.com/stm32cube-docs/embedded-software/2.0.0/en/architecture/hal2-architecture.html
- Zephyr, Kconfig tips and best practices — https://docs.zephyrproject.org/latest/build/kconfig/tips.html
- FFF fake function framework — https://github.com/meekrosoft/fff · CMock — https://github.com/ThrowTheSwitch/CMock
- Holzmann, The Power of Ten — https://spinroot.com/gerard/pdf/P10.pdf

See also: [architecture/architecture.md](architecture/architecture.md) ·
[architecture/execution-model.md](architecture/execution-model.md) ·
[standards/modular-design-c.md](standards/modular-design-c.md) ·
[standards/modular-design-cpp.md](standards/modular-design-cpp.md) ·
[quality/testing-and-hil.md](quality/testing-and-hil.md) ·
[examples/feature-example.md](examples/feature-example.md)
