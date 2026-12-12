# Example: feature — sensor driver to telemetry

One feature through every firmware layer of {{PROJECT_NAME}}: an I2C temperature-sensor driver, a `thermal`
service that samples it once per release, raises and clears a high-temperature alert and publishes telemetry,
the wiring, and the host and HIL tests. Rules stay in the docs linked below; the numbers are feature values.

## 1. Walkthrough

| # | Step | Files (package `app`) | Owner |
|---|---|---|---|
| 1 | reserve `APP_BLOCK_I2C_SENSOR`, `APP_BLOCK_THERMAL` (next free multiples of 1000); C++: their `ErrorCode` enumerators | `libs/common/include/app/common/error_blocks.h` | [standards/error-handling.md](standards/error-handling.md) |
| 2 | chip driver: consumes the `i2c_bus` port, implements the `sensor` port (§2) | `libs/i2c_sensor/` · `adapters` | [architecture/firmware-architecture.md](architecture/firmware-architecture.md) §3 |
| 3 | service: one run-to-completion step per release (§3) | `libs/thermal/` · `services` | [architecture/execution-model.md](architecture/execution-model.md) §2 |
| 4 | wiring and records: composition root, catalog row, budget row and probe (§4) | `libs/board/`, `libs/app/src/` | [architecture/architecture.md](architecture/architecture.md) §4 |
| 5 | tests: driver on the scripted bus twin, service on port fakes, HIL checks (§5) | `libs/*/tests/`, `tests/hil/<board>/` | [quality/testing-and-hil.md](quality/testing-and-hil.md) |
| 6 | PR: Measurement block for the new step, checklist | PR description | [development/ai-rules.md](development/ai-rules.md) §6 · [development/feature-checklist.md](development/feature-checklist.md) |

- A `sensor` read blocks (`≤ timeout`), so `thermal` is a periodic RTOS task; a superloop or active-object
  build first adds an `async` read ([architecture/execution-model.md](architecture/execution-model.md) §2).
<!-- IF:lowlevel.connectivity -->
- Channel 1 (temperature, m°C) goes out in the `telemetry` class and channel 2 (thermal state) in the
  `alert` class of the `uplink` port; topics and QoS:
  [standards/connectivity-protocols.md](standards/connectivity-protocols.md); alerts are never dropped
  ([standards/device-management-and-fleet.md](standards/device-management-and-fleet.md)).
<!-- /IF -->

## 2. Driver

