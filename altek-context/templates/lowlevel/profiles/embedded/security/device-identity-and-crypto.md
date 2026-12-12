# Device Identity and Crypto

How each {{PROJECT_NAME}} unit proves who it is and protects what it sends: per-unit identity, provisioning
and onboarding, key stores and secure elements, the crypto library and its API, the TLS/DTLS profile, secret
storage, certificate renewal and the time used to validate certificates. NOT here: repository and CI secrets
([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)), the threat model
([security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md)).
<!-- IF:lowlevel.secure_boot -->
Boot-chain signing keys and debug lockdown:
[security/secure-boot-and-root-of-trust.md](security/secure-boot-and-root-of-trust.md).
<!-- /IF -->

## 1. Identity model

| Identity | Key pair created | Private key lives in | Certificate lifetime |
|---|---|---|---|
| IDevID — manufacturer identity (IEEE 802.1AR-2018) | in the secure element, as the DICE DeviceID, or in the TPM | that store; never exported | unit lifetime |
| LDevID — operational identity from the owner's CA | on the unit, a new key pair per issue | the same store | 30–90 days target (secondary sources) |
| DICE Alias | derived at boot from CDI = HMAC(UDS, H(first mutable code)) | derived every boot, never stored | reissued with every firmware image |

HARD RULE: every unit carries a unique, hardware-bound identity key (IDevID) whose private half never leaves
the secure element, the DICE layer or the TPM; group keys, a PSK shared by several units and one certificate
per SKU or batch are forbidden (ETSI EN 303 645 provisions 5.4-2, 5.4-4).

- Parts without a secure element use DICE layering (TCG DICE Layering Architecture r19): the UDS sits in
  fuses and read access to it is latched before mutable code runs; Alias certificates follow the firmware, so
  a patched image gets fresh keys.
- Units authenticate to services with certificates (§5). Passwords on user-facing interfaces follow the
  no-universal-default-password rule of [security/security-standards.md](security/security-standards.md).

## 2. Key stores and secure elements

| Store | Facts | Bus / isolation |
|---|---|---|
<!-- IF:lowlevel.target in (mcu-baremetal, mcu-rtos) -->
| Microchip ATECC608B-TFLXTLS | 1 permanent + 3 regenerable P-256 keys, secure-boot slot, I²C or SWI; Trust&GO / TrustFLEX pre-provisioning | IO-protection key |
| NXP EdgeLock SE050 | CC EAL 6+, 50 kB, ECC up to P-521, RSA-4096; EdgeLock 2GO provisioning | SCP03 secure channel |
| TF-M Protected Storage (Armv8-M) | AES-GCM AEAD, HUK-derived per-asset keys, NV-counter rollback protection | secure partition |
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
| TPM 2.0 via tpm2-tss 4.2.0 (2026-07-15) | IDevID/IAK (manufacturer) and LDevID/LAK (owner); template H-2 = ECC P-256 / SHA-256 | on-board bus |
| OP-TEE PKCS#11 TA (`libckteec`) | OP-TEE ≥ 4.11.0 — CVE-2026-33317 (out-of-bounds access in the PKCS#11 TA) affects 3.13.0–4.10.0 | TrustZone TEE |
<!-- /IF -->

HARD RULE: no private key, PSK, token or password sits in plain flash, a firmware image, source code or a
Kconfig/sdkconfig default (ETSI 5.4-1, 5.4-3); it lives in a store of the table, code refers to it by PSA key
ID or PKCS#11 URI, and RAM copies are wiped after use
([standards/buffers-and-strings.md](standards/buffers-and-strings.md)).

- Secure-element bus traffic runs inside the element's secure channel (SCP03 for SE050, the IO-protection
  key for ATECC608B), so sniffing the I²C bus yields nothing.
<!-- IF:lowlevel.target=embedded-linux -->
- A private-key file on the filesystem is forbidden; the encrypted data partition and its TPM- or TEE-held
  key: [architecture/edge-linux.md](architecture/edge-linux.md).
<!-- /IF -->
- Wear, atomicity and schema versioning of stored records:
  [standards/storage-and-nvm.md](standards/storage-and-nvm.md).

## 3. Provisioning and onboarding

| Manufacturing situation | Onboarding pattern (AWS IoT names) | Constraint |
|---|---|---|
| unique credentials at manufacture — secure element pre-provisioned or keys generated on the line | just-in-time provisioning or registration (JITP / JITR), multi-account registration | default |
| the line cannot personalise units | fleet provisioning by trusted user | claim credential valid 5 minutes |
| neither | fleet provisioning by claim | last resort: one claim certificate per production batch plus a serial allow-list check |

- Key pairs are generated inside the store; the factory station handles CSRs and certificates only and
  records serial number → certificate fingerprint — no private key passes through it.

## 4. Crypto library

