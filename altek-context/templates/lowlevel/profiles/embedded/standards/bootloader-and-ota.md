# Bootloader and OTA (device side)

Device-side firmware update for {{PROJECT_NAME}}: slot mode, update flow, health gate, test → confirm →
revert, version and anti-rollback checks, signing inputs, result codes and release tests. NOT fleet
campaigns, the boot chain, signature algorithms or key custody — their owners are linked where they apply.
<!-- IF:lowlevel.connectivity -->
Fleet campaigns: [standards/device-management-and-fleet.md](standards/device-management-and-fleet.md).
<!-- /IF -->
<!-- IF:lowlevel.secure_boot -->
Boot chain and keys: [security/secure-boot-and-root-of-trust.md](security/secure-boot-and-root-of-trust.md).
<!-- /IF -->

## 1. Slot mode

| Mode | Revert | Extra flash | Erases per update | Encrypted images | Use when |
|---|---|---|---|---|---|
| MCUboot swap-using-move | yes | +1 sector in primary | primary sector 2×, secondary 1× | yes | **default** — internal flash, equal sectors |
| MCUboot swap-using-offset | yes | secondary = primary + 1 sector | no move pass — fewer than swap-using-move (unverified) | yes | equal sectors, tight trailer (2 flags per sector) |
| MCUboot swap-using-scratch | yes | scratch ≥ largest sector | scratch wears out after `erase_cycles / (image_size / scratch_size)` updates | yes | unequal sector sizes only |
| MCUboot direct-XIP | yes (`copy_done` flag) | none — one build per slot address | none | **no** | XIP dual-bank parts where swap time is unacceptable |
| MCUboot RAM-load | yes, flag-based as direct-XIP (verify on the port) | RAM ≥ image | none | yes | the image cannot execute from flash |
| MCUboot overwrite-only | **no** | none | 1 per slot | yes | factory bring-up of parts never updated in the field |
| ESP-IDF `ota_0` / `ota_1` + `otadata` | yes, with `CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE=y` | a second app partition | 1 (target partition) | flash encryption | every ESP-IDF product with OTA |

HARD RULE: a device updated in the field boots through a mode whose Revert column says yes; overwrite-only
and ESP-IDF without `CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE=y` never ship on an updatable device.

- Baseline MCUboot v2.4.0 (2026-04-23); release candidates (v2.5.0-rc1, 2026-09-24) never ship.
- Slots are equal; `boot_partition`, `slot0_partition`, `slot1_partition`, the optional `scratch_partition`
  and `storage_partition` fit `{{FLASH_KB}}` KiB; CI fails when a signed image plus trailer exceeds its slot.
- Swap-using-scratch ships only with its endurance computed beside the partition table and ≥ the updates
  planned over the support period (10 000 cycles, 150 KiB image: 4 KiB scratch ≈ 267, 16 KiB ≈ 1 067).

## 2. Update flow

| Step | Rule | Failure code (§5) |
|---|---|---|
| 1 Offer | the manifest (RFC 9124 fields: vendor ID, class ID, version, size, SHA-256, target component; the CBOR SUIT manifest is still draft-ietf-suit-manifest-37, 2026-06 — record the encoding used) matches this hardware revision; version > installed; size ≤ slot | `OTA_UNSUPPORTED_PACKAGE`, `OTA_VERSION_REJECTED`, `OTA_NO_SPACE` |
| 2 Gate | the pre-update health gate passes (§3) | `OTA_GATE_DEFERRED` |
| 3 Download | into the inactive slot only; the resume offset is persisted after every completed erase sector | `OTA_LINK_LOST` |
| 4 Verify | SHA-256 over the whole staged image equals the manifest; the version is re-read from the signed image header | `OTA_INTEGRITY`, `OTA_VERSION_REJECTED` |
| 5 Activate | persist the `ota_pending` record (job id, target version), re-check the gate, request a one-shot test boot, reboot | — |
| 6 Self-test | the new image runs the self-test (§3) within `confirm_window_s` | `OTA_UPDATE_FAILED`, reported after the revert |
| 7 Confirm | the `ota` service confirms, clears `ota_pending` and reports success | `OTA_OK` |

HARD RULE: the download channel is untrusted — TLS never replaces step 4, and the bootloader verifies the
image signature before every swap and boot, so an unsigned or wrongly signed image never executes.

HARD RULE: a new image runs in test state and only the `ota` service confirms it, after its self-test
passed; any reset before the confirm reverts to the previous image.

- At boot, `ota_pending` decides: running = target and unconfirmed → run the self-test; running ≠ target →
  the update reverted → report `OTA_UPDATE_FAILED`. The record is one atomic write
  ([standards/storage-and-nvm.md](standards/storage-and-nvm.md)).
- The `ota` service reaches flash and bootloader only through the `fw_slot` port; the preset links exactly
  one adapter: `mcuboot_fw_slot`, `idf_fw_slot`, or `fake_fw_slot` on the host.

