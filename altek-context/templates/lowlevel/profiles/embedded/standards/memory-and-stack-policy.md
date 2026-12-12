# Memory and Stack Policy

Where every byte of {{TARGET_MCU}}'s {{FLASH_KB}} KiB flash and {{RAM_KB}} KiB RAM goes: no heap after init,
static kernel objects, pools and ETL containers, stack sizing and guards, and the linker-map budget. NOT
ownership and allocation tiers ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)), NOT
buffer bounds ([standards/buffers-and-strings.md](standards/buffers-and-strings.md)).

<!-- IF:lowlevel.target=embedded-linux -->
Linux processes of the product follow [standards/memory-and-ownership.md](standards/memory-and-ownership.md)
and [architecture/edge-linux.md](architecture/edge-linux.md); this doc governs its MCU co-processors.
<!-- /IF -->

## 1. Memory record

Filled at discovery and updated by every change that moves one of its numbers.

| Item | Value |
|---|---|
| Part · flash · RAM | {{TARGET_MCU}} · {{FLASH_KB}} KiB · {{RAM_KB}} KiB |
| Kernel · C library | {{RTOS_NAME}} · picolibc 1.8.12 (2026-08-01; `--specs=picolibc.specs`, default) or newlib-nano (`--specs=nano.specs`) where the vendor SDK mandates it |
| Heap after init | none<!-- IF:lowlevel.heap_after_init --> for first-party code; vendor-stack region `<stack>` · `<n>` KiB (§2)<!-- /IF --> |
| Main stack (MSP) | `<n>` B — static worst case `<n>` B · measured high-water `<n>` B (§4) |
| Stack guard | MPU guard region · Armv8-M stack-limit registers · canary only (§5) |
| DMA coherency policy | cache clean/invalidate · MPU non-cacheable region — rules: [standards/memory-and-ownership.md](standards/memory-and-ownership.md) |
| Linker script · map | `<path>.ld` · `<fw>.map` |

## 2. No heap after init

Init ends when the scheduler starts (RTOS) or when the main loop is entered (bare metal).

HARD RULE: first-party firmware allocates nothing after init — no `malloc`/`calloc`/`realloc`/`free`,
`new`/`delete`, kernel-heap or byte-pool call (MISRA C Dir 4.12, Power of 10 rule 3); memory is
static, a fixed-block pool or an ETL container.

| Layer | Enforcement |
|---|---|
| C library | picolibc: `__heap_start == __heap_end` in the linker script, so `sbrk()` fails every request; newlib-nano: `_sbrk` (replacing the vendor `sysmem.c`/`syscalls.c` one) sets `errno = ENOMEM` and returns `(void*)-1` — it also catches `_malloc_r`, which bypasses a wrap; both: `-Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free` with no `__wrap_*` definitions, so a surviving reference fails the link |
| Kernel | <!-- IF:lowlevel.rtos=freertos -->`configSUPPORT_STATIC_ALLOCATION 1`, `configSUPPORT_DYNAMIC_ALLOCATION 0`, no `heap_*.c` in the build, every object from a `x…CreateStatic()` call, `vApplicationGetIdleTaskMemory()` and (timers on) `vApplicationGetTimerTaskMemory()` defined<!-- /IF --><!-- IF:lowlevel.rtos=zephyr -->objects from `K_THREAD_DEFINE`, `K_THREAD_STACK_DEFINE`, `K_MEM_SLAB_DEFINE`, `K_MSGQ_DEFINE`, `K_SEM_DEFINE`, `K_MUTEX_DEFINE`; `k_malloc()`/`k_heap_alloc()` only before init ends; `CONFIG_HEAP_MEM_POOL_SIZE` sized for the kernel subsystems that require it, never for application code<!-- /IF --><!-- IF:lowlevel.rtos=threadx -->`tx_byte_allocate()` only before init ends; fixed blocks from `tx_block_pool_create()` pools (unverified)<!-- /IF --><!-- IF:lowlevel.target=mcu-baremetal -->no kernel heap exists<!-- /IF --> |
| C++ | ETL containers (§3); exceptions and RTTI per [standards/error-handling.md](standards/error-handling.md); `operator new` reaches `malloc`, so the wrapped link rejects it |

