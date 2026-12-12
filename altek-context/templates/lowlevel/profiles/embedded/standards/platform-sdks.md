# Platform SDKs

The RTOS, vendor SDK, CMSIS and HAL releases {{PROJECT_NAME}} builds on — `{{RTOS_NAME}}` for `{{TARGET_MCU}}`
— their support windows, and the conventions each SDK imposes. NOT here: pinning and patching SDK sources
([build/dependencies.md](build/dependencies.md)), ISR and kernel-object rules
([standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md)), which layer may call vendor
code ([architecture/firmware-architecture.md](architecture/firmware-architecture.md)).

## Version catalog (verified 2026-09-28)

| SDK / kernel | Current release | Support window | Notes |
|---|---|---|---|
| FreeRTOS kernel | V11.3.1 (2026-08-21) | through the LTS bundles | V11 line = SMP in mainline, Armv8-M SMP ports |
| FreeRTOS LTS | 202604.01-LTS (2026-08-21; 202604.00-LTS on 2026-04-29) | to 2028-04-30; 202406-LTS ended 2026-06-30 | kernel V11.3.1, FreeRTOS-Plus-TCP V4.4.1, coreMQTT 5.0.2 |
| Zephyr | 4.4.2 (2026-08-07; 4.4.0 on 2026-04-14) | 4.4 to 2027-04-12; 3.7 LTS to 2029-07-27; 4.6 = next LTS (Apr 2027) | six-month cadence, 4.5 due Oct 2026; C17 default since 4.4; Zephyr SDK 1.0.1 (2026-03-26) |
| nRF Connect SDK | v3.4.1 (2026-09-17); v3.4.0 (2026-07-01) = first LTS | 5 years from v3.4.0 (Nordic, 2026-07-02) | Zephyr arrives as `sdk-zephyr` revision `ncs-v3.4.x`, based on Zephyr 4.4 |
| ESP-IDF | v6.1 (2026-08-27); v6.0.3 and v5.5.5 maintained | 30 months per minor: 12 service + 18 maintenance | IDF-FreeRTOS = a V10.5.1-based SMP fork |
| Eclipse ThreadX | v6.5.1.202602 (2026-06-08) | — | 6.4.x = the line with IEC 61508 / ISO 26262 certificates |
| CMSIS | 6.3.0 (2026-01-12) | — | CMSIS-Core, CMSIS-Driver; CMSIS-RTOS2 is an API, not a kernel |
| STM32Cube | 2.0 with HAL2, STM32U5 and STM32C5 first (date unverified) | HAL1 maintained | HAL2 is handle-based (`hal_uart_handle_t`); LL beside it; both over CMSIS |

- [PROJECT_MAP.md](PROJECT_MAP.md) records, per row this repo uses, the pinned release and the vendor's
  support end date; CI compares them with what the build reports (`west list`, `idf.py --version`,
  `tskKERNEL_VERSION_NUMBER`) and fails on a difference.
- Every release compares the pinned line's support end with the product's security support period
  ([security/security-standards.md](security/security-standards.md)); an SDK or kernel bump updates this
  table and PROJECT_MAP.md and reruns the HIL suite and the timing soak
  ([quality/testing-and-hil.md](quality/testing-and-hil.md)).
- Kernels with functional-safety certificates:
  [standards/safety-standards-map.md](standards/safety-standards-map.md).

HARD RULE: no release ships on an SDK, kernel or HAL line past its vendor support end unless an ADR names
the owner of security backports until the product's support period ends.

## CMSIS and vendor HAL

- CMSIS-Core and the device headers come from the pinned CMSIS 6 release and the vendor device pack at the
  version PROJECT_MAP.md records (vendoring rules: [build/dependencies.md](build/dependencies.md)).
- CMSIS-RTOS2, when it is the OSAL, is an API over the pinned kernel — the kernel's catalog row still sets the
  version, the support window and the ISR rules.
<!-- IF:lowlevel.sdk=stm32cube -->
- STM32: a new design on a series that HAL2 covers starts on HAL2; an existing HAL1 code base moves to HAL2
  only by ADR, never file by file inside one image.
<!-- /IF -->

HARD RULE: one peripheral instance, one driver layer — HAL and LL calls never touch the same instance
(`HAL_UART_Transmit(` and `LL_USART_TransmitData8(` on one USART in one image is a defect).

<!-- IF:lowlevel.rtos=zephyr -->
## Zephyr and nRF Connect SDK

