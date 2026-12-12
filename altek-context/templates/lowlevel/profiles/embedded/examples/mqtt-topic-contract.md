# Example: MQTT topic contract

The MQTT 5 contract of one {{PROJECT_NAME}} device family as code: the topic tree, the channel matrix (QoS,
retain, expiry, Will), the client configuration struct with its boot check, the connect sequence and host
tests. Rules and bounds belong to [standards/connectivity-protocols.md](standards/connectivity-protocols.md)
(MQTT 5 contract, connection hygiene); class queues and loss to
[standards/device-management-and-fleet.md](standards/device-management-and-fleet.md) §3.

## 1. How to adapt it

- `mqtt_uplink` is the one adapter behind the `uplink` port of
  [architecture/firmware-architecture.md](architecture/firmware-architecture.md) §4 (`publish(class, payload)`,
  classes `telemetry`, `state`, `alert`, `reply`) and the only file that includes the client library.
- `error_blocks.h` gains `APP_BLOCK_MQTT_UPLINK` = 4000 (the next free N × 1000 block); C++ adds the same
  codes to `app::ErrorCode` ([standards/error-handling.md](standards/error-handling.md)).
- The identity levels come from the provisioning record, never from source or build defaults; `device_id` is
  the client ID ([security/device-identity-and-crypto.md](security/device-identity-and-crypto.md) §3); the
  broker's reserved per-device topics (`$aws/things/{device_id}/…`) are extra subscription rows of §2.

## 2. Topic tree

```text
{tenant}/{site}/{device_type}/{device_id}/{channel}      sample: t42/s0117/flowmeter/fm-00a3f2c1/cmd
t42/s0117/flowmeter/fm-00a3f2c1/
├── telemetry   device → cloud   batched samples, ≤ 1 KB per payload
├── state       device → cloud   the reported document, retained
├── config      cloud → device   the desired document, retained
├── cmd         cloud → device   carries Response Topic and Correlation Data
├── reply       device → cloud   to the command's Response Topic, same Correlation Data
├── alert       device → cloud   faults, reset reasons, security events
└── status      device and Will  online / offline, retained
```

| Subscriber | Filters |
|---|---|
| this device (QoS 1) | `t42/s0117/flowmeter/fm-00a3f2c1/cmd`, `t42/s0117/flowmeter/fm-00a3f2c1/config` |
| telemetry ingest | `$share/ingest/t42/+/flowmeter/+/telemetry` |
| fleet service | `$share/fleet/t42/+/+/+/state`, and the same shape for `status`, `reply`, `alert` |

## 3. Contract