- CI gate: `grep -rnE --exclude-dir=tests '\b(malloc|calloc|realloc|free|k_malloc|k_heap_alloc)\(' libs/`
  hits only init functions and `*_create` bodies that run before init ends; C++ `new` is caught by the link.
<!-- IF:lowlevel.heap_after_init -->
- Heap after init is a recorded deviation (`docs/compliance/DEV-<nnn>` under a MISRA claim) confined to the
  vendor stacks in the memory record (Wi-Fi, BLE host, TLS): they own one fixed region, the wrap and the
  `_sbrk` trap give way to an `_sbrk` bounded to that region, and first-party code keeps the ban and the
  gate. The region's minimum free bytes and largest free block are exported with the device diagnostics and
  stay ≥ 25 % of the region through the soak run (kit heuristic: the stack headroom rule of §4).
<!-- /IF -->

## 3. Pools, slabs and fixed-capacity containers

| Mechanism | Time | Fragmentation | After init |
|---|---|---|---|
| Static object, `x…CreateStatic()`, `K_*_DEFINE` | link time | none | yes |
| Fixed-block pool: module instance pool, `k_mem_slab`, QP event pool | O(1) | none | yes — `K_NO_WAIT` from an ISR |
| ETL fixed-capacity container | O(1) or O(n), capacity fixed | none | yes |
| `k_heap` / `sys_heap` (8-byte chunks, 1–200 cycles) | bounded | low: buckets, coalescing | init only |
| FreeRTOS `heap_4` / `heap_5` | unbounded | coalescing | not linked |
| libc `malloc`, C++ `new` | unbounded | yes | trapped (§2) |

- Pool sizing, exhaustion codes and ISR-shared pools follow
  [standards/memory-and-ownership.md](standards/memory-and-ownership.md); this doc adds the field evidence:
  every pool exports its minimum free count, and a pool that reaches 0 in the soak run is resized.

HARD RULE: MCU C++ uses ETL 20.49.0 (2026-09-08) fixed-capacity containers — `std::vector`, `std::string`,
`std::map`, `std::unordered_map`, `std::function` and `std::shared_ptr` never appear in firmware sources.

| Instead of | Use |
|---|---|
| `std::vector<T>` · `std::string` | `etl::vector<T, N>` · `etl::string<N>` |
| `std::map` · `std::unordered_map` | `etl::map<K, V, N>` · `etl::unordered_map<K, V, N>` |
| `std::deque` or a queue inside one context | `etl::circular_buffer<T, N>`; between contexts the SPSC ring of [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) |
| `std::function` | `etl::delegate<Sig>` |
| a hand-written state table | `etl::fsm`, or the HSM of [architecture/execution-model.md](architecture/execution-model.md) |

- Non-allocating standard types stay allowed: `std::array`, `std::span`, `std::optional`, `std::variant`,
  `app::expected`. Every capacity `N` is a named constant sized like a pool; ETL checks stay on and route to
  the project assert ([standards/buffers-and-strings.md](standards/buffers-and-strings.md)).

## 4. Stack sizing

HARD RULE: every task stack and the main stack is a named constant backed by two recorded numbers — the static
worst case and the measured high-water mark — and keeps ≥ 25 % headroom over that high-water mark in the
release soak run; task stacks are recorded in the task catalog, the main stack in the memory record.

| Step | Tool | Gate |
|---|---|---|
| Frame per function | `-fstack-usage` on every TU and `-Wstack-usage=2048`, an error under the `-Werror` policy (both placed by the T1-MCU tier of [build/warnings-and-hardening.md](build/warnings-and-hardening.md)) | every `.su` line reads `static` or `bounded`; plain `dynamic` fails |
| Worst-case depth per entry point | puncover ≥ 0.8.0 (2026-04-26) JSON report (`--report-type json`) from the `.su` files and the ELF | each ISR call tree ≤ 512 B; each task's ≤ its stack size |
| Measured high-water | stack painting in the soak run of [quality/testing-and-hil.md](quality/testing-and-hil.md), read back by <!-- IF:lowlevel.rtos=freertos -->`uxTaskGetStackHighWaterMark()`, which returns WORDS (× `sizeof(StackType_t)`, 4 B on Cortex-M)<!-- /IF --><!-- IF:lowlevel.rtos=zephyr -->`k_thread_stack_space_get()` (unused bytes; `CONFIG_INIT_STACKS=y`, `CONFIG_THREAD_STACK_INFO=y`)<!-- /IF --><!-- IF:lowlevel.rtos=threadx -->the thread's `tx_thread_stack_highest_ptr` with `TX_ENABLE_STACK_CHECKING` (unverified)<!-- /IF --><!-- IF:lowlevel.target=mcu-baremetal -->a diagnostics function over the MSP region the startup code painted before `main()`<!-- /IF --> | ≥ 25 % headroom |

