# Connectivity protocols

Which protocol carries each link of {{PROJECT_NAME}} and the wire contract of each: MQTT 5, CoAP/OSCORE,
LwM2M, Matter, BLE, Thread, LoRaWAN, Modbus and CAN. NOT the TLS/DTLS profile or device identity
([security/device-identity-and-crypto.md](security/device-identity-and-crypto.md)), fleet semantics
([standards/device-management-and-fleet.md](standards/device-management-and-fleet.md)) or payload parsing
([security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md)).

## Protocol decision

| Need | Protocol | Security layer | Limits |
|---|---|---|---|
| Device ↔ cloud telemetry and commands over IP | MQTT 5 over TLS 1.3 | mutual TLS | QoS 2 unsupported on AWS IoT Core |
| Constrained, lossy or sleepy UDP nodes | CoAP | DTLS 1.3 with Connection ID, or OSCORE | 1-RTT; OSCORE survives proxies |
| Standardised device management and FOTA | LwM2M 1.2.1 | DTLS/TLS or OSCORE; security mode 2 or 4 | Objects /0 /1 /3 /5; 9 transport bindings |
| Smart-home interoperability | Matter ≥ 1.4.2 | CASE/PASE, DAC + CRL | camera products need 1.5 |
| Short-range phone or hub link, ranging | BLE (Core 6.x features) | LE Secure Connections | 6.1 randomized RPA; 6.0 Channel Sounding |
| Low-power IPv6 mesh in the home | Thread 1.4 | network key, ePSKc credential sharing | carries Matter over Thread |
| km range, bytes per day | LoRaWAN L2 1.0.4 | AES-128 session keys via OTAA | no IP; needs a join server |
| Legacy industrial polling | Modbus/TCP Security (port 802) | mutual TLS ≥ 1.2, role OID | plain port 502 only on isolated segments |
| In-vehicle or machine bus | CAN + AUTOSAR SecOC | truncated MAC + freshness value | plain CAN has no security |

HARD RULE: no plaintext transport in production — MQTT only over TLS (never port 1883), CoAP only over
DTLS or OSCORE (never plain port 5683), LwM2M security mode 3 (NoSec) only in lab presets, and Modbus
port 502 only on an isolated segment with a recorded decommission date.

- Discovery records each protocol in use as a `lowlevel.connectivity.<proto>` key.
- A gateway is the protocol boundary: CoAP, LwM2M, BLE and Thread stay inside the site; only MQTT or
  HTTPS crosses to the cloud.
- Every stack is an adapter: services publish through the `uplink` port — `publish(class, payload)` with
  the classes `telemetry`, `state`, `alert`, `reply` — and receive commands as events on their own port;
  no socket or client handle leaves the adapter
  ([architecture/firmware-architecture.md](architecture/firmware-architecture.md)).
- Network I/O runs in the connectivity task, never in a control-loop task or an ISR
  ([architecture/execution-model.md](architecture/execution-model.md)).

## Client libraries

| Protocol | Library | Version (date) | Where | Notes |
|---|---|---|---|---|
| MQTT | coreMQTT | 5.0.2 in FreeRTOS 202604-LTS (supported to 2028-04-30) | FreeRTOS | MQTT 5; moving from 2.x follows the v2 → v5 migration guide |
| MQTT | Zephyr `net/mqtt` | in-tree (Zephyr 4.4.x) | Zephyr | MQTT 3.1.0, 3.1.1 and 5.0 over sockets or TLS |
| MQTT | esp-mqtt, component `espressif/mqtt` | v1.1.0 (2026-07-30) | ESP-IDF ≥ 6.0 | outside the IDF tree since 6.0; MQTT 5; TCP, TLS, WS, WSS |
| MQTT | Eclipse Paho MQTT C | 1.3.16 (2026-02-20) | edge Linux | MQTT 5; sync and async APIs |
| CoAP | libcoap | ≥ 4.3.5b (2026-04-11) | Linux, RTOS ports | < 4.3.5 has a stack overflow in address resolution; DTLS 1.3 via wolfSSL |
| CoAP | Zephyr `net/coap` | in-tree | Zephyr | the base of Zephyr LwM2M |
| LwM2M | Anjay | 3.15.0 (2026-09-18) | Zephyr, FreeRTOS, ThreadX, Linux | LwM2M 1.1 + most of 1.2; commercial use needs a free registration (≥ 3.10.0) |
| LwM2M | Zephyr `net/lwm2m` | in-tree | Zephyr | 1.0.2 default, 1.1.1 via Kconfig, no 1.2 |