<!-- IF:lowlevel.language=c -->
```c
/* libs/mqtt_uplink/include/app/mqtt_uplink/mqtt_contract.h — pure: no client library, no I/O */
#pragma once
#include <app/common/compiler.h>     /* APP_NODISCARD */
#include <app/common/error_blocks.h> /* APP_BLOCK_MQTT_UPLINK = 4000 */

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
enum { MQTT_UPLINK_TOPIC_MAX = 100, MQTT_UPLINK_LEVEL_MAX = 22 }; /* incl. NUL: 4 × 21 + 4 + 9 = 97 */
typedef enum { MQTT_UPLINK_OK = 0, MQTT_UPLINK_BAD_CONFIG = APP_BLOCK_MQTT_UPLINK + 1,
               MQTT_UPLINK_BAD_TOPIC = APP_BLOCK_MQTT_UPLINK + 2 } mqtt_uplink_status_t;
typedef enum { MQTT_CH_TELEMETRY, MQTT_CH_STATE, MQTT_CH_CONFIG, MQTT_CH_CMD, MQTT_CH_REPLY,
               MQTT_CH_ALERT, MQTT_CH_STATUS, MQTT_CH_COUNT } mqtt_channel_t;
typedef enum { MQTT_EXP_NONE, MQTT_EXP_TELEMETRY, MQTT_EXP_STATE, MQTT_EXP_SENDER } mqtt_expiry_t;
typedef struct { /* name: the fifth level; inbound: subscribed, never published; qos: 0 or 1 */
    const char* name; bool inbound; uint8_t qos; bool retain; mqtt_expiry_t expiry;
} mqtt_channel_spec_t;
typedef struct { /* plain data: provisioning record + product values, checked once at boot */
    char tenant[MQTT_UPLINK_LEVEL_MAX], site[MQTT_UPLINK_LEVEL_MAX];
    char device_type[MQTT_UPLINK_LEVEL_MAX], device_id[MQTT_UPLINK_LEVEL_MAX]; /* device_id = client ID */
    uint16_t keepalive_s;        /* 1..1200: 60..120 on unstable links, <= 30 behind NAT */
    uint16_t will_delay_s;       /* >= keepalive_s: a reconnect does not flap presence */
    uint32_t session_expiry_s;   /* > 0: the longest offline period commands must survive */
    uint32_t state_expiry_s;     /* retained state: 1..604 800 (7 days) */
    uint16_t telemetry_expiry_s; /* 1..300 */
    uint16_t receive_max;        /* 1..16 on MCUs */
    uint8_t telemetry_qos;       /* 0, or 1 when billing-relevant */
    uint8_t jitter_pct;          /* 10..30, passed to net_backoff_ms() */
} mqtt_uplink_config_t;
APP_NODISCARD const mqtt_channel_spec_t* mqtt_uplink_channel(mqtt_channel_t ch); /* NULL: out of range */
APP_NODISCARD mqtt_uplink_status_t mqtt_uplink_config_check(const mqtt_uplink_config_t* cfg);
/* "{tenant}/{site}/{device_type}/{device_id}/{channel}" into out; cfg passed mqtt_uplink_config_check() */
APP_NODISCARD mqtt_uplink_status_t mqtt_uplink_topic(const mqtt_uplink_config_t* cfg, mqtt_channel_t ch,
                                                     char* out, size_t cap, size_t* len);
APP_NODISCARD uint32_t mqtt_uplink_expiry_s(const mqtt_uplink_config_t* cfg, mqtt_channel_t ch); /* 0: none */

/* libs/mqtt_uplink/src/mqtt_contract.c — rows: standards/connectivity-protocols.md, MQTT 5 contract */
#include <app/mqtt_uplink/mqtt_contract.h>

#include <stdio.h>  /* snprintf */
#include <string.h> /* strnlen */
static const mqtt_channel_spec_t k_channels[MQTT_CH_COUNT] = { /* the channel matrix */
    [MQTT_CH_TELEMETRY] = {"telemetry", false, 0u, false, MQTT_EXP_TELEMETRY}, /* QoS: telemetry_qos */
    [MQTT_CH_STATE] = {"state", false, 1u, true, MQTT_EXP_STATE},    /* written by the device only */
    [MQTT_CH_CONFIG] = {"config", true, 1u, true, MQTT_EXP_SENDER},  /* written by the fleet service only */
    [MQTT_CH_CMD] = {"cmd", true, 1u, false, MQTT_EXP_SENDER},       /* expiry <= Session Expiry */
    [MQTT_CH_REPLY] = {"reply", false, 1u, false, MQTT_EXP_NONE},    /* to the command's Response Topic */
    [MQTT_CH_ALERT] = {"alert", false, 1u, false, MQTT_EXP_NONE},
    [MQTT_CH_STATUS] = {"status", false, 1u, true, MQTT_EXP_NONE},   /* "online"; the Will says "offline" */
};
const mqtt_channel_spec_t* mqtt_uplink_channel(mqtt_channel_t ch) {
    return (unsigned)ch < (unsigned)MQTT_CH_COUNT ? &k_channels[ch] : NULL;
}
/* 1..21 printable ASCII characters; '/' '+' '#' break the five levels or act as wildcards, and '$' marks
   broker topics (MQTT 5 §4.7); the owner bans spaces */
static bool level_ok(const char* s) {
    const size_t n = strnlen(s, MQTT_UPLINK_LEVEL_MAX);
    if (n == 0u || n == MQTT_UPLINK_LEVEL_MAX) { return false; } /* empty, or not NUL-terminated */
    for (size_t i = 0u; i < n; ++i) {
        const unsigned char c = (unsigned char)s[i];
        if (c <= 0x20u || c >= 0x7Fu || c == '/' || c == '+' || c == '#' || c == '$') { return false; }
    }
    return true;
}
mqtt_uplink_status_t mqtt_uplink_config_check(const mqtt_uplink_config_t* c) {
    const bool levels = level_ok(c->tenant) && level_ok(c->site) && level_ok(c->device_type) &&
                        level_ok(c->device_id);
    const bool timers = c->keepalive_s >= 1u && c->keepalive_s <= 1200u &&
                        c->will_delay_s >= c->keepalive_s && c->session_expiry_s > 0u &&
                        c->state_expiry_s >= 1u && c->state_expiry_s <= 604800u &&
                        c->telemetry_expiry_s >= 1u && c->telemetry_expiry_s <= 300u;
    const bool flow = c->receive_max >= 1u && c->receive_max <= 16u && c->telemetry_qos <= 1u &&
                      c->jitter_pct >= 10u && c->jitter_pct <= 30u;
    return levels && timers && flow ? MQTT_UPLINK_OK : MQTT_UPLINK_BAD_CONFIG;
}
mqtt_uplink_status_t mqtt_uplink_topic(const mqtt_uplink_config_t* cfg, mqtt_channel_t ch, char* out,
                                       size_t cap, size_t* len) {
    if ((unsigned)ch >= (unsigned)MQTT_CH_COUNT) { return MQTT_UPLINK_BAD_TOPIC; }
    const int n = snprintf(out, cap, "%s/%s/%s/%s/%s", cfg->tenant, cfg->site, cfg->device_type,
                           cfg->device_id, k_channels[ch].name);
    if (n < 0 || (size_t)n >= cap || n >= MQTT_UPLINK_TOPIC_MAX) { return MQTT_UPLINK_BAD_TOPIC; }
    *len = (size_t)n;
    return MQTT_UPLINK_OK;
}
uint32_t mqtt_uplink_expiry_s(const mqtt_uplink_config_t* cfg, mqtt_channel_t ch) {
    if ((unsigned)ch >= (unsigned)MQTT_CH_COUNT) { return 0u; }
    switch (k_channels[ch].expiry) {
    case MQTT_EXP_TELEMETRY: return cfg->telemetry_expiry_s;
    case MQTT_EXP_STATE: return cfg->state_expiry_s;
    default: return 0u; /* none, or set by the cloud sender */
    }
}
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/mqtt_uplink/include/app/mqtt_uplink/contract.hpp — pure: no client library, no I/O
#pragma once
#include <app/common/expected.hpp> // app::expected, app::fail, app::ErrorCode

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <span>
namespace app::mqtt_uplink {
inline constexpr std::size_t kTopicMax = 100; // incl. NUL: every topic stays under 100 characters
inline constexpr std::size_t kLevelMax = 22;  // incl. NUL: 4 × 21 + 4 '/' + "telemetry" = 97
enum class Channel : std::uint8_t { kTelemetry, kState, kConfig, kCmd, kReply, kAlert, kStatus };
enum class Expiry : std::uint8_t { kNone, kTelemetry, kState, kSender };
struct ChannelSpec { // name: the fifth level; inbound: subscribed, never published; qos: 0 or 1
    const char* name; bool inbound; std::uint8_t qos; bool retain; Expiry expiry;
};
// rows: standards/connectivity-protocols.md, MQTT 5 contract; index = Channel
inline constexpr std::array<ChannelSpec, 7> kChannels{{
    {"telemetry", false, 0, false, Expiry::kTelemetry}, // QoS: Config::telemetry_qos
    {"state", false, 1, true, Expiry::kState},          // written by the device only
    {"config", true, 1, true, Expiry::kSender},         // written by the fleet service only
    {"cmd", true, 1, false, Expiry::kSender},           // expiry <= Session Expiry
    {"reply", false, 1, false, Expiry::kNone},          // to the command's Response Topic
    {"alert", false, 1, false, Expiry::kNone},
    {"status", false, 1, true, Expiry::kNone},          // "online"; the Will says "offline"
}};
static_assert(std::ranges::all_of(kChannels, [](const ChannelSpec& c) { return c.qos <= 1; }));
using Level = std::array<char, kLevelMax>; // NUL-terminated
struct Config { // plain data: provisioning record + product values, checked once at boot
    Level tenant, site, device_type, device_id; // device_id = MQTT client ID
    std::uint16_t keepalive_s;        // 1..1200: 60..120 on unstable links, <= 30 behind NAT
    std::uint16_t will_delay_s;       // >= keepalive_s: a reconnect does not flap presence
    std::uint32_t session_expiry_s;   // > 0: the longest offline period commands must survive
    std::uint32_t state_expiry_s;     // retained state: 1..604'800 (7 days)
    std::uint16_t telemetry_expiry_s; // 1..300
    std::uint16_t receive_max;        // 1..16 on MCUs
    std::uint8_t telemetry_qos;       // 0, or 1 when billing-relevant
    std::uint8_t jitter_pct;          // 10..30, passed to app::net::backoff_ms()
};
// 1..21 printable ASCII characters; '/' '+' '#' break the five levels or act as wildcards, and '$' marks
// broker topics (MQTT 5 §4.7); the owner bans spaces
[[nodiscard]] constexpr bool level_ok(const Level& l) noexcept {
    const auto end = std::ranges::find(l, '\0');
    return end != l.begin() && end != l.end() && std::all_of(l.begin(), end, [](char c) {
        return c > ' ' && c < '\x7f' && c != '/' && c != '+' && c != '#' && c != '$';
    });
}
[[nodiscard]] constexpr bool valid(const Config& c) noexcept {
    return level_ok(c.tenant) && level_ok(c.site) && level_ok(c.device_type) && level_ok(c.device_id) &&
           c.keepalive_s >= 1 && c.keepalive_s <= 1200 && c.will_delay_s >= c.keepalive_s &&
           c.session_expiry_s > 0 && c.state_expiry_s >= 1 && c.state_expiry_s <= 604'800 &&
           c.telemetry_expiry_s >= 1 && c.telemetry_expiry_s <= 300 && c.receive_max >= 1 &&
           c.receive_max <= 16 && c.telemetry_qos <= 1 && c.jitter_pct >= 10 && c.jitter_pct <= 30;
}
[[nodiscard]] constexpr const ChannelSpec& spec(Channel ch) noexcept {
    return kChannels[static_cast<std::size_t>(ch)];
}
// "{tenant}/{site}/{device_type}/{device_id}/{channel}"; c passed valid()
[[nodiscard]] inline app::expected<std::size_t, ErrorCode>
topic(const Config& c, Channel ch, std::span<char, kTopicMax> out) noexcept {
    const int n = std::snprintf(out.data(), out.size(), "%s/%s/%s/%s/%s", c.tenant.data(), c.site.data(),
                                c.device_type.data(), c.device_id.data(), spec(ch).name);
    if (n < 0 || static_cast<std::size_t>(n) >= out.size()) {
        return app::fail(ErrorCode::kMqttUplinkBadTopic);
    }
    return static_cast<std::size_t>(n);
}
[[nodiscard]] constexpr std::uint32_t expiry_s(const Config& c, Channel ch) noexcept { // 0: none
    switch (spec(ch).expiry) {
    case Expiry::kTelemetry: return c.telemetry_expiry_s;
    case Expiry::kState: return c.state_expiry_s;
    default: return 0; // none, or set by the cloud sender
    }
}
} // namespace app::mqtt_uplink
```
<!-- /IF -->