- Static analysis cannot follow function pointers (ops tables), recursion or interrupt nesting, so the
  measured number is mandatory beside it.
- Sizing: stack = measured high-water × 1.5, rounded up to 8 B and to the MPU granularity (§5) — 33 %
  headroom at sizing; 25 % is the floor that fails a release.
- Main stack: Cortex-M handlers share the MSP. Size = Σ over the preemption levels in use of (the deepest
  handler at that level + an 8-word, 32 B exception frame — 26 words, 104 B, when any code uses the FPU —
  + 4 B alignment) + the fault handler's frame; the MSP is painted and measured like a task stack.
<!-- IF:lowlevel.rtos=freertos -->
- `configCHECK_FOR_STACK_OVERFLOW 2` is on in debug and CI builds (3 adds the ISR stack where the port
  supports it); `vApplicationStackOverflowHook()` stores the task name in the reset record and resets through
  [standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md).
<!-- /IF -->
- The high-water marks of every stack and pool are part of the device diagnostics.
<!-- IF:lowlevel.connectivity -->
- They travel with the fleet telemetry of
  [standards/device-management-and-fleet.md](standards/device-management-and-fleet.md).
<!-- /IF -->

## 5. Hardware stack guard and MPU

HARD RULE: the hardware stack guard is on in every build, release included; the software pattern check of
§4 is a debug and CI aid, the guard is the production detector.

| Core | Guard |
|---|---|
| An MPU, no usable stack-limit registers (Cortex-M0+, M3, M4, M7, M23) | an MPU guard region below each stack |
| Armv8-M Mainline (Cortex-M33, M55, M85) | `PSPLIM`/`MSPLIM` stack-limit registers; the linker symbol `__StackLimit` bounds the MSP |
| No MPU (Cortex-M0, or a part built without one) | `-fstack-protector-strong` where the C library supports it (T1-MCU tier) plus painting — recorded as a known gap |

- Region rules round every stack: Armv7-M regions are power-of-two sized (≥ 32 B; Armv6-M ≥ 256 B) and
  aligned to their size; Armv8-M regions have 32 B granularity.
- Parsers of untrusted input run unprivileged; which parsers:
  [security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md).
<!-- IF:lowlevel.rtos=freertos -->
- FreeRTOS: the FreeRTOS-MPU port on Armv7-M, the Armv8-M ports' per-task `PSPLIM`; unprivileged tasks come
  from `xTaskCreateRestrictedStatic()` — their stack plus ≤ 3 user regions (`configTOTAL_MPU_REGIONS` ≤ 16).
<!-- /IF -->
<!-- IF:lowlevel.rtos=zephyr -->
- Zephyr: `CONFIG_HW_STACK_PROTECTION=y` on every board (the MPU guard is `CONFIG_MPU_STACK_GUARD`; region
  minimum `CONFIG_ARM_MPU_REGION_MIN_ALIGN_AND_SIZE`); unprivileged code runs as user threads in a memory
  domain whose partitions fit `CONFIG_MAX_DOMAIN_PARTITIONS`.
<!-- /IF -->

## 6. Linker-map budget

HARD RULE: the firmware build fails when flash use exceeds 90 % of {{FLASH_KB}} KiB or static RAM exceeds 75 %
of {{RAM_KB}} KiB as reported by `-Wl,--print-memory-usage` (a single 85 % cap for both is the older
alternative; the split keeps RAM for stack and pool growth).

| Section / symbol | Contract |
|---|---|
| `.isr_vector` | first in FLASH, inside `KEEP()` so `--gc-sections` never drops it |
| `.data` · `.bss` | `.data > RAM AT> FLASH` with `_sidata`/`_sdata`/`_edata` · `.bss > RAM` with `_sbss`/`_ebss` |
| `.noinit (NOLOAD)` | survives reset: reset cause, boot counter, coredump header ([standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md)) |
| `.dma` | DMA buffers only ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)) |
| Heap | `__heap_start == __heap_end`, unless the vendor region of §2 exists |
| Stacks | `_estack = ORIGIN(RAM) + LENGTH(RAM)`; `__StackLimit` for `MSPLIM` or the MPU guard |