| `fw_slot` op | Contract | MCUboot on Zephyr/NCS (`zephyr/dfu/mcuboot.h`, `zephyr/dfu/flash_img.h`) | ESP-IDF (`esp_ota_ops.h`) |
|---|---|---|---|
| `begin` / `write` | erase and fill the inactive slot | `flash_img_init()` / `flash_img_buffered_write()` | `esp_ota_begin()` on `esp_ota_get_next_update_partition()` / `esp_ota_write()` |
| `verify` | step 4 over the whole staged image | `flash_img_check()` against the manifest SHA-256 | `esp_ota_end()` |
| `request_test_boot` | one-shot boot of the new image, never permanent | `boot_request_upgrade(BOOT_UPGRADE_TEST)` | `esp_ota_set_boot_partition()` |
| `running_unconfirmed` | true on the first boot of a test image | `!boot_is_img_confirmed()` | running partition in `ESP_OTA_IMG_PENDING_VERIFY` |
| `confirm_running` | after the self-test only | `boot_write_img_confirmed()` | `esp_ota_mark_app_valid_cancel_rollback()` |
| `reject_running` | reboot into the previous image; never returns | reboot without confirming | `esp_ota_mark_app_invalid_rollback_and_reboot()` |

<!-- IF:lowlevel.language=c -->
```c
/* libs/ports/include/<pkg>/ports/fw_slot.h — link seam (standards/modular-design-c.md); ops above */
APP_NODISCARD fw_slot_status_t fw_slot_begin(uint32_t image_size);
APP_NODISCARD fw_slot_status_t fw_slot_write(uint32_t offset, const uint8_t* buf, size_t len);
APP_NODISCARD fw_slot_status_t fw_slot_verify(const uint8_t sha256[32]);
APP_NODISCARD fw_slot_status_t fw_slot_request_test_boot(void);
bool fw_slot_running_unconfirmed(void);
APP_NODISCARD fw_slot_status_t fw_slot_confirm_running(void);
APP_NORETURN void fw_slot_reject_running(void); /* APP_NORETURN: <app/common/compiler.h> */
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
namespace app::ports {  // compile-time binding (standards/modular-design-cpp.md); ops as in the table above
using SlotResult = app::expected<void, app::ErrorCode>;
template <class S> concept FwSlot = requires(S& s, std::uint32_t n, std::span<const std::byte> bytes) {
  { s.begin(n) } noexcept -> std::same_as<SlotResult>;           // n = image size
  { s.write(n, bytes) } noexcept -> std::same_as<SlotResult>;    // n = offset
  { s.verify(bytes) } noexcept -> std::same_as<SlotResult>;      // bytes = manifest SHA-256
  { s.request_test_boot() } noexcept -> std::same_as<SlotResult>;
  { s.running_unconfirmed() } noexcept -> std::same_as<bool>;
  { s.confirm_running() } noexcept -> std::same_as<SlotResult>;
  { s.reject_running() } noexcept;                               // [[noreturn]] in every adapter
};
}  // namespace app::ports — static_assert(FwSlot<app::adapters::McubootFwSlot>) beside each adapter
```
<!-- /IF -->

## 3. Health gate and self-test

| Gate check (steps 2 and 5) | Passes when |
|---|---|
| Power | battery ≥ `ota_config_t.min_battery_mv` with no brownout since boot; mains products: supply-good |
| Flash | signed image + trailer ≤ slot; the `ota_pending` record is writable |
| RAM | download and verify buffers were reserved at init — the gate never allocates ([standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md)) |
| Operation | `may_update()` of the port the application passes to `ota_create` is true — no actuation or safety-relevant cycle running |

- The self-test proves: a round trip with the update server on the channel the next update will use;
  every driver `_create` returned `_OK` and one read per sensor is in range; settings loaded or migrated;
  the watchdog supervisor runs.
- `confirm_window_s` bounds the self-test and is shorter than the job's in-progress timeout; a failure or
  a timeout calls `reject_running`; boot loops of the image that remains trip the watchdog doc's boot-loop
  counter.
<!-- IF:lowlevel.battery -->
- `min_battery_mv` is set from [standards/power-management.md](standards/power-management.md) (power budget).
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
- Edge Linux: the A/B updater, bundle format and boot-attempt counter belong to
  [architecture/edge-linux.md](architecture/edge-linux.md); this gate and self-test decide when it commits.
<!-- /IF -->

## 4. Version, anti-rollback, signing

- Accept only `version > running version` — the MCUboot image-header version, ESP-IDF
  `esp_app_desc_t.version` parsed as SemVer, or the SUIT sequence number. MCUboot's software downgrade
  prevention (`MCUBOOT_DOWNGRADE_PREVENTION`) covers overwrite-only mode, so swap modes rely on this check.
- Production images enable hardware anti-rollback: MCUboot `MCUBOOT_HW_ROLLBACK_PROT` (counter in TLV 0x50,
  set by `imgtool sign --security-counter <n>`); ESP-IDF `CONFIG_BOOTLOADER_APP_ANTI_ROLLBACK` with
  `secure_version`, an eFuse field — ≤ 32 increments per device lifetime on ESP32 (width is chip-specific).
- Only the CI release job signs (`imgtool sign` for MCUboot, `espsecure.py sign_data` for ESP-IDF); the
  artifact rules of [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) apply on top.
