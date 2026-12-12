# Secure Boot and Root of Trust

The root of trust of {{PROJECT_NAME}}, its verified boot chain, image-signing algorithms and key custody,
anti-rollback counters, TrustZone isolation, debug lockdown and the unit lifecycle states. NOT here: device
keys and secure storage ([security/device-identity-and-crypto.md](security/device-identity-and-crypto.md)),
which regulation and PSA Certified level apply
([security/security-standards.md](security/security-standards.md)).
<!-- IF:lowlevel.ota -->
Slot layout, swap modes, test → confirm → revert and the update health gate:
[standards/bootloader-and-ota.md](standards/bootloader-and-ota.md).
<!-- /IF -->

## 1. Root of trust by assurance level

The target level is chosen in [security/security-standards.md](security/security-standards.md); its row fixes
what the root of trust must provide.

| PSA Certified level | Threats covered | Isolation | Anti-rollback counter store | Production debug |
|---|---|---|---|---|
| L1 | baseline software and process | TF-M isolation level 1 acceptable | PRoT-managed flash | disabled |
| L2 | scalable remote software attacks | TF-M level 2 (PRoT separated from ARoT) | PRoT-only on-chip flash or a secure element | disabled or ADAC |
| L3 | + physical, side-channel and glitch attacks | TF-M level 3 + secure element | OTP/eFuse, RPMC flash, eMMC RPMB or a secure-element counter | ADAC with reset; STM32 RDP level 2 |

- The root is immutable code (boot ROM, or a write-protected first-stage bootloader) plus the hash of the
  signing public key in OTP/eFuse: MCUboot `MCUBOOT_HW_KEY` checks the key against that hash instead of
  trusting a key compiled into the mutable bootloader image.
- Where the ROM cannot verify the first stage, that stage is the root: its sectors are write-protected
  (STM32 WRP) and hidden after boot (STM32 HDP) before a unit leaves `provisioned` (§6).

## 2. Boot chain

HARD RULE: every executable stage is signature-verified by the stage before it — rooted in ROM and the OTP
key hash — before it runs, on every boot and not only after an update; a missing or invalid signature stops
the boot (fail closed).

| Target | Chain (each arrow is a signature check) |
|---|---|
<!-- IF:lowlevel.target in (mcu-baremetal, mcu-rtos) -->
| Armv8-M with TrustZone | ROM → BL2 (MCUboot v2.4.0, 2026-04-23) → TF-M secure image → non-secure application |
| MCU without TrustZone | ROM, or write-protected MCUboot → application |
| ESP32 family | ROM → second-stage bootloader → application; Secure Boot V2 = RSA-3072-PSS on ESP32-S3 with up to 3 key digests in eFuse (ECDSA on newer parts unverified) |
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
| SoC ROM (i.MX: HABv4 on 6/7/8M, AHAB on 8/8X/9) | ROM → SPL → TF-A / OP-TEE → U-Boot → FIT (kernel + DTB + initramfs) → dm-verity root filesystem |
<!-- /IF -->

<!-- IF:lowlevel.target in (mcu-baremetal, mcu-rtos) -->
- MCUboot validates the primary slot on every boot (`MCUBOOT_VALIDATE_PRIMARY_SLOT`), not only an upgrade
  candidate.
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
- U-Boot: `CONFIG_FIT_SIGNATURE=y`, `CONFIG_LEGACY_IMAGE_FORMAT` unset, key node `required = "conf"`, a
  distinct key per boot stage, public keys added with `mkimage -K control.dtb -k keys -r`. Set
  `CONFIG_FIT_REQUIRE_CONFIG_SIGS=y` and `CONFIG_SPL_FIT_REQUIRE_CONFIG_SIGS=y` from U-Boot v2026.10 (the
  first release that carries them; rc5 2026-09-21): they close the path that boots an unsigned configuration.
- The signed configuration covers kernel, DTB and the initramfs that carries the dm-verity root hash; rootfs
  layout and root-hash placement: [architecture/edge-linux.md](architecture/edge-linux.md). High-assurance
  products add signed TF-A/OP-TEE images and measured boot into TPM PCRs.

```dts
conf-1 {
    kernel = "kernel-1";
    fdt = "fdt-1";
    ramdisk = "initramfs-1";
    signature-1 {
        algo = "sha256,ecdsa256";                  /* "sha256,rsa4096" only where the verifier lacks ECDSA */
        key-name-hint = "prod-fit-1";              /* HSM-held key, §3 */
        sign-images = "kernel", "fdt", "ramdisk";
    };
};
```
<!-- /IF -->