| Concern | Home | Rule |
|---|---|---|
| Pins, peripheral instances, addresses, IRQs, flash partitions | devicetree: board DTS, `boards/<board>.overlay` | drivers take them through `DT_*` macros (`DEVICE_DT_GET`, `GPIO_DT_SPEC_GET`) and check `device_is_ready()` at init |
| Features, buffer and stack sizes, log levels | Kconfig: `prj.conf`, `boards/<board>.conf`; application symbols in the app `Kconfig` | release and trace variants are fragments (`release.conf`, `trace.conf`) passed as `EXTRA_CONF_FILE` |
| Several images: MCUboot, application, network core | sysbuild: `sysbuild.conf` | one `west build --sysbuild` builds every image |
| Workspace | `west.yml`; this repo is the manifest repository (west topology T2) | the Zephyr `import` carries a `name-allowlist` of the modules the product uses |

- Kconfig hygiene: `select` only symbols without `depends on` (otherwise `depends on` or `imply`); no
  `default n` (it is the default); every `int` and `hex` symbol has a `default`.
- Zephyr ≥ 4.4 on Cortex-M: `CONFIG_USE_SWITCH=y` (the 4.4 context-switch path); the timing soak reruns
  after the change. The C dialect pin: [standards/language-editions.md](standards/language-editions.md).

HARD RULE: hardware is described only in devicetree — a Kconfig symbol or `#define` that holds a pin number,
a register address or an instance index is a defect.
<!-- /IF -->
<!-- IF:lowlevel.sdk=ncs -->
- nRF Connect SDK: flash partitions live in devicetree — Partition Manager leaves NCS main by end-2026, so
  no new `pm_static.yml` is added; the pin names the `ncs-vX.Y.Z` revision, never an upstream Zephyr version.
<!-- /IF -->

<!-- IF:lowlevel.rtos=freertos -->
## FreeRTOS and ESP-IDF

- The kernel comes from the FreeRTOS-LTS bundle or a kernel release tag; `FreeRTOSConfig.h` exists once per
  image, in its board component (`libs/board/`, `libs/board_<name>/`); the port directory matches the core
  (`portable/GCC/ARM_CM4F` for a Cortex-M4F, `portable/GCC/ARM_CM33_NTZ` for a Cortex-M33 without TrustZone).
- Allocation and assert settings in `FreeRTOSConfig.h`:
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) ·
  [standards/error-handling.md](standards/error-handling.md).
<!-- /IF -->
<!-- IF:lowlevel.sdk=esp-idf -->
ESP-IDF projects (built with `idf.py`) run IDF-FreeRTOS, a V10.5.1-based SMP fork; every FreeRTOS rule of
this repo applies with these deltas:

| Topic | ESP-IDF rule |
|---|---|
| Task creation | `xTaskCreateStaticPinnedToCore(…, core)` with core `0`, `1` or `tskNO_AFFINITY` written out; latency-critical tasks are pinned |
| Critical sections | `portENTER_CRITICAL(&mux)` / `portEXIT_CRITICAL(&mux)` (ISR: `portENTER_CRITICAL_ISR`), one `portMUX_TYPE` per protected datum, initialised `portMUX_INITIALIZER_UNLOCKED` |
| Scheduler suspension | `vTaskSuspendAll()` stops scheduling on the calling core only |
| Configuration | `sdkconfig.defaults` (+ `sdkconfig.defaults.<target>`) is committed and reviewed; the generated `sdkconfig` is never hand-edited |
| Components | own code registers with `idf_component_register()`; managed components are declared in `idf_component.yml` and locked by the committed `dependencies.lock` |
| MQTT | since IDF 6.0 esp-mqtt is the managed component `espressif/mqtt` (v1.1.0, 2026-07-30) |

HARD RULE: on ESP-IDF, `vTaskSuspendAll()` never guards shared data and no critical section is entered
without its `portMUX_TYPE` spinlock.
<!-- /IF -->

<!-- IF:lowlevel.rtos=threadx -->
## Eclipse ThreadX

- `tx_user.h` is the only kernel configuration, kept in the board component and enabled with
  `TX_INCLUDE_USER_DEFINE_FILE`.
- Fixed-size allocation uses block pools (`tx_block_pool_create`, `tx_block_allocate`); byte pools
  (`tx_byte_allocate`) follow the no-heap-after-init rule of
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md).
- A safety claim pins the exact certified 6.4.x release and its safety manual; a 6.5.x release carries no
  certificate until the ThreadX Alliance lists one.