| Library | Version (release date) | Status | Pick for |
|---|---|---|---|
| Mbed TLS + TF-PSA-Crypto | 4.2.0 + 1.2.0 (2026-07-07) | active; PSA Crypto is the only API since 4.0.0 (2025-10-15) | default |
| Mbed TLS 3.6 LTS | 3.6.7 (2026-07-07) | supported until at least 2027-03 | products already on it, with a dated 4.x migration task |
| wolfSSL | 5.9.4 (2026-09-27) | active; GPL or commercial licence | DTLS 1.3 with Connection ID, FIPS builds, ML-KEM/ML-DSA |
| libsodium | 1.0.22 | active; primitives only, no TLS | non-TLS primitives |
| TinyCrypt | archived 2024-03-05 | forbidden | — |
| BoringSSL | rolling | "not intended for general use" | forbidden as a dependency |

HARD RULE: one TLS/crypto library per firmware image, picked from the table; hand-rolled primitives,
TinyCrypt and BoringSSL are forbidden.

- With Mbed TLS every call goes through PSA Crypto: `psa_crypto_init()` runs before any key or certificate
  parse, and `mbedtls_sha256_*`, `mbedtls_aes_*`, `mbedtls_ecdsa_*` and `MBEDTLS_*_ALT` hooks (removed in
  4.0) never appear in new code — accelerators and secure elements are reached through PSA key IDs.
- The library choice and its configuration header are recorded in an ADR
  ([development/documentation.md](development/documentation.md)).

```c
/* device identity key: generated inside the store, signs hashes, can never be exported */
psa_key_attributes_t attr = PSA_KEY_ATTRIBUTES_INIT;
psa_set_key_type(&attr, PSA_KEY_TYPE_ECC_KEY_PAIR(PSA_ECC_FAMILY_SECP_R1));
psa_set_key_bits(&attr, 256);
psa_set_key_usage_flags(&attr, PSA_KEY_USAGE_SIGN_HASH);    /* no PSA_KEY_USAGE_EXPORT */
psa_set_key_algorithm(&attr, PSA_ALG_ECDSA(PSA_ALG_SHA_256));
psa_set_key_lifetime(&attr, PSA_KEY_LIFETIME_PERSISTENT);
psa_set_key_id(&attr, APP_KEY_ID_DEVICE);                   /* named constant of the key-ID map */
psa_key_id_t key;
psa_status_t st = psa_generate_key(&attr, &key);            /* PSA_SUCCESS or a PSA_ERROR_* code */
```

## 5. TLS and DTLS profile

| Parameter | Value |
|---|---|
| Protocol | TLS 1.3 (RFC 8446); DTLS 1.3 (RFC 9147) over UDP; (D)TLS 1.2 only where the peer (LwM2M server, legacy broker) or the library lacks 1.3 |
| TLS 1.3 cipher suites | `TLS_AES_128_GCM_SHA256` (mandatory to implement); `TLS_CHACHA20_POLY1305_SHA256` on MCUs without AES acceleration |
| Groups · certificates | secp256r1 + X25519 · ECDSA P-256 with SHA-256 |
| (D)TLS 1.2 fallback suites | `TLS_ECDHE_ECDSA_WITH_AES_128_CCM_8`, `TLS_PSK_WITH_AES_128_CCM_8` only; CBC, static RSA and curves < 255 bits forbidden |
| UDP behind NAT | DTLS 1.3 with Connection ID; handshake retransmission starts at 9 s with exponential backoff (RFC 7925) |
| Reconnect | session resumption (RFC 7925 profile) |

HARD RULE: every unit ↔ service connection is mutually authenticated — the unit's certificate plus a server
certificate validated against trust anchors built into the image (the project's private CA or the broker's
named root CAs, never a public CA bundle); verification is never disabled, and anonymous or
username/password-only MQTT is forbidden in production.

<!-- IF:lowlevel.connectivity -->
- Per-protocol security (MQTT, CoAP with OSCORE/EDHOC, LwM2M security modes):
  [standards/connectivity-protocols.md](standards/connectivity-protocols.md).
<!-- /IF -->

## 6. Certificate renewal and trusted time

- Operational certificates renew automatically over EST (RFC 7030) or EST-coaps (RFC 9148), authenticated by
  the current certificate; every renewal generates a new key pair inside the store. The IDevID is never
  renewed in the field.
<!-- IF:lowlevel.connectivity -->
- Renewal timing, cohort staging and falling back to the previous certificate:
  [standards/device-management-and-fleet.md](standards/device-management-and-fleet.md).
<!-- /IF -->
- Wall time is untrusted until the first authenticated sync — NTS (RFC 8915) or authenticated
  device-management time; sync mechanisms: [standards/time-and-clocks.md](standards/time-and-clocks.md).