HARD RULE: new designs use only the libraries above, pinned with the SDK
([standards/platform-sdks.md](standards/platform-sdks.md)); Paho embedded-c (last release 1.1.0, 2017),
Eclipse Wakaama (archived 2026-09-15) and libcoap < 4.3.5b are forbidden.

## Connection hygiene

- Reconnect with exponential backoff from 1 s doubling to a 120 s cap, plus 10–30 % random jitter; never a
  fixed interval and never more than 1 CONNECT/s per client ID (the AWS IoT Core limit).
- The backoff is a pure function with the random input injected, unit-tested on the host:
<!-- IF:lowlevel.language=c -->
```c
/* 1000 ms × 2^attempt, saturating at 120 000 ms (attempt ≥ 7), plus up to jitter_pct % (10..30) */
APP_NODISCARD uint32_t net_backoff_ms(uint32_t attempt, uint32_t rand_u32, uint8_t jitter_pct);
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
namespace app::net {  // 1000 ms × 2^attempt, saturating at 120 000 ms, plus up to jitter_pct % (10..30)
[[nodiscard]] std::uint32_t backoff_ms(std::uint32_t attempt, std::uint32_t rand_u32,
                                       std::uint8_t jitter_pct) noexcept;
}  // namespace app::net
```
<!-- /IF -->

<!-- IF:lowlevel.connectivity.mqtt -->
## MQTT 5 contract

HARD RULE: topics are `{tenant}/{site}/{device_type}/{device_id}/{channel}` — these five levels, < 100
characters, ASCII without spaces, no leading `/` — and the MQTT client ID equals `{device_id}`.

| Channel | Direction | QoS | Retain | Message Expiry | Contract |
|---|---|---|---|---|---|
| `telemetry` | device → cloud | 0; 1 when billing-relevant | no | ≤ 300 s | batching and drop policy: the fleet doc |
| `state` | device → cloud | 1 | yes | set | written only by the device |
| `config` | cloud → device | 1 | yes | set | written only by the fleet service |
| `cmd` | cloud → device | 1 | no | ≤ Session Expiry | carries Response Topic and Correlation Data |
| `reply` | device → cloud | 1 | no | none | sent to the Response Topic, echoing the Correlation Data |
| `alert` | device → cloud | 1 | no | none | — |
| `status` | device, broker (Will) | 1 | yes | none | `online` on connect; Will payload `offline`; Will Delay Interval ≥ keep-alive |

HARD RULE: QoS 2 is forbidden, and every QoS 1 command handler is idempotent — the device persists each
executed command's Correlation Data with its reply until the command's Message Expiry passes, and answers a
redelivery with the stored reply.

- Devices subscribe only to their own `…/{device_id}/cmd` and `…/{device_id}/config` plus the broker's
  reserved per-device topics (e.g. `$aws/things/{device_id}/…`); never `#` or a `+` above `{device_id}`.
  Backend consumers use shared subscriptions `$share/{group}/{filter}`.
- A retained topic has one writer and is cleared by a 0-byte retained publish; every retained topic carries
  Message Expiry except the retained `status` presence topic (birth message and Will).
- Keep-alive 60–120 s on unstable links, ≤ 30 s behind NAT, never > 1200 s (AWS IoT Core clamps to
  30–1200 s); the broker drops a silent client after 1.5 × keep-alive.
- CONNECT with Clean Start 0 and an explicit Session Expiry covering the longest offline period commands
  must survive — never the broker default (3600 s on AWS IoT Core).
- Receive Maximum ≤ 16 on MCUs (protocol default 65 535); honour the server's Maximum Packet Size;
  payloads target < 1 KB with a hard cap of 128 KB.
- AWS IoT Core limits to design for: topic ≤ 256 bytes and 7 slashes, ≤ 100 unacknowledged QoS 1
  publishes in flight, Message Expiry ≤ 7 days.
