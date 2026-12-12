# Storage and NVM

How firmware persists data: which store for which medium and data shape, partition sizing and wear life,
record CRC and power-loss atomicity, settings schema versioning. Flash reads follow the parser rules of
[standards/buffers-and-strings.md](standards/buffers-and-strings.md); secrets belong in secure storage
([security/device-identity-and-crypto.md](security/device-identity-and-crypto.md)).

## 1. Store selection

<!-- IF:lowlevel.target in (mcu-baremetal, mcu-rtos) -->
Choose by medium and data shape, never by kernel default:

| Data / medium | Zephyr | FreeRTOS, ThreadX, bare metal | Key numbers |
|---|---|---|---|
| Key-values (settings, counters, calibration) on NOR or internal flash with erase pages | NVS | littlefs, one file per record (ESP-IDF: `nvs_flash`, its own format) | 8 B allocation table entry (ATE) per write; IDs 0–65 535 |
| Key-values on RRAM, MRAM or other no-erase media, or > 64 K IDs | ZMS | littlefs | 16 B ATE; invalidating a sector is one 16 B write, not 256 as on NVS |
| Files, logs, assets on NOR or SD | littlefs | littlefs | CRC-32 metadata pairs, copy-on-write, `block_cycles` 100–1000 |
| Append-only event log | FCB | littlefs file with a size cap and rotation | FIFO |
| Raw NAND | FTL (Zephyr 4.4) + littlefs or FAT | vendor FTL + file system | wear levelling and bad-block management |
| Keys, credentials | secure storage ([security/device-identity-and-crypto.md](security/device-identity-and-crypto.md)) | same | never in the stores above |
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
- Linux: state files live in `/data/<service>` ([architecture/edge-linux.md](architecture/edge-linux.md)); a
  file is replaced atomically — write `<name>.tmp`, `fsync()` it, `rename()` it over the old one, `fsync()`
  the directory — so a reader never sees a torn file.
<!-- /IF -->
<!-- IF:lowlevel.ota -->
- Image slots and swap trailers belong to the bootloader
  ([standards/bootloader-and-ota.md](standards/bootloader-and-ota.md)); no store shares their sectors.
<!-- /IF -->

HARD RULE: apart from the bootloader's image slots and the fault path's record and coredump
([standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md)), only the adapter
behind the `storage` port — `flash_storage`, on edge Linux a file-backed twin
([architecture/firmware-architecture.md](architecture/firmware-architecture.md)) — erases or writes
persistent memory: `HAL_FLASH_Program(`, `flash_erase(`, `flash_write(`, `nvs_write(`, `zms_write(`,
`lfs_file_write(` and `settings_save_one(` appear nowhere else.

## 2. Partitions and wear life

<!-- IF:lowlevel.target in (mcu-baremetal, mcu-rtos) -->
- Every key-value partition has ≥ 2 sectors (one always free for garbage collection); the sector size is a
  power of two and a multiple of the erase page.
- Life (NVS; ZMS uses the form its docs give, with the 16 B ATE):
  `life_min = sectors × sector_size × erase_cycles ÷ (writes_per_min × (ATE + data per write))`, data
  rounded up to the flash write block and `erase_cycles` the datasheet minimum, never a typical value.
  Reference: 2 × 1024 B sectors, 20 000 cycles, one 4 B write per minute → 2 × 1024 × 20 000 ÷ (1 × 12) ≈
  3.4 M min ≈ 6.5 years.
- littlefs: `block_cycles` 100–1000 — never −1, which disables wear levelling; `cache_size` and
  `lookahead_size` are fixed at init; NAND and large-file random access are out of scope.
<!-- /IF -->
<!-- IF:lowlevel.rtos=zephyr -->
- The ZMS lookup cache holds one 8 B RAM entry per distinct ID (× 2 when used through Settings); with the
  MPU enabled on internal flash, set `CONFIG_MPU_ALLOW_FLASH_WRITE=y`.