HARD RULE: certificate validity dates are always checked; before the first authenticated sync the check uses
the persisted last-known-good time (never earlier than the image's `SOURCE_DATE_EPOCH`) plus monotonic
uptime — skipping or disabling the time check is forbidden.

- The last-known-good time is persisted after an authenticated sync, at most once per 24 h (kit heuristic,
  flash wear).

## Anti-patterns

- `mbedtls_sha256_`, `mbedtls_aes_`, `mbedtls_ecdsa_`, `MBEDTLS_.*_ALT` in new code — PSA Crypto (§4).
- `tinycrypt`, `#include <tinycrypt/`, `boringssl` in `west.yml`, `conanfile` or `vcpkg.json` — a table
  library.
- `TLS_RSA_WITH_`, `_CBC_`, `MBEDTLS_SSL_PROTO_TLS1_1` — the §5 profile.
- `MBEDTLS_SSL_VERIFY_NONE`, `WOLFSSL_VERIFY_NONE`, `verify = none`, `insecure_skip_verify` — mutual TLS.
- `static const uint8_t key[16] = {`, `PRIVATE KEY-----` in source, `PSK=` in Kconfig defaults — a §2 store.
- One certificate or PSK for a whole SKU or batch — a per-unit IDevID (§1).
- `PSA_KEY_USAGE_EXPORT` on an identity key; `psa_export_key(` on a unit key — sign inside the store.
- A `.key` or `.pem` private-key file on an edge-Linux filesystem; OP-TEE < 4.11.0 with the PKCS#11 TA.
- `sntp_` against unauthenticated servers as the only time source before TLS; Mbed TLS built without
  `MBEDTLS_HAVE_TIME_DATE` (X.509 validity dates go unchecked) — §6.
- Secure-element I²C traffic without SCP03 or the IO-protection key — §2.

## Sources

- TCG DICE Layering Architecture r19 — https://trustedcomputinggroup.org/wp-content/uploads/DICE-Layering-Architecture-r19_pub.pdf · DICE Certificate Profiles r01 — https://trustedcomputinggroup.org/wp-content/uploads/DICE-Certificate-Profiles-r01_pub.pdf
- IEEE 802.1AR-2018 Secure Device Identity — https://standards.ieee.org/ieee/802.1AR/6995/ · TCG TPM 2.0 Keys for Device Identity and Attestation — https://trustedcomputinggroup.org/wp-content/uploads/TPM-2.0-Keys-for-Device-Identity-and-Attestation-v1.10r9_pub.pdf
- Microchip ATECC608B-TFLXTLS data sheet — https://ww1.microchip.com/downloads/aemDocuments/documents/SCBU/ProductDocuments/DataSheets/ATECC608B-TFLXTLS-CryptoAuthentication-Data-Sheet-DS40002249A.pdf · NXP EdgeLock SE050 — https://www.nxp.com/products/security-and-authentication/authentication/edgelock-se050-plug-trust-secure-element-family-enhanced-iot-security-with-high-flexibility:SE050
- AWS, provisioning identity in AWS IoT Core — https://docs.aws.amazon.com/whitepapers/latest/device-manufacturing-provisioning/provisioning-identity-in-aws-iot-core-for-device-connections.html
- Mbed TLS 4.0 / TF-PSA-Crypto 1.0 major changes — https://lists.trustedfirmware.org/archives/list/mbed-tls-announce@lists.trustedfirmware.org/thread/CXXFH3JQNRHEW4CHT2OHDEK5HXBOW3L4/ · Mbed TLS releases — https://github.com/Mbed-TLS/mbedtls/releases · wolfSSL releases — https://github.com/wolfSSL/wolfssl/releases · TinyCrypt (archived) — https://github.com/intel/tinycrypt
- RFC 8446 TLS 1.3 — https://www.rfc-editor.org/rfc/rfc8446.html · RFC 7925 TLS/DTLS IoT profiles — https://www.rfc-editor.org/rfc/rfc7925.html · RFC 9147 DTLS 1.3 — https://www.rfc-editor.org/info/rfc9147
- RFC 7030 EST — https://www.rfc-editor.org/info/rfc7030 · RFC 9148 EST-coaps — https://www.rfc-editor.org/info/rfc9148 · RFC 8915 NTS — https://www.rfc-editor.org/info/rfc8915
- TF-M Protected Storage — https://trustedfirmware-m.readthedocs.io/en/latest/integration_guide/services/tfm_ps_integration_guide.html · OP-TEE changelog — https://raw.githubusercontent.com/OP-TEE/optee_os/master/CHANGELOG.md · CVE-2026-33317 — https://app.opencve.io/cve/CVE-2026-33317
- ETSI EN 303 645 V3.1.3 — https://www.etsi.org/deliver/etsi_en/303600_303699/303645/03.01.03_60/en_303645v030103p.pdf

See also: [security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md) ·
[security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) ·
[standards/time-and-clocks.md](standards/time-and-clocks.md) ·
[standards/storage-and-nvm.md](standards/storage-and-nvm.md) ·
[security/security-standards.md](security/security-standards.md)