<!-- IF:lowlevel.language=c -->
```c
/* libs/i2c_sensor/include/app/i2c_sensor/i2c_sensor.h — chip driver; Allocation: static pool */
#pragma once
#include <app/common/compiler.h>     /* APP_NODISCARD */
#include <app/common/error_blocks.h> /* APP_BLOCK_I2C_SENSOR */
#include <app/ports/i2c_bus.h>
#include <app/ports/sensor.h>

#include <stdint.h>
typedef enum { I2C_SENSOR_OK = 0, I2C_SENSOR_BAD_CONFIG = APP_BLOCK_I2C_SENSOR + 1,
               I2C_SENSOR_POOL_EXHAUSTED = APP_BLOCK_I2C_SENSOR + 2 } i2c_sensor_status_t;
typedef struct { uint8_t address; uint16_t conversion_ms; } i2c_sensor_config_t;
typedef struct i2c_sensor i2c_sensor_t; /* pool of I2C_SENSOR_MAX_INSTANCES, set by the build */
APP_NODISCARD i2c_sensor_status_t i2c_sensor_create(const i2c_sensor_config_t* cfg,
                                                    i2c_bus_port_t bus, i2c_sensor_t** out);
void i2c_sensor_destroy(i2c_sensor_t* self);
sensor_port_t i2c_sensor_port(i2c_sensor_t* self);
```
```c
/* libs/i2c_sensor/src/i2c_sensor.c (excerpt) — create()/destroy(): the pool code of
 * examples/c-module-opaque-handle.md §3 behind config_ok(); i2c_sensor_status_str() not repeated */
#include <app/i2c_sensor/i2c_sensor.h>

#include <limits.h>
#include <stdbool.h>
enum { ADDR_LIMIT = 0x80, CMD_READ_RESULT = 0xE3, LSB_NUM_MC = 125, LSB_DEN = 16 }; /* data sheet */
struct i2c_sensor {
    i2c_sensor_config_t cfg; /* copied in create */
    i2c_bus_port_t bus;
    bool in_use;
};
static bool config_ok(const i2c_sensor_config_t* cfg) { /* pure */
    return cfg->address < ADDR_LIMIT && cfg->conversion_ms > 0u;
}
static sensor_status_t read_mc(void* ctx, uint32_t timeout_ms, int32_t* out_mc) {
    const i2c_sensor_t* const self = ctx;
    static const uint8_t k_cmd[] = {CMD_READ_RESULT}; /* reply: 2 bytes, MSB first */
    uint8_t rx[2] = {0u, 0u};
    const i2c_bus_status_t st = self->bus.ops->transfer(self->bus.ctx, self->cfg.address, k_cmd,
                                                        sizeof k_cmd, rx, sizeof rx, timeout_ms);
    if (st != I2C_BUS_OK) { /* every bus code ends here */
        return st == I2C_BUS_TIMEOUT ? SENSOR_TIMEOUT : SENSOR_BUS_FAULT;
    }
    const int32_t raw = (int32_t)(((uint32_t)rx[0] << CHAR_BIT) | rx[1]); /* 0 … UINT16_MAX */
    *out_mc = (raw > INT16_MAX ? raw - (UINT16_MAX + 1) : raw) * LSB_NUM_MC / LSB_DEN;
    return SENSOR_OK;
}
static const struct sensor_ops k_ops = {.read_mc = read_mc};
sensor_port_t i2c_sensor_port(i2c_sensor_t* self) {
    return (sensor_port_t){.ops = &k_ops, .ctx = self};
}
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/i2c_sensor/src/i2c_sensor.cpp — I2cSensor of architecture/firmware-architecture.md §3, with
// members ports::I2cBus& bus_, Config cfg_; the part converts continuously: on_isr() unwired
#include <app/i2c_sensor/i2c_sensor.hpp>

#include <array>
#include <climits>
#include <cstdint>
namespace app::i2c_sensor {
constexpr std::array<std::uint8_t, 1> kReadResult{0xE3}; // data sheet: latest conversion, MSB first
constexpr std::int32_t kLsbNumMc = 125;                   // data sheet: 1 LSB = 125 / 16 m°C
constexpr std::int32_t kLsbDen = 16;
constexpr auto to_sensor = [](Error e) noexcept { // every bus code ends here
    return Error{e.code == ErrorCode::kI2cBusTimeout ? ErrorCode::kSensorTimeout
                                                     : ErrorCode::kSensorBusFault, e.detail};
};
I2cSensor::I2cSensor(ports::I2cBus& bus, const Config& cfg) noexcept : bus_{bus}, cfg_{cfg} {}
expected<std::int32_t, Error>
I2cSensor::read_millicelsius(std::chrono::milliseconds timeout) noexcept {
    std::array<std::uint8_t, 2> rx{};
    return bus_.transfer(cfg_.address, kReadResult, rx, timeout)
        .transform_error(to_sensor)
        .transform([&rx] {
            const std::int32_t raw = (rx[0] << CHAR_BIT) | rx[1]; // 0 … UINT16_MAX
            return (raw > INT16_MAX ? raw - (UINT16_MAX + 1) : raw) * kLsbNumMc / kLsbDen;
        });
}
} // namespace app::i2c_sensor
```
<!-- /IF -->

## 3. Service