- Log CONNACK and DISCONNECT reason codes as numbers. Topic tree and client configuration of this
  product: [examples/mqtt-topic-contract.md](examples/mqtt-topic-contract.md).
<!-- /IF -->

<!-- IF:lowlevel.connectivity.coap or lowlevel.connectivity.lwm2m -->
## CoAP and OSCORE

- Secure each CoAP hop with DTLS 1.3 + Connection ID, or protect end to end with OSCORE (RFC 8613) when
  messages cross proxies or per-hop DTLS state is too costly for the node.
- OSCORE uses AES-CCM-16-64-128 and a 32-entry replay window; keys come from EDHOC (RFC 9528, 101–242
  bytes for the whole exchange); enrolment runs over EST-coaps (RFC 9148).
<!-- /IF -->

<!-- IF:lowlevel.connectivity.lwm2m -->
## LwM2M

- The spec baseline is LwM2M 1.2.1 (2022-12: 9 transport bindings incl. MQTT and HTTP, 5 security modes
  plus OSCORE); the device pins the version its library implements (Anjay: 1.1 + most of 1.2; Zephyr:
  1.0.2 by default, 1.1.1 via Kconfig).
- Production uses security mode 2 (X.509) or 4 (X.509 + EST).
- Implemented objects and the /5 firmware contract:
  [standards/device-management-and-fleet.md](standards/device-management-and-fleet.md).
<!-- /IF -->

<!-- IF:lowlevel.connectivity.matter or lowlevel.connectivity.ble or lowlevel.connectivity.thread -->
## Matter, BLE, Thread

| Stack | Pin | Rules |
|---|---|---|
<!-- /IF -->
<!-- IF:lowlevel.connectivity.matter -->
| Matter | spec ≥ 1.4.2; `connectedhomeip` SDK tag pinned (v1.6.1.0, 2026-09-25, latest verified) | VID verification, Access Restriction Lists and DAC CRL checks on; cameras need 1.5; border routers serve ≥ 150 Thread devices |
<!-- /IF -->
<!-- IF:lowlevel.connectivity.ble or lowlevel.connectivity.matter -->
| BLE | Bluetooth Core ≥ 5.0 | LE Secure Connections only — LE legacy pairing is forbidden; randomized RPA (6.1) where tracking is a privacy risk; Channel Sounding (6.0) for secure ranging and anti-relay |
<!-- /IF -->
<!-- IF:lowlevel.connectivity.thread or lowlevel.connectivity.matter -->
| Thread | 1.4 on border routers (the only certifiable BR version from 2026); other devices 1.3 or 1.4; OpenThread tag pinned (2026.09.0) | border routers ship credential sharing (ePSKc), DHCPv6-PD and NAT64 |
<!-- /IF -->

<!-- IF:lowlevel.connectivity.lorawan -->
## LoRaWAN

- LoRaWAN L2 1.0.4 (required for certification) with OTAA in production; ABP only on the bench; 1.1 only
  when the network server is proven 1.1-capable.
- DevNonce is monotonic and frame counters are 32-bit; both persist in NVM and never reset on reboot.
<!-- /IF -->

<!-- IF:lowlevel.connectivity.modbus or lowlevel.connectivity.can -->
## Industrial buses

- Modbus: serve Modbus/TCP Security on port 802 — TLS ≥ 1.2, mutual X.509, role OID extension.
- CAN: authenticate safety and actuation frames with AUTOSAR SecOC (truncated MAC + freshness counter) and
  record the freshness-value width and MAC truncation per PDU in the bus message catalog.
<!-- /IF -->

## Anti-patterns

- Topics with a leading `/`, spaces or more than 5 levels; `subscribe("#")` on a device; `retain` on
  `telemetry` — the MQTT contract.
- `MQTT_QOS_2_EXACTLY_ONCE` (Zephyr), `MQTTQoS2` (coreMQTT) or `qos = 2` — QoS 1 plus an idempotent handler.
- `keepalive = 0`, keep-alive > 1200 s, or a reconnect loop with a fixed sleep — the jittered backoff.
- Clean Start 1 (`clean_session = true`) on a device that receives commands, or the broker-default session
  expiry — Clean Start 0 and an explicit Session Expiry.
