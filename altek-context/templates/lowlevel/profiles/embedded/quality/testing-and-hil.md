# Embedded testing and HIL

The firmware test tiers above the unit-test contract: driver tests on scripted port fakes, emulation, Twister,
the HIL rig, on-target suites and the release soak. NOT here: frameworks, names, doubles and coverage gates
([quality/testing.md](quality/testing.md)); what the host preset builds
([architecture/firmware-architecture.md](architecture/firmware-architecture.md) §5); sanitizers and fuzzing
([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)); jobs and runners
([quality/ci-pipeline.md](quality/ci-pipeline.md)).

## 1. Tiers

A test lives in the lowest tier that can prove its claim; HIL runs only what host and emulation cannot.

| Tier | Proves | Runs on | CI job | Gate |
|---|---|---|---|---|
| host | services, chip drivers on scripted bus fakes, parsers, state machines | CI host, host presets | `build-test`, `coverage`, `asan-ubsan`, `tsan` (pr) | 100 % pass; [quality/testing.md](quality/testing.md) §6 |
| emulation | boot, kernel integration, bus and kernel adapters on peripheral models, multi-node protocol runs | §3 emulators | `emulation` (pr) | 100 % pass; ≤ 60 s per test (Twister default) |
<!-- IF:lowlevel.hil -->
| HIL | real peripherals, fault paths, update path, timing marks (§5) | the rig (§4) | `hil` (nightly, release) | 100 % pass; console log archived |
<!-- /IF -->
| soak | budgets hold for ≥ 24 h under the production duty cycle | {{TARGET_MCU}} boards, release image | release candidate | §6 |

HARD RULE: timing, jitter, stack and power budgets are proven on {{TARGET_MCU}} hardware, stack depth also by
the target compiler's `-fstack-usage` output; a figure from `native_sim`, QEMU, Renode or a host run is never
budget evidence.

## 2. Host tier

- Chip drivers run against the scripted bus twins (`fake_i2c_bus`, `fake_spi_device`, `fake_gpio_line`) of
  [architecture/firmware-architecture.md](architecture/firmware-architecture.md) §4, services against
  device-port fakes.
- A host test drives an interrupt by calling the driver's `<drv>_isr()` (C) or `on_isr()` (C++); the board's
  vector-named handler never links into a host test.
- Code that calls a kernel API lives in a kernel adapter, outside the host build; its tests run in emulation.

HARD RULE: every status a hardware port can return — each `<port>_status_t` enumerator in C, each `ErrorCode`
the port documents in C++ — is scripted by at least one host test of every component that consumes the port.

<!-- IF:lowlevel.language=c -->
```c
/* libs/i2c_sensor/tests/test_i2c_sensor.c — Unity; s_bus (fake_i2c_bus) and s_dev are set up in setUp() */
void test_i2c_sensor_returns_bus_fault_when_bus_nacks(void)
{
    static const uint8_t k_cmd[] = { 0xE3u };
    fake_i2c_bus_expect(&s_bus, 0x48u, k_cmd, sizeof k_cmd, NULL, 0u, I2C_BUS_NACK); /* scripted fault */
    const sensor_port_t port = i2c_sensor_port(s_dev);
    int32_t mc = 0;
    TEST_ASSERT_EQUAL(SENSOR_BUS_FAULT, port.ops->read_mc(port.ctx, 10u, &mc));
    fake_i2c_bus_verify(&s_bus);          /* fails on an unexpected or unconsumed transaction */
}
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/i2c_sensor/tests/i2c_sensor_test.cpp — GoogleTest; FakeI2cBus is the i2c_bus host twin
TEST(I2cSensorTest, ReturnsBusFaultWhenBusNacks)
{
    app::fake_i2c_bus::FakeI2cBus bus;
    bus.expect(0x48, kReadCommand).fail(app::ErrorCode::kI2cBusNack);  // scripted fault
    app::i2c_sensor::I2cSensor sensor{bus, kConfig};
    const auto result = sensor.read_millicelsius(std::chrono::milliseconds{10});
    ASSERT_FALSE(result.has_value());
    EXPECT_EQ(result.error().code, app::ErrorCode::kSensorBusFault);
    bus.verify();                         // every scripted transaction consumed
}
```
<!-- /IF -->