<!-- IF:lowlevel.language=c -->
```c
/* libs/thermal/include/app/thermal/thermal.h — service; Allocation: static pool */
#pragma once
#include <app/common/compiler.h>
#include <app/common/error_blocks.h> /* APP_BLOCK_THERMAL */
#include <app/ports/clock.h>
#include <app/ports/event_bus.h> /* app_event_t */
#include <app/ports/sensor.h>
#include <app/ports/uplink.h>

#include <stdint.h>
enum { THERMAL_SIG_SAMPLE = 1 }; /* the only signal: dispatched by the executor at each release */
typedef enum { THERMAL_OK = 0, THERMAL_BAD_CONFIG = APP_BLOCK_THERMAL + 1,
               THERMAL_POOL_EXHAUSTED = APP_BLOCK_THERMAL + 2 } thermal_status_t;
typedef enum { THERMAL_NORMAL = 0, THERMAL_HIGH = 1 } thermal_state_t; /* channel 2 values */
typedef struct {
    uint32_t read_timeout_ms; /* inside the step budget of the task-catalog row */
    int32_t high_mc;          /* HIGH at or above; NORMAL at or below high_mc - hysteresis_mc */
    int32_t hysteresis_mc;
} thermal_config_t;
typedef struct thermal thermal_t;
APP_NODISCARD thermal_status_t thermal_create(const thermal_config_t* cfg, sensor_port_t sensor,
                                              uplink_port_t uplink, clock_port_t clock,
                                              thermal_t** out);
void thermal_destroy(thermal_t* self);
void thermal_start(thermal_t* self);                          /* publishes the initial state */
void thermal_dispatch(thermal_t* self, const app_event_t* e); /* one run-to-completion step */
APP_NODISCARD thermal_state_t thermal_state(const thermal_t* self);
APP_NODISCARD uint32_t thermal_failures(const thermal_t* self); /* diagnostics: failed reads */
```
```c
/* libs/thermal/src/thermal.c (excerpt) — create()/destroy(): the pool code of
 * examples/c-module-opaque-handle.md §3 behind config_ok(); thermal_status_str() not repeated */
#include <app/thermal/thermal.h>

#include <app/common/app_assert.h>

#include <stdbool.h>
enum { CH_TEMPERATURE = 1, CH_THERMAL_STATE = 2 }; /* telemetry channel ids */
struct thermal {
    thermal_config_t cfg;
    sensor_port_t sensor;
    uplink_port_t uplink;
    clock_port_t clock;
    thermal_state_t state;
    uint32_t failures; /* failed reads since boot */
    bool in_use;
};
static bool config_ok(const thermal_config_t* c) { /* pure */
    return c->read_timeout_ms > 0u && c->hysteresis_mc >= 0;
}
static thermal_state_t classify(const thermal_config_t* c, thermal_state_t now, int32_t mc) {
    const bool held = now == THERMAL_HIGH && mc > c->high_mc - c->hysteresis_mc;
    return (mc >= c->high_mc || held) ? THERMAL_HIGH : THERMAL_NORMAL;
}
static void publish(thermal_t* self, uplink_class_t cls, uint16_t channel, int32_t value) {
    const uplink_record_t rec = {.channel = channel, .value = value,
                                 .at = self->clock.ops->wall_now(self->clock.ctx)};
    (void)self->uplink.ops->publish(self->uplink.ctx, cls, &rec); /* discard: counted by adapter */
}
void thermal_start(thermal_t* self) {
    publish(self, UPLINK_ALERT, CH_THERMAL_STATE, (int32_t)self->state);
}
void thermal_dispatch(thermal_t* self, const app_event_t* e) {
    APP_ASSERT(e->sig == THERMAL_SIG_SAMPLE); /* any other signal is a wiring bug */
    int32_t mc = 0;
    if (self->sensor.ops->read_mc(self->sensor.ctx, self->cfg.read_timeout_ms, &mc) != SENSOR_OK) {
        ++self->failures; /* nothing is published for a failed read */
        return;
    }
    publish(self, UPLINK_TELEMETRY, CH_TEMPERATURE, mc);
    const thermal_state_t next = classify(&self->cfg, self->state, mc);
    if (next != self->state) {
        self->state = next;
        publish(self, UPLINK_ALERT, CH_THERMAL_STATE, (int32_t)next);
    }
}
thermal_state_t thermal_state(const thermal_t* self) { return self->state; }
uint32_t thermal_failures(const thermal_t* self) { return self->failures; }
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/thermal/include/app/thermal/thermal_monitor.hpp — Allocation: static; header-only service
#pragma once
#include <app/common/app_assert.h>
#include <app/ports/clock.hpp>
#include <app/ports/event_bus.hpp>
#include <app/ports/sensor.hpp>
#include <app/ports/uplink.hpp>

#include <chrono>
#include <cstdint>
namespace app::thermal {
inline constexpr std::uint16_t kSigSample = 1; // the only signal, dispatched once per release
enum class State : std::uint8_t { kNormal = 0, kHigh = 1 }; // channel 2 values
struct Config { // HIGH at or above high_mc; NORMAL again at or below high_mc - hysteresis_mc
    std::chrono::milliseconds read_timeout; // inside the step budget of the task-catalog row
    std::int32_t high_mc;
    std::int32_t hysteresis_mc;
    [[nodiscard]] constexpr bool valid() const noexcept {
        return read_timeout.count() > 0 && hysteresis_mc >= 0;
    }
};
[[nodiscard]] constexpr State classify(const Config& c, State now, std::int32_t mc) noexcept {
    const bool held = now == State::kHigh && mc > c.high_mc - c.hysteresis_mc;
    return (mc >= c.high_mc || held) ? State::kHigh : State::kNormal;
}
class ThermalMonitor {
  public:
    ThermalMonitor(ports::Sensor& sensor, ports::Uplink& uplink, ports::Clock& clock,
                   const Config& cfg) noexcept // the composition root static_asserts cfg.valid()
        : sensor_{sensor}, uplink_{uplink}, clock_{clock}, cfg_{cfg} {}
    void start() noexcept { publish_state(); } // initial state
    void dispatch(const ports::Event& e) noexcept { // one run-to-completion step
        APP_ASSERT(e.sig == kSigSample);            // any other signal is a wiring bug
        const auto mc = sensor_.read_millicelsius(cfg_.read_timeout);
        if (!mc) {
            ++failures_; // nothing is published for a failed read
            return;
        }
        publish(ports::UplinkClass::kTelemetry, kChTemperature, *mc);
        if (const State next = classify(cfg_, state_, *mc); next != state_) {
            state_ = next;
            publish_state();
        }
    }
    [[nodiscard]] State state() const noexcept { return state_; }
    [[nodiscard]] std::uint32_t failures() const noexcept { return failures_; } // diagnostics

  private:
    static constexpr std::uint16_t kChTemperature = 1; // telemetry channel ids
    static constexpr std::uint16_t kChThermalState = 2;
    void publish_state() noexcept {
        publish(ports::UplinkClass::kAlert, kChThermalState, static_cast<std::int32_t>(state_));
    }
    void publish(ports::UplinkClass cls, std::uint16_t channel, std::int32_t value) noexcept {
        // discard: the uplink adapter counts its own drops
        static_cast<void>(uplink_.publish(cls, {channel, value, clock_.wall_now()}));
    }
    ports::Sensor& sensor_;
    ports::Uplink& uplink_;
    ports::Clock& clock_;
    Config cfg_;
    State state_{State::kNormal};
    std::uint32_t failures_{}; // failed reads since boot
};
} // namespace app::thermal
```
<!-- /IF -->