## 4. Connect sequence

The adapter drives the pinned client library in this order; the values come from the config struct of §3.

| Step | Packet | Content |
|---|---|---|
| 1 | TLS 1.3, mutual authentication, port 8883 | device key and trust anchors: [security/device-identity-and-crypto.md](security/device-identity-and-crypto.md) §5 |
| 2 | CONNECT | Client ID `device_id`, Clean Start 0, Keep Alive `keepalive_s`, Session Expiry Interval `session_expiry_s`, Receive Maximum `receive_max` |
| 2 | Will in the CONNECT | topic `…/status`, payload `offline`, QoS 1, retained, Will Delay Interval `will_delay_s` |
| 3 | CONNACK | reason code logged as a number; a failure closes the link and waits `net_backoff_ms(attempt, rand, jitter_pct)` (C++: `app::net::backoff_ms`); the server's Receive Maximum and Maximum Packet Size bound what is sent |
| 4 | SUBSCRIBE, when CONNACK Session Present = 0 | `…/cmd` and `…/config` at QoS 1 — no other filter |
| 5 | PUBLISH `…/status` | `online`, QoS 1, retained |
| 6 | drain the class queues | `alert` (its `lost` record first), `reply`, `state`, `telemetry`; stored records at ≤ 10 messages/s |
| in | `cmd` | parsed under [security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md) §5; a Correlation Data whose reply is stored → publish that reply again; otherwise post the command to its service, whose reply goes to the Response Topic with the same Correlation Data |
| in | `config` | parsed the same way; the whole desired document is validated, then applied atomically; a `version` ≤ the applied one is a no-op ([standards/device-management-and-fleet.md](standards/device-management-and-fleet.md) §4) |