- Encrypt images (AES-128 or AES-256; key wrapped with ECIES-P256, ECIES-X25519 or AES-KW) when they carry
  IP or credentials; encrypted products use a swap mode — direct-XIP cannot decrypt.
- A delta installs only when the running image's SHA-256 equals the delta base; the rebuilt image passes
  step 4 and the bootloader signature check; a base mismatch falls back to the full image.

HARD RULE: the security counter rises only in a release that fixes a security flaw, listed with its CVE
IDs in the release notes; every other release raises the version alone.

HARD RULE: development keys never sign a release — a release preset whose `BOOT_SIGNATURE_KEY_FILE` names
an MCUboot sample key (`root-*.pem`) fails the build, and production bootloaders hold only the production key.

## 5. Result codes

`OTA_*` codes: block `APP_BLOCK_OTA`, C `ota_status_t`, C++ `app::ErrorCode`
([standards/error-handling.md](standards/error-handling.md)). Over every transport the device reports LwM2M
Object 5 State (0 Idle: steps 1–2, 1 Downloading: 3, 2 Downloaded: 4, 3 Updating: 5–7) and Update Result,
the reference FOTA contract; result 3 (out of RAM) never occurs — update buffers are static.

| Code | /5 Update Result | Job status | Fleet retries |
|---|---|---|---|
| `OTA_OK` | 1 updated successfully | SUCCEEDED | — |
| `OTA_NO_SPACE` | 2 not enough flash | REJECTED | never |
| `OTA_LINK_LOST` | 4 connection lost during download | FAILED | yes |
| `OTA_INTEGRITY` | 5 integrity check failure | FAILED | yes |
| `OTA_UNSUPPORTED_PACKAGE` | 6 unsupported package type | REJECTED | never |
| `OTA_VERSION_REJECTED` | 6 (closest value) | REJECTED | never |
| `OTA_INVALID_URI` | 7 invalid URI | REJECTED | never |
| `OTA_UPDATE_FAILED` | 8 update failed (reverted) | FAILED | yes |
| `OTA_UNSUPPORTED_PROTOCOL` | 9 unsupported protocol | REJECTED | never |
| `OTA_CANCELLED` | 10 cancelled | CANCELED | never |
| `OTA_GATE_DEFERRED` | 11 deferred | IN_PROGRESS until the gate opens or the job times out | — |

## 6. Release tests

HARD RULE: every release candidate passes on target hardware: power cut at ≥ 10 random offsets spread over
download, swap and first boot with a valid image booting every time, a forced-revert image whose self-test
fails, a download resumed after a link drop, and a brownout during the swap.

- Rig and CI stage: [quality/testing-and-hil.md](quality/testing-and-hil.md); each release archives the
  signed image, `.elf`, `.map` and SBOM ([quality/ci-pipeline.md](quality/ci-pipeline.md)).

## Anti-patterns

- `OVERWRITE_ONLY` / `BOOT_UPGRADE_ONLY` in the bootloader config of an updatable product — a swap mode.
- `BOOT_UPGRADE_PERMANENT` or a `BOOT_SWAP_TYPE_PERM` request from update code — `BOOT_UPGRADE_TEST`.
- `boot_write_img_confirmed(` / `esp_ota_mark_app_valid_cancel_rollback(` in `main(` or init code, or at
  a second call site — one call site in the `ota` service, after the self-test.
- An OTA `sdkconfig` without `CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE=y` — enable it.
- `--security-counter auto` (the counter follows every version) — an explicit counter for security fixes.
- `esp_ota_begin(esp_ota_get_running_partition()` or any write to the running slot — the inactive slot.
- An incompatible or older image reported as a failure — `OTA_UNSUPPORTED_PACKAGE`, `OTA_VERSION_REJECTED`.

## Sources

- MCUboot design (modes, trailer, TLVs, security counter) — https://docs.mcuboot.com/design.html · imgtool — https://docs.mcuboot.com/imgtool.html
- MCUboot releases (v2.4.0) — https://github.com/mcu-tools/mcuboot/releases · Interrupt, MCUboot walkthrough — https://interrupt.memfault.com/blog/mcuboot-overview
- ESP-IDF over-the-air updates (rollback, anti-rollback) — https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-reference/system/ota.html
- Memfault, OTA update checklist — https://memfault.com/blog/ota-update-checklist-for-embedded-devices/ · Hubble, Zephyr DFU and MCUboot rollback protection — https://hubble.com/community/guides/zephyr-dfu-and-mcuboot-over-the-air-updates-with-rollback-protection/
- RFC 9019 — https://www.rfc-editor.org/rfc/rfc9019.html · RFC 9124 — https://www.rfc-editor.org/rfc/rfc9124.html · draft-ietf-suit-manifest — https://datatracker.ietf.org/doc/draft-ietf-suit-manifest/ · OMA LwM2M Object 5 — https://raw.githubusercontent.com/OpenMobileAlliance/lwm2m-registry/prod/5.xml

See also: [examples/ota-state-machine.md](examples/ota-state-machine.md) ·
[standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) ·
[architecture/firmware-architecture.md](architecture/firmware-architecture.md)