- `paho.mqtt.embedded-c`, `wakaama` or libcoap < 4.3.5b in `west.yml`, `idf_component.yml`, a `conanfile`
  or a vendored tree — the library table.
- Port `1883` or `5683` in a production configuration; LwM2M NoSec outside a lab preset.
- LoRaWAN ABP in production; DevNonce or frame counters held only in RAM.
- BLE LE legacy pairing; unauthenticated CAN actuation frames; Modbus 502 reachable beyond its segment.
- A socket or MQTT client handle in `services/` code — the `uplink` port.

## Sources

- OASIS MQTT 5.0 — https://docs.oasis-open.org/mqtt/mqtt/v5.0/os/mqtt-v5.0-os.html · EMQX client best practices — https://docs.emqx.com/en/cloud/latest/best_practices/client_development.html
- HiveMQ topic best practices — https://www.hivemq.com/blog/mqtt-essentials-part-5-mqtt-topics-best-practices/ · session and message expiry — https://www.hivemq.com/blog/mqtt5-essentials-part4-session-and-message-expiry/ · flow control — https://www.hivemq.com/blog/mqtt5-essentials-part12-flow-control/
- AWS IoT Core MQTT — https://docs.aws.amazon.com/iot/latest/developerguide/mqtt.html · quotas — https://docs.aws.amazon.com/general/latest/gr/iot-core.html
- RFC 8613 OSCORE — https://www.rfc-editor.org/rfc/rfc8613.html · RFC 9528 EDHOC — https://www.rfc-editor.org/info/rfc9528 · RFC 9148 EST-coaps — https://www.rfc-editor.org/info/rfc9148 · RFC 9147 DTLS 1.3 — https://www.rfc-editor.org/info/rfc9147
- OMA LwM2M 1.2.1 transport bindings — https://www.openmobilealliance.org/release/LightweightM2M/V1_2_1-20221209-A/HTML-Version/OMA-TS-LightweightM2M_Transport-V1_2_1-20221209-A.html · Anjay — https://github.com/AVSystem/Anjay · Zephyr LwM2M — https://docs.zephyrproject.org/latest/services/connectivity/networking/api/lwm2m.html
- coreMQTT — https://github.com/FreeRTOS/coreMQTT/releases · FreeRTOS-LTS — https://github.com/FreeRTOS/FreeRTOS-LTS · esp-mqtt — https://github.com/espressif/esp-mqtt/releases · Paho MQTT C — https://github.com/eclipse-paho/paho.mqtt.c/releases · libcoap — https://github.com/obgm/libcoap/tags · Wakaama — https://github.com/eclipse-wakaama/wakaama
- CSA Matter 1.4.2 — https://csa-iot.org/newsroom/matter-1-4-2-enhancing-security-and-scalability-for-smart-homes/ · Matter 1.5 — https://csa-iot.org/newsroom/matter-1-5-introduces-cameras-closures-and-enhanced-energy-management-capabilities/ · SDK — https://github.com/project-chip/connectedhomeip/releases
- Bluetooth Core 6.0 — https://www.bluetooth.com/core-specification-6-feature-overview/ · Thread 1.4 — https://www.threadgroup.org/Portals/0/Documents/Thread_1.4_Features_White_Paper_September_2024.pdf · Thread certification — https://www.allion.com/certification/thread/ · OpenThread — https://github.com/openthread/openthread/releases
- LoRaWAN L2 1.0.4 — https://resources.lora-alliance.org/technical-specifications/ts001-1-0-4-lorawan-l2-1-0-4-specification · TTN activation — https://www.thethingsnetwork.org/docs/lorawan/end-device-activation/
- Modbus/TCP Security — https://assets.noviams.com/novi-file-uploads/modbus/pdfs-and-documents/MB-TCP-Security-v36_2021-07-30.pdf · AUTOSAR SecOC — https://www.autosar.org/fileadmin/standards/R4.3.1/CP/AUTOSAR_SWS_SecureOnboardCommunication.pdf

See also: [standards/device-management-and-fleet.md](standards/device-management-and-fleet.md) ·
[security/device-identity-and-crypto.md](security/device-identity-and-crypto.md) ·
[security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md) ·
[standards/platform-sdks.md](standards/platform-sdks.md)