HARD RULE: the data-CRC option of an existing partition (`CONFIG_NVS_DATA_CRC` or its ZMS counterpart) never
changes in a field update — toggling it invalidates every stored entry.
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
- eMMC and SD writes are budgeted against the device's rated endurance with the same ≥ 2 × rule.
<!-- /IF -->
- A value that changes faster than its budgeted rate (a counter, a position) is cached in RAM and persisted
  on change at the budgeted interval and at orderly shutdown; the adapter rejects faster writes with
  `STORAGE_RATE_LIMITED`.

HARD RULE: `docs/storage/nvm-layout.md` maps every partition — medium, store, sectors × size, erase
cycles, writes per day per key, computed life — and every computed life is ≥ 2 × the product's service
life; a new key or a higher write rate updates it in the same change.

## 3. Records, CRC and power loss

- Related fields form one record — header plus payload, written by one `put()`; there are no multi-key
  transactions, because no listed store makes two keys atomic.
- Every record carries its own CRC-32 over header and payload, whatever the store adds (an NVS ATE carries
  a CRC8 only; its data CRC is optional). The header is a flash-layout struct
  ([standards/data-layout-and-cache.md](standards/data-layout-and-cache.md)).
- Raw flash without a store (bare metal without littlefs): two copies with a sequence number — the new copy
  is written and read back before the old one is erased; boot takes the valid copy with the higher number.
- `put()` queues and returns; the adapter's worker — the storage task of the task catalog — programs
  flash, never an ISR or the control-loop task. An erase on single-bank internal flash stalls code fetch
  from that bank for the datasheet erase time, so the worker's erase windows are rows of
  [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md).

HARD RULE: a power-cut test on target hardware cuts supply at ≥ 10 random offsets during a write and during
garbage collection; every run boots with the old or the new record — never neither, never a crash.

## 4. Settings schema

| Stored record | Loader outcome |
|---|---|
| missing | compiled-in `static const` defaults; `STORAGE_NOT_FOUND` |
| CRC or length failure | defaults; `STORAGE_CRC_MISMATCH`, counted in telemetry |
| current schema | used as stored |
| older schema | migrated step by step (v1 → v2 → v3) by pure functions, written back once |
| newer schema (a later image wrote it, then was rolled back) | defaults in RAM; the record stays untouched until the first explicit write; `STORAGE_SCHEMA_NEWER` |

HARD RULE: a CRC, length or schema failure ends in defaults and a counted code — never a crash, an
`APP_ASSERT` or a partly applied record ([standards/error-handling.md](standards/error-handling.md)).

- Fields are appended; a removed field's bytes stay reserved; a key id or settings name is never reused for
  another meaning.
- Factory reset erases the settings partition only; manufacturing and calibration data sit in their own
  partition, written once at production and read-only in the field.
- Host tests drive every loader outcome through `fake_storage`, which injects CRC failures and interrupted
  writes.