- Link flags: `-Wl,-Map=<fw>.map -Wl,--cref -Wl,--print-memory-usage`; section garbage collection:
  [build/optimization-flags.md](build/optimization-flags.md).
- Every build publishes a memory report from the `cross-<target>` job
  ([quality/ci-pipeline.md](quality/ci-pipeline.md)): region use, per-component sizes from the map and the
  puncover report; the release report adds the soak high-water marks of stacks and pools.

## Anti-patterns

- `malloc(`, `calloc(`, `realloc(`, `free(`, `new T`, `delete p` after init — static storage, a pool, ETL.
- `xTaskCreate(`, `xQueueCreate(`, `xSemaphoreCreateMutex(`, `xTimerCreate(` without `Static`; `heap_4.c` or
  `heap_5.c` in the build — the `…Static()` API with `configSUPPORT_DYNAMIC_ALLOCATION 0`.
- `k_malloc(` or `k_heap_alloc(` in a thread body — `k_mem_slab_alloc(&slab, &block, K_NO_WAIT)`.
- `std::vector<`, `std::string`, `std::map<`, `std::function<`, `std::make_shared<` in firmware — §3's table.
- `--specs=nosys.specs` with the vendor `_sbrk` still live; full newlib (neither `nano.specs` nor
  `picolibc.specs`); `-u _printf_float` without a recorded need.
- A literal stack size in a create call (`xTaskCreateStatic(fn, "rx", 1024,`) — a named constant with its two
  numbers; a `.su` line reading `dynamic` without `bounded` — remove the VLA or `alloca`.
- `configCHECK_FOR_STACK_OVERFLOW 0` in a debug or CI build; `CONFIG_HW_STACK_PROTECTION=n` in any build; a
  release without a memory report or with a region above its cap.

## Sources

- MISRA C:2023 Dir 4.12 (MathWorks) — https://www.mathworks.com/help/bugfinder/ref/misrac2023dir4.12.html · FreeRTOS, static vs dynamic allocation — https://www.freertos.org/Documentation/02-Kernel/02-Kernel-features/09-Memory-management/03-Static-vs-Dynamic-memory-allocation
- FreeRTOS, stack usage and stack overflow checking — https://www.freertos.org/Documentation/02-Kernel/02-Kernel-features/09-Memory-management/02-Stack-usage-and-stack-overflow-checking · FreeRTOS-MPU — https://www.freertos.org/Security/04-FreeRTOS-MPU-memory-protection-unit
- Zephyr, Memory Slabs — https://docs.zephyrproject.org/latest/kernel/memory_management/slabs.html · Zephyr, Memory Heaps — https://docs.zephyrproject.org/latest/kernel/memory_management/heap.html · Zephyr, Memory Protection Design — https://docs.zephyrproject.org/latest/kernel/usermode/memory_domain.html
- Zephyr, Arm Cortex-M developer guide (MPU stack guard) — https://docs.zephyrproject.org/latest/hardware/arch/arm_cortex_m.html · Embedded Template Library — https://github.com/ETLCPP/etl · picolibc — https://github.com/picolibc/picolibc/blob/main/README.md
- GCC Developer Options (`-fstack-usage`) — https://gcc.gnu.org/onlinedocs/gcc/Developer-Options.html · Embedded Artistry, three GCC flags for analyzing memory usage — https://embeddedartistry.com/blog/2020/08/17/three-gcc-flags-for-analyzing-memory-usage/
- puncover — https://github.com/HBehrens/puncover · Memfault, measuring stack usage the hard way — https://interrupt.memfault.com/blog/measuring-stack-usage · Interrupt, Cortex-M exception handling — https://interrupt.memfault.com/blog/arm-cortex-m-exceptions-and-nvic

See also: [standards/memory-and-ownership.md](standards/memory-and-ownership.md) ·
[standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) ·
[standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) ·
[build/warnings-and-hardening.md](build/warnings-and-hardening.md) ·
[architecture/execution-model.md](architecture/execution-model.md)