## 5. Tests

| Tier | Cases — names and doubles: [quality/testing.md](quality/testing.md) §2–3 |
|---|---|
| host `unit` · `libs/mqtt_uplink/tests/` | config check: the sample passes; each bound fails one step outside it — keep-alive 0 and 1201, Will Delay below keep-alive, Session Expiry 0, state expiry 604 801, telemetry expiry 301, Receive Maximum 0 and 17, telemetry QoS 2, jitter 9 and 31; a level that is empty, 22 characters long or holds a space, `/`, `+`, `#` or `$` fails. Topics: every channel of the sample gives its string and length; four 21-character levels give 97 characters. Matrix: only `state`, `config` and `status` retain; only `cmd` and `config` are inbound |
| host `unit` · connect, on `fake_mqtt_client` | CONNECT carries Clean Start 0, the config's timers and the Will of §4; SUBSCRIBE lists exactly `cmd` and `config`; a redelivered `cmd` with a stored Correlation Data re-publishes the stored reply and posts no event |
<!-- IF:lowlevel.hil -->
| HIL | the rig's broker: the network pulled for 2 × keep-alive turns `status` to `offline` after `will_delay_s` and back to `online` after the reconnect; a command sent while offline runs once after the reconnect ([quality/testing-and-hil.md](quality/testing-and-hil.md) §5) |
<!-- /IF -->

