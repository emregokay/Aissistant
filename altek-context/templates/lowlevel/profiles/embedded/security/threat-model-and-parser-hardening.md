# Threat Model and Parser Hardening

The threat model of {{PROJECT_NAME}} — assets, data-flow inventory, STRIDE, attacker model — plus where
attacker-facing parsers run, how rejected input is handled, and privacy and data minimisation. NOT here:
buffer and parser mechanics, including the length/index/count check
([standards/buffers-and-strings.md](standards/buffers-and-strings.md)); fuzz lanes, corpus and budgets
([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)); the regulation map
([security/security-standards.md](security/security-standards.md)).

## 1. The threat-model artifact

`docs/security/threat-model.md` is the one threat model of the product:

| Section | Content |
|---|---|
| Assets | identity keys, firmware, credentials, user and personal data, the actuation or safety function |
| Data-flow inventory (§2) | one row per flow that crosses a trust boundary |
| STRIDE (§3) | per flow and letter: threat, mitigation with a link to the owning doc, residual risk |
| Attacker model (§4) | the highest PA and AA level in scope; the PSA Certified target level |
| Data inventory (§6) | every field that leaves the unit |
| Residual risks | accepted risks, each with an owner and a review date |

HARD RULE: the threat model exists before the first external interface merges, and the PR that adds or
changes an interface updates its inventory and STRIDE rows in the same change.

- Before certification the model is checked against OWASP ISVS 1.0.0-RC2 (2025-10) chapters V1–V5 and the
  PSA Certified threat model (TMSA) of the device class; the result is recorded in the file.

## 2. Data-flow inventory

| Flow | Examples | Trust boundary |
|---|---|---|
| Radio | BLE, Thread, Wi-Fi, LoRaWAN | air interface |
| Network and cloud | MQTT, CoAP, LwM2M, HTTPS | unit ↔ network |
| Wired service ports | USB, UART console, CAN, Modbus | enclosure |
| Local UI | buttons, display, companion app over BLE | user |
| Update | OTA manifest, image header, delta patch | update service |
| Debug | SWD/JTAG, bootloader console | enclosure |
| Persisted input | settings and records read back from flash | earlier firmware, power loss |
| Board buses | secure element, sensors on I²C/SPI | board |

Every row names the parser entry point, the task that runs it (§5), the flow's authentication, its reject
limit, its fuzz target `tests/fuzz/<parser>_fuzz.*` and whether the interface ships in production.

HARD RULE: an interface without an inventory row marked "production" is disabled in the production build
configuration (Kconfig, sdkconfig or build option) — not merely hidden or undocumented (ETSI EN 303 645
provision 5.6-1).

- Unauthenticated peers get the minimum of security-relevant information: no key material, debug state or
  detailed software version (ETSI 5.6-2).
- A flow whose bytes reach a parser has a fuzz target before that parser merges (mandate and budgets:
  [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)).

## 3. STRIDE per flow

| Letter | Question for the flow | Default mitigation (owner) |
|---|---|---|
| Spoofing | can a peer pose as the service or as another unit? | mutual TLS and per-unit identity ([security/device-identity-and-crypto.md](security/device-identity-and-crypto.md)) |
| Tampering | can data or code change in transit or at rest? | AEAD links, signed images, protected storage |
| Repudiation | can a security-relevant action go unrecorded? | security events (§5) |
| Information disclosure | can keys or personal data leak? | key stores, debug lockdown, data minimisation (§6) |
| Denial of service | can input exhaust CPU, RAM, flash or battery? | bounded parsers, reject limits (§5), watchdog ([standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md)) |
| Elevation of privilege | can a parser bug reach keys or actuation? | unprivileged parser tasks (§5), TrustZone isolation |

- Every flow has one entry per letter: a threat with its mitigation, or `n/a` with a reason — a blank cell
  fails review.
<!-- IF:lowlevel.secure_boot -->
- Signed images, TrustZone isolation and debug lockdown:
  [security/secure-boot-and-root-of-trust.md](security/secure-boot-and-root-of-trust.md).
<!-- /IF -->

## 4. Attacker model

| Axis | Levels (OWASP ISTG) | Rule |
|---|---|---|
| Physical access | PA-1 remote (network or radio) … PA-4 invasive (decapping, fault injection); PA-3 = non-invasive probing such as SWD | PA-3 is in scope for every consumer device |
| Authorisation | AA-1 anonymous … AA-4 manufacturer | the model states the highest level an attacker is assumed to hold |

- PA-4 in scope: secrets live in a secure element and the product targets PSA Certified level 3 (level
  choice: [security/security-standards.md](security/security-standards.md)) — a debug lock alone does not
  stop voltage glitching.

## 5. Parsers at the trust boundary

41 of 108 Zephyr security advisories in 2026 were a length, index, type or count taken from the wire and
used unchecked; the checks are owned by [standards/buffers-and-strings.md](standards/buffers-and-strings.md).

HARD RULE: on MPU-equipped cores (Cortex-M3 and later) attacker-facing parsers — protocol decoders, scripting
engines, third-party stacks — run in an unprivileged task that reaches only its own stack, buffers and
queues; a parser never runs in an ISR, in privileged kernel context or in the task that holds key material.