<!-- IF:lowlevel.language=c -->
```c
/* libs/ports/include/<pkg>/ports/storage.h — adapter flash_storage, host twin fake_storage */
#include <stddef.h>
#include <stdint.h>
typedef enum { STORAGE_OK = 0, STORAGE_NOT_FOUND = 2001, STORAGE_CRC_MISMATCH = 2002, /* APP_BLOCK_STORAGE */
               STORAGE_SCHEMA_NEWER = 2003, STORAGE_NO_SPACE = 2004, STORAGE_RATE_LIMITED = 2005,
               STORAGE_QUEUE_FULL = 2006, STORAGE_TIMEOUT = 2007 } storage_status_t;
typedef struct {            /* flash layout, filled by memcpy; key never reused, schema starts at 1 */
    uint16_t key, schema, len, reserved;  /* len: payload bytes; reserved: 0 */
    uint32_t crc32;         /* CRC-32 over the 8 bytes above and the payload */
} storage_hdr_t;
_Static_assert(sizeof(storage_hdr_t) == 12, "flash layout");
struct storage_ops {
    /* timing: blocking <= timeout_ms, thread context only */
    storage_status_t (*get)(void* ctx, uint16_t key, storage_hdr_t* hdr, uint8_t* buf, size_t cap,
                            uint32_t timeout_ms);
    /* timing: async -> completion event to the caller; the storage task programs flash */
    storage_status_t (*put)(void* ctx, uint16_t key, uint16_t schema, const uint8_t* payload, size_t len);
};
typedef struct { const struct storage_ops* ops; void* ctx; } storage_port_t;
/* pure, one per settings type: migrates older schemas step by step, never touches NVM */
typedef struct sampler_settings sampler_settings_t;
APP_NODISCARD storage_status_t sampler_settings_decode(const storage_hdr_t* hdr, const uint8_t* payload,
                                                       sampler_settings_t* out);
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/ports/include/<pkg>/ports/storage.hpp — needs expected.hpp, <chrono>, <cstddef>, <cstdint>,
// <span>, <type_traits>
namespace app::ports {
struct RecordHeader {        // flash layout, filled by memcpy
    std::uint16_t key, schema, len, reserved;
    std::uint32_t crc32;     // CRC-32 over the 8 bytes above and the payload
};
static_assert(sizeof(RecordHeader) == 12 && std::is_trivially_copyable_v<RecordHeader>);
class Storage {
public:
    // timing: blocking <= timeout, thread context only; the payload lands in out
    [[nodiscard]] virtual expected<RecordHeader, Error> get(std::uint16_t key, std::span<std::byte> out,
                                                            std::chrono::milliseconds timeout) noexcept = 0;
    // timing: async -> completion event to the caller; the storage task programs flash
    [[nodiscard]] virtual expected<void, Error> put(std::uint16_t key, std::uint16_t schema,
                                                    std::span<const std::byte> payload) noexcept = 0;
protected:
    ~Storage() = default;  // never deleted through the port
};
}  // namespace app::ports
struct SamplerSettings;  // pure decode, one per settings type: migrates older schemas, never touches NVM
[[nodiscard]] app::expected<SamplerSettings, app::Error> decode_sampler_settings(
    const app::ports::RecordHeader& hdr, std::span<const std::byte> payload) noexcept;
```
<!-- /IF -->

## Anti-patterns

- `HAL_FLASH_Program(`, `flash_erase(`, `nvs_write(`, `lfs_file_write(` outside the storage adapter — the
  `storage` port.
- A key-value partition with one sector, or a sector size that is not a power of two.
- `CONFIG_NVS_DATA_CRC` flipped for a partition already in the field — keep the shipped value.
- `.block_cycles = -1` in an `lfs_config` — 100–1000.
- Two `put()` calls for fields that must change together — one record.
- A settings struct stored without schema and CRC-32 — the record header.
- `APP_ASSERT(` on a CRC, length or schema check — defaults and a code.
- A counter persisted on every increment (`put()` on a per-event path) — RAM cache and the budgeted interval.
- Keys or credentials in NVS, ZMS or littlefs — secure storage.
- A state file rewritten in place (`fopen(path, "w")` on the final path) — temp file, `fsync()`, `rename()`.

## Sources

- Zephyr NVS — https://docs.zephyrproject.org/latest/services/storage/nvs/nvs.html · Zephyr ZMS — https://docs.zephyrproject.org/latest/services/storage/zms/zms.html
- littlefs DESIGN.md — https://github.com/littlefs-project/littlefs/blob/master/DESIGN.md
- Zephyr Settings — https://docs.zephyrproject.org/latest/services/storage/settings/index.html · Zephyr 4.4.0 release notes (FTL) — https://docs.zephyrproject.org/latest/releases/release-notes-4.4.html
- Memfault, OTA update checklist (cut-power testing) — https://memfault.com/blog/ota-update-checklist-for-embedded-devices/
- TF-M Protected Storage integration guide — https://trustedfirmware-m.readthedocs.io/en/latest/integration_guide/services/tfm_ps_integration_guide.html

See also: [standards/buffers-and-strings.md](standards/buffers-and-strings.md) ·
[standards/data-layout-and-cache.md](standards/data-layout-and-cache.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) ·
[architecture/firmware-architecture.md](architecture/firmware-architecture.md) ·
[quality/testing-and-hil.md](quality/testing-and-hil.md)