## 4. Wiring and records

| Record | This feature |
|---|---|
<!-- IF:lowlevel.language=c -->
| Composition root `libs/app/src/main.c` | `i2c_sensor_create(&board_temp_sensor_cfg, board_i2c1_port(), &temp)`, then `thermal_create(&k_thermal_cfg, i2c_sensor_port(temp), uplink, clock, &thermal)` with `k_thermal_cfg` = {10 ms, 85 000, 2 000} and `board_temp_sensor_cfg` = {`0x48`, 125 ms}; each status goes through `app_require()` (boot-failure path) |
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
| Composition root `libs/app/src/main.cpp` | `static_assert(kThermalConfig.valid() && I2cSensor::valid(board::kTempSensor))`, then static objects `I2cSensor temp{board::i2c1(), board::kTempSensor}` and `ThermalMonitor thermal{temp, uplink, clock, kThermalConfig}`, `kThermalConfig` = {10 ms, 85 000, 2 000}, `board::kTempSensor` = {`0x48`, 125 ms} |
<!-- /IF -->
| Task catalog ([architecture/execution-model.md](architecture/execution-model.md) §4) | `thermal` · task · 1 Hz, drift-free release ([standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) §5) · next release · 15 ms · below `ctrl` · core 0 · stack measured · — · `yes 2 s`: the task glue checks in after each step ([standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md)) |
| Budget table | thermal sample · release → records queued · 15 ms, so the 10 ms read timeout plus publish stays ≤ 80 % · measured max · `probe_thermal_sample`, recorded by the task glue from the release to the end of `dispatch`; the probe and `failures` join the device diagnostics |