<!-- /IF -->

<!-- IF:lowlevel.target=mcu-baremetal -->
## Bare metal

- Startup and system files (`startup_<device>.s`, `system_<device>.c`) come unedited from the pinned vendor
  device pack; board changes live in the board component.
- Superloop or active objects: [architecture/execution-model.md](architecture/execution-model.md).
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
## Embedded Linux

The distribution builder (Yocto, Buildroot) is the SDK of a Linux target:
[architecture/edge-linux.md](architecture/edge-linux.md).
<!-- /IF -->

## Anti-patterns

- `CONFIG_*_PIN=`, `CONFIG_*_ADDR=` or `#define *_PIN` for board wiring — devicetree (`DT_*` macros).
- `select FOO` where `FOO` has `depends on`; `default n` lines — `depends on` / `imply`; delete the line.
- `revision: main` or another branch in `west.yml` — a tag or SHA (pinning: build/dependencies.md).
- `HAL_UART_*(` and `LL_USART_*(` on the same instance — one driver layer per instance.
- `xTaskCreate(` or `xTaskCreateStatic(` in ESP-IDF code — `xTaskCreateStaticPinnedToCore(` with the core.
- `vTaskSuspendAll()` around shared data, or `portENTER_CRITICAL()` without a `portMUX_TYPE`, on ESP-IDF.
- A hand-edited `sdkconfig` diff with no matching `sdkconfig.defaults` change.
- A new `pm_static.yml` in an nRF Connect SDK project; an upstream Zephyr version given as the NCS pin.
- FreeRTOS 202406-LTS in the build (support ended 2026-06-30) — 202604-LTS.
- A second `FreeRTOSConfig.h` or `tx_user.h` in the tree — one per image, in the board component.
- A vendor SDK or HAL version that appears in the build but not in PROJECT_MAP.md.

## Sources

- FreeRTOS-Kernel History.txt — https://github.com/FreeRTOS/FreeRTOS-Kernel/blob/main/History.txt
- FreeRTOS-LTS 202604.01 manifest — https://github.com/FreeRTOS/FreeRTOS-LTS/blob/202604.01-LTS/manifest.yml
- Zephyr 4.4.0 release notes — https://docs.zephyrproject.org/latest/releases/release-notes-4.4.html
- Zephyr Release Management — https://github.com/zephyrproject-rtos/zephyr/wiki/Release-Management
- Zephyr Kconfig tips and best practices — https://docs.zephyrproject.org/latest/build/kconfig/tips.html
- Interrupt: Practical Zephyr, west workspaces — https://interrupt.memfault.com/blog/practical_zephyr_west
- Zephyr SDK releases — https://github.com/zephyrproject-rtos/sdk-ng/releases
- nRF Connect SDK v3.3.0 release notes — https://nrfconnectdocs.nordicsemi.com/ncs/latest/nrf/releases_and_maturity/releases/release-notes-3.3.0.html
- Nordic: nRF Connect SDK 3.4.0 LTS — https://devzone.nordicsemi.com/nordic/nordic-blog/b/blog/posts/nrf-connect-sdk-gets-long-term-support-with-version-3-4-0
- ESP-IDF versions and support periods — https://docs.espressif.com/projects/esp-idf/en/stable/esp32/versions.html
- ESP-IDF FreeRTOS (IDF) — https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-reference/system/freertos_idf.html
- ESP-MQTT — https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-reference/protocols/mqtt.html
- Eclipse ThreadX releases — https://github.com/eclipse-threadx/threadx/releases
- ThreadX Alliance safety certifications — https://threadxalliance.org/subscription/safety-certifications
- CMSIS 6 releases — https://github.com/ARM-software/CMSIS_6/releases
- STM32Cube 2.0 HAL2 architecture — https://dev.st.com/stm32cube-docs/embedded-software/2.0.0/en/architecture/hal2-architecture.html
- STM32U5 HAL2 and LL drivers overview — https://dev.st.com/stm32cube-docs/stm32u5-hal2/2.0.0-beta.1.1/docs/overview/hal_ll_drivers_overview.html

See also: [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) ·
[architecture/firmware-architecture.md](architecture/firmware-architecture.md) ·
[build/dependencies.md](build/dependencies.md) · [build/cmake.md](build/cmake.md) ·
[standards/safety-standards-map.md](standards/safety-standards-map.md) ·
[security/security-standards.md](security/security-standards.md)