## 3. Image signing and key custody

HARD RULE: new products sign every image with ECDSA P-256 or Ed25519 over SHA-256; RSA-3072-PSS only where
the ROM or verifier mandates RSA; RSA-2048 only to keep verifying units already in the field, with a removal
task dated before 2030-12-31.

| Algorithm | MCUboot TLV | `imgtool keygen -t` | Policy |
|---|---|---|---|
| ECDSA P-256 + SHA-256 | 0x22 | `ecdsa-p256` | default |
| Ed25519 | 0x24 | `ed25519` | default where the verifier supports it |
| RSA-3072-PSS | 0x23 | `rsa-3072` | only when the ROM or verifier mandates RSA (ESP32 Secure Boot V2, some HAB setups) |
| RSA-2048-PSS | 0x20 | `rsa-2048` | fielded units only; removal task before 2030-12-31 |
| LMS/HSS, XMSS (NIST SP 800-208), ML-DSA | none in MCUboot v2.4.0 | — | roadmap item, re-checked at every MCUboot release |

- NIST IR 8547 (initial public draft, 2024-11-12): 112-bit signatures (RSA-2048, P-224) are deprecated after
  2030, and every classical signature — P-256, Ed25519 and RSA-3072 included — is disallowed after 2035. The
  backlog carries a dated post-quantum signing item: plan by 2030, done by 2035.

HARD RULE: production signing keys exist only in an HSM or cloud KMS, one key per product line and per stage
(development, production); CI runners and developer machines never hold a production private key, and a
production image is never signed with a development key.

- The rotation plan names the spare key digests the part offers (ESP32: 3 digests, aggressive or
  conservative revocation); a part with a single key-hash slot records key compromise as a residual risk in
  `docs/security/threat-model.md`.
- The release signature over build artifacts (Sigstore) is a separate control:
  [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md).

## 4. Anti-rollback

HARD RULE: every production image carries a security counter in the protected TLV area
(`IMAGE_TLV_SEC_CNT`, TLV 0x50, with `MCUBOOT_HW_ROLLBACK_PROT`); the boot stage accepts it only when
`new ≥ stored` and persists the counter in the §1 store — comparing version numbers is not anti-rollback.

- Every release records its counter decision and CVE IDs
  ([security/vulnerability-response.md](security/vulnerability-response.md)).
- Counter writes are budgeted per update, never per boot: each OTP/eFuse increment burns bits for good, and
  the image trailer and counters are placed with the storage medium's write endurance in mind.
<!-- IF:lowlevel.ota -->
- When the counter rises, and the downgrade policy for field updates:
  [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md) §4.
<!-- /IF -->

## 5. Isolation and image encryption

<!-- IF:lowlevel.target in (mcu-baremetal, mcu-rtos) -->
- Armv8-M parts run TF-M with `TFM_ISOLATION_LEVEL` ≥ 2 (PRoT separated from ARoT), and level 3 when a
  third-party secure partition exists; MPU and SAU enforce rules I1–I3 — private data is never executable,
  only a partition's own private data is writable, nothing is accessed across domains.
- Parts that execute from external flash combine secure boot with flash encryption, so an image cannot be
  swapped between verification and execution (ESP32).
<!-- /IF -->
<!-- IF:lowlevel.ota -->
- Image encryption at rest — algorithms, key transport and the slot modes that support it:
  [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md) §4.
<!-- /IF -->
- Encryption never replaces the signature check, and secrets never ship inside an image
  ([security/device-identity-and-crypto.md](security/device-identity-and-crypto.md)).

## 6. Debug lockdown and lifecycle

| Mechanism | Levels | Reversible | Caveat |
|---|---|---|---|
| STM32 RDP | level 0 (0xAA) / 1 / 2 (0xCC) | level 2 irreversible on older families | STM32H5 adds ADAC authenticated debug |
| Arm PSA ADAC (DEN0101 v1.0) | certificate or token unlock | yes, with reset | secure debug agent runs in BL2 |
| Nordic APPROTECT (nRF52) | on / off | by full erase | voltage-glitch bypass (≈ $500), unfixable in silicon |
| Espressif eFuses | JTAG disabled when secure boot is enabled | no | 3 key digests, revocation modes |