<!-- IF:lowlevel.language=c -->
```c
/* libs/mqtt_uplink/tests/test_mqtt_contract.c */
#include <app/mqtt_uplink/mqtt_contract.h>

#include <unity.h>
static const mqtt_uplink_config_t k_sample = { /* product values inside the owner's bounds */
    .tenant = "t42", .site = "s0117", .device_type = "flowmeter", .device_id = "fm-00a3f2c1",
    .keepalive_s = 60u, .will_delay_s = 120u, .session_expiry_s = 86400u, .state_expiry_s = 86400u,
    .telemetry_expiry_s = 300u, .receive_max = 16u, .telemetry_qos = 0u, .jitter_pct = 20u};
void test_cmd_topic_has_five_levels(void) {
    char t[MQTT_UPLINK_TOPIC_MAX];
    size_t len = 0u;
    TEST_ASSERT_EQUAL_INT(MQTT_UPLINK_OK, mqtt_uplink_config_check(&k_sample));
    TEST_ASSERT_EQUAL_INT(MQTT_UPLINK_OK, mqtt_uplink_topic(&k_sample, MQTT_CH_CMD, t, sizeof t, &len));
    TEST_ASSERT_EQUAL_STRING("t42/s0117/flowmeter/fm-00a3f2c1/cmd", t);
    TEST_ASSERT_EQUAL_UINT(35u, (unsigned)len);
}
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/mqtt_uplink/tests/contract_test.cpp
#include <app/mqtt_uplink/contract.hpp>

#include <gtest/gtest.h>
#include <string_view>
namespace app::mqtt_uplink {
namespace {
constexpr Level lvl(std::string_view s) { Level l{}; std::ranges::copy(s, l.begin()); return l; }
// product values inside the owner's bounds
constexpr Config kSample{lvl("t42"), lvl("s0117"), lvl("flowmeter"), lvl("fm-00a3f2c1"), 60, 120, 86'400,
                         86'400, 300, 16, 0, 20};
static_assert(valid(kSample));
TEST(MqttContractTest, CmdTopicHasFiveLevels) {
    std::array<char, kTopicMax> buf{};
    const auto n = topic(kSample, Channel::kCmd, buf);
    ASSERT_TRUE(n.has_value());
    EXPECT_EQ(std::string_view(buf.data(), *n), "t42/s0117/flowmeter/fm-00a3f2c1/cmd");
}
} // namespace
} // namespace app::mqtt_uplink
```
<!-- /IF -->