| Platform | Mechanism |
|---|---|
<!-- IF:lowlevel.rtos=freertos -->
| FreeRTOS-MPU | `xTaskCreateRestrictedStatic()` with a priority that omits `portPRIVILEGE_BIT` |
<!-- /IF -->
<!-- IF:lowlevel.rtos=zephyr -->
| Zephyr user mode | `CONFIG_USERSPACE=y`; a `K_USER` thread in a memory domain of ≤ `CONFIG_MAX_DOMAIN_PARTITIONS` partitions |
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
| Edge Linux | one sandboxed service per parser class under the service contract of [architecture/edge-linux.md](architecture/edge-linux.md) |
<!-- /IF -->

- MPU region sizes, alignment and stack guards:
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md).

HARD RULE: malformed or unauthenticated input never resets, halts or asserts the unit: the parser returns a
`<PREFIX>_<CAUSE>` code ([standards/error-handling.md](standards/error-handling.md)), the frame is dropped,
the flow's reject counter increments, and a flow above its reject limit (§2) is throttled or disconnected.

- Security events implement the NIST IR 8259A capability "cybersecurity state awareness": parse rejects,
  authentication failures, signature and rollback rejections and debug unlocks are counted per flow and
  reported with telemetry — never with payload bytes.

```c
/* <pkg>/security/sec_events.h — counters only: no payload bytes, no personal data */
typedef enum {
    SEC_EV_PARSE_REJECT, SEC_EV_AUTH_FAIL, SEC_EV_SIG_FAIL, SEC_EV_ROLLBACK_REJECT, SEC_EV_DEBUG_UNLOCK,
} sec_event_t;
void sec_event_record(sec_event_t ev, uint16_t flow_id, uint16_t code);  /* task context only */
```

## 6. Privacy and data minimisation

- The data inventory lists every field that leaves the unit with its purpose, destination and retention; a
  field without a documented purpose is not collected (GDPR Art. 5(1)(c); data protection by design, Art. 25).
- The telemetry disclosure — what is collected, why, by whom and for how long — ships with the product
  (ETSI 6-1, 6-5).

HARD RULE: analytics and diagnostics fields carry the unit's pseudonymous ID, never a MAC address, IMEI or
serial number; the mapping to hardware identifiers stays in the provisioning registry.

HARD RULE: one local factory-reset action erases operational keys (LDevID, pairing and session keys), user
data and Wi-Fi/Thread credentials in a single step; the IDevID survives (ETSI 5.11-1).

- Logs, crash dumps and security events carry no secrets and no personal data.
<!-- IF:lowlevel.connectivity -->
- Radio privacy (BLE randomized resolvable private addresses):
  [standards/connectivity-protocols.md](standards/connectivity-protocols.md).
<!-- /IF -->

## Anti-patterns

- A new interface, port or service merged without its inventory and STRIDE rows — §1, §2.
- A UART shell, debug console or unused BLE service compiled into the production configuration — §2.
- A decoder task created with `portPRIVILEGE_BIT`, a parser in an ISR or in the task holding keys — §5.
- `APP_ASSERT(`, `k_panic(` or a reset on a malformed frame — return a code, drop, count (§5).
- `memcpy(dst, payload, len_from_wire)` without the `remaining` check —
  [standards/buffers-and-strings.md](standards/buffers-and-strings.md).
- A MAC address, IMEI or serial number in a telemetry or analytics field; payload bytes in a log line — §6.
- A factory reset that leaves Wi-Fi/Thread credentials or pairing keys behind — §6.
- STRIDE cells left blank; a threat model untouched since the last interface change — §3.

## Sources

- Microsoft Threat Modeling Tool, STRIDE threats — https://learn.microsoft.com/en-us/azure/security/develop/threat-modeling-tool-threats
- OWASP IoT Security Testing Guide, attacker model — https://github.com/OWASP/owasp-istg/blob/main/src/02_framework/attacker_model.md · OWASP ISVS — https://github.com/OWASP/IoT-Security-Verification-Standard-ISVS
- PSA Certified, IoT security threat models — https://www.psacertified.org/development-resources/building-in-security/threat-models/
- ETSI EN 303 645 V3.1.3 — https://www.etsi.org/deliver/etsi_en/303600_303699/303645/03.01.03_60/en_303645v030103p.pdf · NIST IR 8259A — https://nvlpubs.nist.gov/nistpubs/ir/2020/NIST.IR.8259a.pdf
- Zephyr RFC #117126, fuzz harnesses for attacker-facing parsers — https://github.com/zephyrproject-rtos/zephyr/issues/117126 · Zephyr, fuzzing with libFuzzer and AFL++ — https://www.zephyrproject.org/exploring-fuzzing-for-zephyr-applications-with-libfuzzer-and-afl/
- FreeRTOS-MPU — https://www.freertos.org/Security/04-FreeRTOS-MPU-memory-protection-unit · Zephyr memory protection design — https://docs.zephyrproject.org/latest/kernel/usermode/memory_domain.html
- Regulation (EU) 2016/679 (GDPR) Art. 5(1)(c), 25 — https://eur-lex.europa.eu/eli/reg/2016/679/oj

See also: [standards/buffers-and-strings.md](standards/buffers-and-strings.md) ·
[quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) ·
[security/device-identity-and-crypto.md](security/device-identity-and-crypto.md) ·
[security/security-standards.md](security/security-standards.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md)