## 3. Emulation tier

| Emulator | Use for | Limit |
|---|---|---|
| Zephyr `native_sim` | kernel-using code as a host executable: ztest suites, gcov coverage | peripherals only through emulated drivers; simulated time |
| QEMU (Cortex-M3 `mps2-an385`, Zephyr `qemu_*` boards) | boot, fault handling, MPU, the kernel on the target ISA | few peripheral models; not cycle-accurate |
| Renode: `.repl` platform, `.resc` script, Robot Framework `.robot` suites via `renode-test` | peripheral models, multi-node radio and network scenarios | only modelled peripherals; virtual time |
| FreeRTOS POSIX port (`portable/ThirdParty/GCC/Posix`) | FreeRTOS kernel semantics on the host | no interrupt or priority realism |
| Wokwi CI (`wokwi-cli`) | ESP32 and RP2040 boards with virtual parts | cloud simulation — the image leaves CI, so adoption needs an ADR |

- An emulation test asserts on ztest, pytest or Robot results or on console lines and ends within 60 s; a
  longer `timeout:` carries a comment with the reason.
<!-- IF:lowlevel.rtos=zephyr -->
- Twister runs every Zephyr suite: a directory with `testcase.yaml` (harness `ztest`, `console`, `gtest`,
  `pytest` or `robot`) under a component's `tests/`, `tests/integration/<scenario>/` or `tests/hil/<board>/`;
  a hardware need is declared as `harness_config: fixture: <name>`.

```sh
west twister -T libs -T tests/integration --integration --inline-logs       # emulation job
west twister -T tests/hil --device-testing --hardware-map hardware-map.yml  # hil job
west twister -p native_sim -T libs --coverage --coverage-tool gcovr         # host coverage report (§7)
```
<!-- /IF -->

<!-- IF:lowlevel.hil -->
## 4. HIL rig

| Element | Contract |
|---|---|
| Runner | the self-hosted `hil` runner and its fork restriction: [quality/ci-pipeline.md](quality/ci-pipeline.md) §5 |
| Rig record | per board: probe ID, console device, power-switch channel, fixture names — Twister `hardware-map.yml` generated on the rig (`--generate-hardware-map`), or `tests/hil/<board>/rig.yaml` for pytest rigs |
| Claim | one job per board at a time; the pytest fixture or Twister claims the board and releases it on exit |
| Flash | probe-rs 0.32.0 (2026-07-22), OpenOCD or the vendor CLI, with read-back verification |
| Power and reset | a switchable supply per board for power-cycle and brown-out cases; reset through the probe |
| Console | UART or RTT captured from power-on to the end of the job and archived with the run |
| Fixtures | stimulus wired per board — loopback, sensor emulator, bus peer, RF enclosure — referenced only by fixture name |
| Golden unit | one board running the last release; its self-test runs before every DUT job |

HARD RULE: the `hil` job flashes only the image the `cross-<target>` job built in the same pipeline, after
checking its SHA-256 — the rig never builds firmware.

HARD RULE: the golden unit passes its self-test before any DUT job; a golden failure takes the rig offline and
reports an infrastructure failure, never a product test result.

- Tests read device paths, probe IDs and addresses from the rig record; `tests/hil/` holds no such literal.
- A HIL test that fails and passes on one commit is `flaky` per [quality/testing.md](quality/testing.md) §5.
<!-- /IF -->

Without a rig (`lowlevel.hil` unset), each release candidate runs the §5 suites by hand on a bench board and
attaches the console log to the release.

## 5. On-target suites