## Anti-patterns

- A topic literal, or `snprintf(` of a topic, outside the contract file — `mqtt_uplink_topic()` / `topic()`.
- `#include` of `core_mqtt.h`, `zephyr/net/mqtt.h`, `mqtt_client.h` or `MQTTAsync.h` outside the adapter.
- QoS, retain or expiry chosen at a call site (`publish(topic, buf, len, 1, true)`) — the channel row.
- Tenant, site or device id in source, a Kconfig default or a CMake option — the provisioning record.
- A channel added before its row exists in the owner's MQTT 5 contract — owner first, then the tables.

## Sources

- OASIS MQTT Version 5.0 — https://docs.oasis-open.org/mqtt/mqtt/v5.0/os/mqtt-v5.0-os.html
- HiveMQ, topics and best practices — https://www.hivemq.com/blog/mqtt-essentials-part-5-mqtt-topics-best-practices/ · session and message expiry — https://www.hivemq.com/blog/mqtt5-essentials-part4-session-and-message-expiry/
- EMQX, best practices for MQTT client development — https://docs.emqx.com/en/cloud/latest/best_practices/client_development.html
- AWS IoT Core MQTT — https://docs.aws.amazon.com/iot/latest/developerguide/mqtt.html · endpoints and quotas — https://docs.aws.amazon.com/general/latest/gr/iot-core.html
- coreMQTT releases — https://github.com/FreeRTOS/coreMQTT/releases · Zephyr MQTT — https://docs.zephyrproject.org/latest/services/connectivity/networking/api/mqtt.html

See also: [standards/connectivity-protocols.md](standards/connectivity-protocols.md) ·
[standards/device-management-and-fleet.md](standards/device-management-and-fleet.md) ·
[security/device-identity-and-crypto.md](security/device-identity-and-crypto.md) ·
[examples/README.md](examples/README.md)