HARD RULE: a `closed` unit has debug disabled or certificate-authenticated — STM32 RDP ≥ level 1 always and
level 2 for security products; ADAC (DEN0101) where field returns need debug, with a mandatory reset on
unlock (ETSI EN 303 645 V3.1.3 provision 5.6-4A).

- A debug lock is not a confidentiality boundary: assume glitch bypass (nRF52 APPROTECT) and keep secrets in
  a secure element or in OTP-derived keys.

| Lifecycle state (kit names) | Boot verification | Debug | Keys on the unit | Leaves by |
|---|---|---|---|---|
| `open` — engineering | on, development key | open | development keys only | factory station → `provisioned` |
| `provisioned` — factory line | on, production key hash in OTP | authenticated, or RDP level 1 | IDevID + certificate | release procedure → `closed` |
| `closed` — field | ROM-enforced, fail closed | disabled, or ADAC with reset | IDevID + operational keys | ADAC unlock → `returned` |
| `returned` — service, RMA | ROM-enforced | ADAC with reset | operational keys and user data erased | re-provisioned or scrapped |

HARD RULE: irreversible steps — OTP key hash, RDP level 2, HAB close or `ahab_close`, eFuse JTAG disable —
run only from the release procedure, after a signed boot has been logged on that unit, with a two-person
check.

## Anti-patterns

- `imgtool keygen -t rsa-2048` for a new product — ECDSA P-256 or Ed25519 (§3).
- A production image without `IMAGE_TLV_SEC_CNT`, or `MCUBOOT_HW_ROLLBACK_PROT` off — the §4 counter.
- A CVE fix released without a counter decision; a counter bumped on every release — §4.
- Signing with `root-ec-p256.pem`, `root-ed25519.pem` or `root-rsa-*.pem` from the MCUboot tree, or with any
  key file in the repository or CI secrets — an HSM/KMS key per product line and stage.
- The public key only compiled into the bootloader on a part that has OTP — `MCUBOOT_HW_KEY` (§1).
- `RDP=0xAA` (level 0) in production option bytes; `APPROTECT` as the only protection of secrets — §6.
- `CONFIG_LEGACY_IMAGE_FORMAT=y`, `bootm` of a legacy uImage, several keys without `required-mode` — a
  signed FIT configuration (§2).
- Encryption offered instead of a signature check — §5.
- Fusing or closing a unit that has not logged a signed boot — §6.

## Sources

- MCUboot design (TLVs, signatures, security counter) — https://docs.mcuboot.com/design.html · imgtool — https://docs.mcuboot.com/imgtool.html · releases (v2.4.0, 2026-04-23) — https://github.com/mcu-tools/mcuboot/releases
- Trusted Firmware-M secure boot — https://trustedfirmware-m.readthedocs.io/en/latest/design_docs/booting/tfm_secure_boot.html · FF-M isolation — https://trustedfirmware-m.readthedocs.io/en/latest/design_docs/ff_isolation.html
- PSA Certified, anti-rollback explained — https://www.psacertified.org/blog/anti-rollback-explained/ · Arm PSA ADAC (DEN0101) — https://developer.arm.com/documentation/den0101/latest/
- OpenSTM32, RDP, WRP, PCROP and HDP on STM32 — https://www.openstm32.org/article3-RDP-WRP-PCROP-and-HDP-on-STM32 · LimitedResults, nRF52 APPROTECT bypass — https://www.limitedresults.com/results/nrf52-debug-resurrection-approtect-bypass
- ESP-IDF Secure Boot V2 (ESP32-S3) — https://docs.espressif.com/projects/esp-idf/en/stable/esp32s3/security/secure-boot-v2.html
- U-Boot FIT signature verification — https://docs.u-boot.org/en/latest/usage/fit/signature.html · FoundriesFactory, i.MX AHAB secure boot — https://docs.foundries.io/95/reference-manual/security/secure-boot-imx-ahab.html
- NIST IR 8547 (ipd), transition to post-quantum cryptography — https://nvlpubs.nist.gov/nistpubs/ir/2024/NIST.IR.8547.ipd.pdf · ETSI EN 303 645 V3.1.3 — https://www.etsi.org/deliver/etsi_en/303600_303699/303645/03.01.03_60/en_303645v030103p.pdf

See also: [security/device-identity-and-crypto.md](security/device-identity-and-crypto.md) ·
[security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md) ·
[security/security-standards.md](security/security-standards.md) ·
[security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) ·
[security/vulnerability-response.md](security/vulnerability-response.md)