| Suite | Content | Cadence | Pass |
|---|---|---|---|
| smoke | boot, version and build ID on the console, reset cause, adapter self-test | every run | every item in the console log |
| peripherals | every bus and kernel adapter on its real peripheral with its fixture | nightly | 100 % pass |
| faults | watchdog expiry, fault handler, boot-loop counter | nightly | reset cause, coredump and safe mode as [standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) specifies |
| timing | cycle-counter marks on ISR, tick and driver paths | nightly | the rows of [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) |
<!-- IF:lowlevel.ota -->
| update | previous release → candidate, confirm, forced revert, power cut during download and swap | release candidate | [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md) |
<!-- /IF -->

## 6. Release soak

| Item | Rule |
|---|---|
| Duration | ≥ 24 h in one uninterrupted run |
| Image and boards | the release image on ≥ 1 board per `cross-<target>` target |
| Load | the production configuration and duty cycle: connectivity, sensor and telemetry rates |
| Recorded | min, max and mean per timing path; stack high-water mark per task; resets, faults and dropped log messages by cause |
| Pass | zero unexpected resets or faults; timing within [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md), stacks within [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) |
<!-- IF:lowlevel.battery -->
| Power | current per power state and the soak average, within the budget table of [standards/power-management.md](standards/power-management.md) |
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
| Real-time | the `cyclictest` acceptance run of [architecture/edge-linux.md](architecture/edge-linux.md) §5 runs inside the soak |
<!-- /IF -->

HARD RULE: an embedded release is published only after a soak of ≥ 24 h on target with the release image, zero
unexpected resets or faults and every recorded value within its budget.

## 7. Coverage and target-only code

- The gates of [quality/testing.md](quality/testing.md) §6 are measured on host builds only.
- Code outside the host build — bus and kernel adapters, board components, startup code, vector table,
  linker script — is listed in `docs/testing/target-only.md` with the emulation or HIL test that exercises
  each entry.

## Anti-patterns

- A driver test file that scripts only successful transactions — script every port status (§2).
- `#ifdef HOST`, `#if defined(__x86_64__)`, `#ifndef __arm__` in `libs/*/src/` — the preset links the twin.
- A cycle count, latency, stack or current figure from `native_sim`, QEMU, Renode or the host cited as budget
  evidence — measure on {{TARGET_MCU}}.
- `timeout:` above 60 in a `testcase.yaml` without a reason comment on the same line.
- `/dev/ttyACM`, `/dev/ttyUSB`, a probe serial number or an IP literal under `tests/hil/` — the rig record.
- `west build`, `idf.py build` or `cmake --build` in the `hil` job — flash the `cross-<target>` artifact.
- A HIL job re-run until green — label the test `flaky` with an issue; a golden failure is a rig incident.
- A soak shorter than 24 h, restarted mid-run, or on a debug image — the release image, one full run.
- A target-only file without a row in `docs/testing/target-only.md` — add it with its emulation or HIL test.

## Sources

- Zephyr Test Runner (Twister) — https://docs.zephyrproject.org/latest/develop/twister/index.html
- Antmicro Renode — https://antmicro.com/platforms/renode/ · Wokwi CI — https://docs.wokwi.com/wokwi-ci/getting-started
- Golioth, automated hardware testing using pytest — https://blog.golioth.io/automated-hardware-testing-using-pytest/ · HIL testing part 2 — https://blog.golioth.io/golioth-hil-testing-part2/
- Better Devices, self-hosted CI runners for embedded E2E testing — https://betterdevices.io/blog/self-hosted-ci-runners-embedded-e2e-testing/
- probe-rs — https://probe.rs/ · FFF — https://github.com/meekrosoft/fff · Ceedling — https://github.com/ThrowTheSwitch/Ceedling
- Memfault, OTA update checklist (brown-out and mid-flash reset tests) — https://memfault.com/blog/ota-update-checklist-for-embedded-devices/
- Zephyr, executing time functions — https://docs.zephyrproject.org/latest/kernel/timing_functions/index.html

See also: [quality/testing.md](quality/testing.md) · [quality/ci-pipeline.md](quality/ci-pipeline.md) ·
[architecture/firmware-architecture.md](architecture/firmware-architecture.md) ·
[standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) ·
[examples/feature-example.md](examples/feature-example.md)