## 5. Tests

| Tier | Cases — mechanics, names and doubles: [quality/testing.md](quality/testing.md) §2–3 |
|---|---|
| host · `libs/i2c_sensor/tests/` | on the scripted `fake_i2c_bus`: reply `0x0C 0x80` → 25 000 m°C, `0xFF 0x38` → −1 562 m°C; OK, NACK and timeout each → its `sensor` code (the NACK case is the sample of [quality/testing-and-hil.md](quality/testing-and-hil.md) §2); address `0x80` or `conversion_ms` 0 → bad config; a drained pool → pool exhausted (C) |
| host · `libs/thermal/tests/` | on `fake_sensor`, `fake_uplink`, `fake_clock`: HIGH at `high_mc`; still HIGH inside the band; NORMAL at `high_mc − hysteresis_mc`; one alert record per transition, stamped by `wall_now()`; a failed read publishes nothing and adds 1 to `failures`; `start()` publishes the initial state |
<!-- IF:lowlevel.hil -->
| HIL · `tests/hil/<board>/test_thermal.py` | fixtures `dut`, `sensor_emulator`, `telemetry` from the rig ([quality/testing-and-hil.md](quality/testing-and-hil.md) §4): emulator at 25 000 m°C for 10 s → 9–11 channel-1 records of 25 000 and `probe_thermal_sample` overruns 0; 85 000 → channel-2 record `1` within 3 s; 83 500 (inside the band) → no channel-2 record for 3 s; 83 000 → record `0` within 3 s; emulator NACKs for 5 s → no channel-1 record, `failures` ≥ 4, sampling resumes after release |
<!-- /IF -->

Without a rig, the HIL cases run by hand on a bench board for each release candidate.

## Anti-patterns

- `HAL_I2C_Master_Transmit(`, `#include "stm32` in `libs/i2c_sensor/` — `transfer()` on the port.
- `return I2C_BUS_NACK;` in `read_mc`, a bus `ErrorCode` out of `read_millicelsius` — convert it.
- `(int16_t)` on the raw reply; `float` or `0.5` in the conversion — integer m°C, `raw > INT16_MAX`.
- `vTaskDelay(` or a wait loop inside `thermal_dispatch` — the executor releases each step.
- `APP_LOG_INF(` per sample, or probe code inside the service — telemetry, and the task glue measures.
- A driver test scripting only the good reply — every `i2c_bus` status.

## Sources

- Beningo, Embedded Basics: APIs vs HALs — https://www.beningo.com/embedded-basics-apis-vs-hals/
- Embedded Artistry, decoupling a C-based radio driver — https://embeddedartistry.com/blog/2019/08/05/practical-decoupling-techniques-applied-to-a-c-based-radio-driver/
- Quantum Leaps, Active Object pattern — https://www.state-machine.com/active-object · FFF — https://github.com/meekrosoft/fff · Ceedling — https://github.com/ThrowTheSwitch/Ceedling · GoogleTest — https://github.com/google/googletest/releases
- Golioth, automated hardware testing using pytest — https://blog.golioth.io/automated-hardware-testing-using-pytest/ · EMQX, MQTT client development best practices — https://docs.emqx.com/en/cloud/latest/best_practices/client_development.html

See also: [architecture/firmware-architecture.md](architecture/firmware-architecture.md) ·
[architecture/execution-model.md](architecture/execution-model.md) ·
[quality/testing-and-hil.md](quality/testing-and-hil.md) · [examples/README.md](examples/README.md) ·
[examples/isr-to-task-pipeline.md](examples/isr-to-task-pipeline.md)
