# Example: OTA state machine

The `ota` service of {{PROJECT_NAME}} in C17: a hierarchical state machine shaped like LwM2M Object 5, the
`OTA_*` codes, the `ota_pending` boot decision, a host test and the rollout config. Flow, gate, codes and
their /5 and job-status table: [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md);
state-machine rules: [architecture/execution-model.md](architecture/execution-model.md) §3. Each project-level
addition (error block, NVM key, build constant, transport adapter) is named in the comment that needs it.
<!-- IF:lowlevel.language=cpp -->
A C++ port keeps these states, signals, handlers and codes (`app::ErrorCode::kOtaNoSpace` = 9001 …), returns
`app::expected`, and binds the slot through the owner's `app::ports::FwSlot` concept.
<!-- /IF -->

## 1. Service
```c
/* libs/ota/include/app/ota/ota.h — the ota service (standards/bootloader-and-ota.md §2) */
#pragma once
#include <app/common/compiler.h>     /* APP_NODISCARD */
#include <app/common/error_blocks.h> /* gains APP_BLOCK_OTA = 9000 */
#include <app/ports/event_bus.h>     /* app_event_t, event_bus_port_t */
#include <app/ports/storage.h>       /* storage_port_t */

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
typedef enum ota_status { /* APP_BLOCK_OTA + 1 … + 11 in this order, never renumbered; owner §5 */
    OTA_OK = 0, OTA_NO_SPACE = APP_BLOCK_OTA + 1, OTA_LINK_LOST, OTA_INTEGRITY,
    OTA_UNSUPPORTED_PACKAGE, OTA_VERSION_REJECTED, OTA_INVALID_URI, OTA_UPDATE_FAILED,
    OTA_UNSUPPORTED_PROTOCOL, OTA_CANCELLED, OTA_GATE_DEFERRED, OTA_BAD_CONFIG } ota_status_t;
typedef enum ota_state { /* leaves; JOB (parent of DEFERRED..DOWNLOADED) owns CANCEL; TOP drops the rest */
    OTA_ST_IDLE, OTA_ST_DEFERRED, OTA_ST_DOWNLOADING, OTA_ST_DOWNLOADED, OTA_ST_ACTIVATING,
    OTA_ST_SELF_TEST, OTA_ST_JOB, OTA_ST_TOP, OTA_ST_COUNT } ota_state_t;
enum ota_sig { /* arg: CHUNK bytes (0 = end), STORED storage_status_t, SELF_TEST_DONE 1 = pass */
    OTA_SIG_OFFER = 1, OTA_SIG_CHUNK, OTA_SIG_LINK_LOST, OTA_SIG_GATE_RETRY, OTA_SIG_UPDATE,
    OTA_SIG_STORED, OTA_SIG_SELF_TEST_DONE, OTA_SIG_CONFIRM_TIMEOUT, OTA_SIG_CANCEL };
typedef struct ota_manifest { /* RFC 9124 fields of step 1, parsed and bounds-checked by the link */
    uint8_t vendor_id[16], class_id[16], sha256[32]; /* UUIDs; the SHA-256 of the whole image */
    uint64_t version; /* image-header version packed major.minor.revision.build (8.8.16.32) */
    uint32_t job_id, size_bytes;
} ota_manifest_t;
struct ota_link_ops { /* one adapter per transport: lwm2m_ota_link, mqtt_ota_link, fake_ota_link */
    ota_status_t (*offer)(void* ctx, ota_manifest_t* out); /* copy of the parsed offer */
    void (*fetch)(void* ctx, uint32_t offset, uint8_t* buf, size_t cap); /* -> CHUNK or LINK_LOST */
    void (*progress)(void* ctx, uint32_t job_id, uint8_t lwm2m_state);   /* /5 State */
    void (*result)(void* ctx, uint32_t job_id, ota_status_t code);       /* mapped per owner §5 */
}; /* ops return at once; CHUNK is full except the image's last, and no completion follows result() */
struct ota_host_ops { /* ota_host in libs/app/: the gate inputs and the self-test of owner §3 */
    bool (*may_update)(void* ctx);                        /* no actuation or safety cycle running */
    bool (*power_ok)(void* ctx, uint16_t min_battery_mv); /* and no brownout since boot */
    void (*start_self_test)(void* ctx); /* posts SELF_TEST_DONE after the self-test and APP_GOOD_BOOT_MS */
};
typedef struct ota_ports {
    struct { const struct ota_link_ops* ops; void* ctx; } link;
    struct { const struct ota_host_ops* ops; void* ctx; } host;
    storage_port_t storage;
    event_bus_port_t bus;
    uint16_t self; /* the event_bus target of this service */
} ota_ports_t;
typedef struct ota_config { /* plain data: loaded, validated and logged at boot */
    uint8_t vendor_id[16], class_id[16]; /* this hardware revision */
    uint64_t running_version;
    uint32_t slot_bytes, sector_bytes; /* slot minus trailer; erase sector = n × OTA_CHUNK_BYTES */
    uint16_t min_battery_mv;
    int64_t confirm_window_s, gate_retry_s; /* > APP_GOOD_BOOT_MS, < in-progress timeout; DEFERRED period */
} ota_config_t;
typedef struct ota ota_t; /* opaque; one static instance */
APP_NODISCARD ota_status_t ota_create(const ota_config_t* cfg, ota_ports_t ports, ota_t** out);
void ota_start(ota_t* self);                          /* boot decision: IDLE or SELF_TEST */
void ota_dispatch(ota_t* self, const app_event_t* e); /* one run-to-completion step */
ota_state_t ota_state(const ota_t* self);
const char* ota_status_str(ota_status_t status); /* "OTA_INTEGRITY"; standards/error-handling.md */

/* libs/ota/src/ota.c — build constants: OTA_CHUNK_BYTES (the link's block size), OTA_GET_TIMEOUT_MS */
#include <app/ota/ota.h>

#include <app/common/app_assert.h>
#include <app/fault/fault.h>   /* app_reboot(), APP_GOOD_BOOT_MS */
#include <app/ports/fw_slot.h> /* seam: mcuboot_fw_slot | idf_fw_slot | fake_fw_slot; FW_SLOT_BAD_VERSION */

#include <string.h>
enum { OTA_KEY_PENDING = 0x0901, OTA_PENDING_SCHEMA = 1, OTA_MS_PER_S = 1000 }; /* key: nvm-layout.md row */
typedef struct { /* "ota_pending": one put(); storage_hdr_t adds key, schema, CRC-32 */
    uint64_t target_version;
    uint32_t job_id, resume_offset; /* resume_offset: the last completed erase-sector boundary */
    uint8_t activated, reserved[7]; /* activated 1: step 5 ran, the next boot decides */
} ota_pending_t;
_Static_assert(sizeof(ota_pending_t) == 24, "flash layout");
struct ota {
    ota_config_t cfg;
    ota_ports_t p;
    ota_state_t state;
    uint8_t puts;    /* STORED events still to come */
    uint32_t offset; /* bytes written to the slot, valid in this boot */
    ota_manifest_t m;
    ota_pending_t rec;
    uint8_t chunk[OTA_CHUNK_BYTES]; /* reserved at init: the gate never allocates */
};
static struct ota s_ota; /* one per image; the slot adapter erases each sector before its first write */

static void result(ota_t* o, ota_status_t c) { o->p.link.ops->result(o->p.link.ctx, o->m.job_id, c); }
static void fetch(ota_t* o) { o->p.link.ops->fetch(o->p.link.ctx, o->offset, o->chunk, sizeof o->chunk); }
static void arm(ota_t* o, uint16_t sig, int64_t s) { /* s range-checked by ota_create() */
    const event_bus_status_t st =
        o->p.bus.ops->arm(o->p.bus.ctx, o->p.self, sig, (uint32_t)(s * OTA_MS_PER_S));
    APP_ASSERT(st == EVENT_BUS_OK); /* static timer object: a failure is a wiring bug */
}
static bool store(ota_t* o) { /* async: completes as STORED */
    const storage_status_t st = o->p.storage.ops->put(o->p.storage.ctx, OTA_KEY_PENDING,
        OTA_PENDING_SCHEMA, (const uint8_t*)&o->rec, sizeof o->rec);
    if (st == STORAGE_OK) { o->puts++; }
    return st == STORAGE_OK;
}
static ota_state_t finish(ota_t* o, ota_status_t code) { /* report once, clear the record */
    result(o, code);
    memset(&o->rec, 0, sizeof o->rec);
    (void)store(o); /* discard: a lost clear repeats the same report at the next boot */
    return OTA_ST_IDLE;
}
static bool gate_open(ota_t* o) { /* owner §3; the Flash and RAM rows hold by construction */
    return o->p.host.ops->may_update(o->p.host.ctx) &&
           o->p.host.ops->power_ok(o->p.host.ctx, o->cfg.min_battery_mv);
}
static ota_state_t begin(ota_t* o) { /* gate open: resume the same job, or start over */
    const ota_pending_t* r = &o->rec;
    if (r->job_id == o->m.job_id && r->target_version == o->m.version && r->activated == 0U &&
        r->resume_offset > 0U && r->resume_offset < o->m.size_bytes) {
        if (o->offset < r->resume_offset) { o->offset = r->resume_offset; } /* else: this boot got further */
        return OTA_ST_DOWNLOADING;
    }
    o->offset = 0U;
    o->rec = (ota_pending_t){.target_version = o->m.version, .job_id = o->m.job_id};
    return fw_slot_begin(o->m.size_bytes) == FW_SLOT_OK ? OTA_ST_DOWNLOADING : finish(o, OTA_UPDATE_FAILED);
}
static ota_state_t on_idle(ota_t* o, const app_event_t* e) {
    if (e->sig != OTA_SIG_OFFER) { return OTA_ST_COUNT; }
    ota_status_t st = o->p.link.ops->offer(o->p.link.ctx, &o->m); /* step 1 */
    if (st == OTA_OK && (memcmp(o->m.vendor_id, o->cfg.vendor_id, sizeof o->m.vendor_id) != 0 ||
                         memcmp(o->m.class_id, o->cfg.class_id, sizeof o->m.class_id) != 0)) {
        st = OTA_UNSUPPORTED_PACKAGE;
    }
    if (st == OTA_OK && o->m.version <= o->cfg.running_version) { st = OTA_VERSION_REJECTED; }
    if (st == OTA_OK && o->m.size_bytes > o->cfg.slot_bytes) { st = OTA_NO_SPACE; }
    if (st != OTA_OK) { return finish(o, st); } /* job status per owner §5: REJECTED is never retried */
    return gate_open(o) ? begin(o) : OTA_ST_DEFERRED;
}
static ota_state_t on_deferred(ota_t* o, const app_event_t* e) {
    if (e->sig != OTA_SIG_GATE_RETRY) { return OTA_ST_COUNT; }
    if (gate_open(o)) { return begin(o); }
    arm(o, OTA_SIG_GATE_RETRY, o->cfg.gate_retry_s);
    return OTA_ST_DEFERRED;
}
static ota_state_t on_downloading(ota_t* o, const app_event_t* e) {
    if (e->sig == OTA_SIG_LINK_LOST) { result(o, OTA_LINK_LOST); return OTA_ST_IDLE; } /* rec kept: resume */
    if (e->sig != OTA_SIG_CHUNK) { return OTA_ST_COUNT; }
    const uint32_t left = o->m.size_bytes - o->offset;
    if (e->arg == 0U) { /* end of image: step 4 */
        if (left != 0U) { return finish(o, OTA_INTEGRITY); }
        const fw_slot_status_t v = fw_slot_verify(o->m.sha256);
        if (v == FW_SLOT_OK) { return OTA_ST_DOWNLOADED; }
        return finish(o, v == FW_SLOT_BAD_VERSION ? OTA_VERSION_REJECTED : OTA_INTEGRITY);
    }
    /* wire length first; every chunk but the last is full, so resume points stay sector-aligned */
    if (e->arg > sizeof o->chunk || e->arg > left || (e->arg < sizeof o->chunk && e->arg != left)) {
        return finish(o, OTA_INTEGRITY);
    }
    if (fw_slot_write(o->offset, o->chunk, e->arg) != FW_SLOT_OK) { return finish(o, OTA_UPDATE_FAILED); }
    o->offset += e->arg;
    if (o->offset % o->cfg.sector_bytes == 0U) { /* step 3 */
        o->rec.resume_offset = o->offset;
        (void)store(o); /* discard: a refused put keeps the previous resume point */
    }
    fetch(o);
    return OTA_ST_DOWNLOADING;
}
static ota_state_t on_downloaded(ota_t* o, const app_event_t* e) {
    if (e->sig != OTA_SIG_UPDATE) { return OTA_ST_COUNT; }
    o->rec.activated = 1U; /* step 5: persisted before the test boot */
    if (gate_open(o) && store(o)) { return OTA_ST_ACTIVATING; }
    o->rec.activated = 0U;
    result(o, OTA_GATE_DEFERRED); /* the next UPDATE retries */
    return OTA_ST_DOWNLOADED;
}
static ota_state_t on_activating(ota_t* o, const app_event_t* e) {
    if (e->sig != OTA_SIG_STORED) { return OTA_ST_COUNT; }
    if (o->puts != 0U) { return OTA_ST_ACTIVATING; } /* an older put completed */
    if (e->arg == (uint32_t)STORAGE_OK && gate_open(o)) {
        if (fw_slot_request_test_boot() != FW_SLOT_OK) { return finish(o, OTA_UPDATE_FAILED); }
        app_reboot(APP_RESET_PLANNED); /* never returns; ota_start() runs in the new image */
    }
    o->rec.activated = 0U; /* undo step 5 */
    (void)store(o);        /* discard: a lost undo reports OTA_UPDATE_FAILED at boot, retried */
    result(o, OTA_GATE_DEFERRED);
    return OTA_ST_DOWNLOADED;
}
static ota_state_t on_self_test(ota_t* o, const app_event_t* e) {
    const bool passed = e->sig == OTA_SIG_SELF_TEST_DONE && e->arg == 1U;
    if (passed && fw_slot_confirm_running() == FW_SLOT_OK) { return finish(o, OTA_OK); } /* step 7 */
    if (e->sig == OTA_SIG_SELF_TEST_DONE || e->sig == OTA_SIG_CONFIRM_TIMEOUT) {
        fw_slot_reject_running(); /* never returns: the previous image boots */
    }
    return OTA_ST_COUNT;
}
static ota_state_t on_job(ota_t* o, const app_event_t* e) {
    return e->sig == OTA_SIG_CANCEL ? finish(o, OTA_CANCELLED) : OTA_ST_COUNT;
}
static ota_state_t on_top(ota_t* o, const app_event_t* e) { (void)e; return o->state; }
typedef ota_state_t (*ota_handler_t)(ota_t* o, const app_event_t* e); /* OTA_ST_COUNT: pass up */
static const ota_handler_t k_handler[OTA_ST_COUNT] = {on_idle, on_deferred, on_downloading,
    on_downloaded, on_activating, on_self_test, on_job, on_top};
static const ota_state_t k_parent[OTA_ST_COUNT] = {OTA_ST_TOP, OTA_ST_JOB, OTA_ST_JOB, OTA_ST_JOB,
    OTA_ST_TOP, OTA_ST_TOP, OTA_ST_TOP, OTA_ST_TOP};
static const uint8_t k_lwm2m_state[OTA_ST_JOB] = {0U, 0U, 1U, 2U, 3U, 3U}; /* /5 State per leaf */
static void enter(ota_t* o, ota_state_t s) { /* entry actions */
    o->p.link.ops->progress(o->p.link.ctx, o->m.job_id, k_lwm2m_state[s]);
    if (s == OTA_ST_DOWNLOADING) { fetch(o); }
    if (s == OTA_ST_DEFERRED) {
        result(o, OTA_GATE_DEFERRED);
        arm(o, OTA_SIG_GATE_RETRY, o->cfg.gate_retry_s);
    }
    if (s == OTA_ST_SELF_TEST) {
        o->p.host.ops->start_self_test(o->p.host.ctx);
        arm(o, OTA_SIG_CONFIRM_TIMEOUT, o->cfg.confirm_window_s);
    }
}
void ota_dispatch(ota_t* o, const app_event_t* e) {
    if (e->sig == OTA_SIG_STORED && o->puts > 0U) { o->puts--; }
    ota_state_t next = OTA_ST_COUNT;
    for (ota_state_t s = o->state; next == OTA_ST_COUNT; s = k_parent[s]) { next = k_handler[s](o, e); }
    if (next != o->state) {
        o->state = next;
        enter(o, next);
    }
}
ota_status_t ota_create(const ota_config_t* cfg, ota_ports_t ports, ota_t** out) {
    const int64_t max_s = (int64_t)(UINT32_MAX / OTA_MS_PER_S); /* arm() takes uint32_t ms */
    if (cfg->sector_bytes == 0U || cfg->sector_bytes % OTA_CHUNK_BYTES != 0U ||
        cfg->slot_bytes % cfg->sector_bytes != 0U || cfg->gate_retry_s < 1 || cfg->gate_retry_s > max_s ||
        cfg->confirm_window_s < 1 || cfg->confirm_window_s > max_s ||
        cfg->confirm_window_s * OTA_MS_PER_S <= APP_GOOD_BOOT_MS) {
        return OTA_BAD_CONFIG;
    }
    memset(&s_ota, 0, sizeof s_ota);
    s_ota.cfg = *cfg;
    s_ota.p = ports;
    *out = &s_ota;
    return OTA_OK;
}
void ota_start(ota_t* o) { /* owner §2: at boot, ota_pending decides */
    storage_hdr_t hdr = {0};
    const storage_status_t st = o->p.storage.ops->get(o->p.storage.ctx, OTA_KEY_PENDING, &hdr,
                                                      (uint8_t*)&o->rec, sizeof o->rec, OTA_GET_TIMEOUT_MS);
    if (st != STORAGE_OK || hdr.schema != OTA_PENDING_SCHEMA || hdr.len != sizeof o->rec) {
        memset(&o->rec, 0, sizeof o->rec); /* no record, or a CRC or schema failure: IDLE */
        return;
    }
    o->m.job_id = o->rec.job_id;
    if (o->rec.activated == 0U) { return; } /* interrupted download: a retry of the job resumes */
    const bool landed = o->rec.target_version == o->cfg.running_version; /* else: reverted */
    o->state = landed && fw_slot_running_unconfirmed() /* landed and confirmed: the clear was lost */
                   ? OTA_ST_SELF_TEST : finish(o, landed ? OTA_OK : OTA_UPDATE_FAILED);
    if (o->state == OTA_ST_SELF_TEST) { enter(o, OTA_ST_SELF_TEST); }
}
ota_state_t ota_state(const ota_t* o) { return o->state; }
```

## 2. Test

One Unity test per transition drives `ota_start()`/`ota_dispatch()` and asserts `ota_state()`, `result()` and
the `fw_slot_*` calls on FFF seam fakes, `fake_storage`, `fake_event_bus` and scripted link/host doubles:
rejected offers, the deferred gate, bad chunk lengths, resume after `LINK_LOST`, `CANCEL`, confirm timeout.
```c
/* libs/ota/tests/test_ota.c */
#include <app/ota/ota.h>
#include "fakes/fake_ota.h"

#include <unity.h>
void test_ota_start_reports_update_failed_when_bootloader_reverted(void) {
    ota_t* ota = NULL;
    TEST_ASSERT_EQUAL_INT(OTA_OK, ota_create(&fake_ota_config, fake_ota_ports(), &ota));
    fake_ota_store_pending(/*activated=*/1U, fake_ota_config.running_version + 1U);
    ota_start(ota);
    TEST_ASSERT_EQUAL_INT(OTA_ST_IDLE, ota_state(ota));
    TEST_ASSERT_EQUAL_INT(OTA_UPDATE_FAILED, fake_ota_link.last_result);
    TEST_ASSERT_EQUAL_UINT(0U, fw_slot_confirm_running_fake.call_count);
}
```
<!-- IF:lowlevel.connectivity -->

## 3. Rollout config

`release/rollout.json`, committed with the release; values follow
[standards/device-management-and-fleet.md](standards/device-management-and-fleet.md) §2, and
`in_progress_timeout_s` is 3 × the canary's p95 download (600 s), longer than `confirm_window_s`:
```json
{ "release": "2.5.0", "rollback_release": "2.5.1", "must_pass_through": false,
  "cohorts": [{ "name": "canary", "max_pct": 1, "max_devices": 50, "soak_h": 24 }, { "name": "fleet" }],
  "stages_pct": [5, 25, 50, 100], "abort_pct": 5, "abort_min_executions": 100, "max_retries": 3,
  "in_progress_timeout_s": 1800, "maintenance_window": { "cron": "0 2 * * *", "duration_min": 240 } }
```
<!-- /IF -->

## Anti-patterns

- `fw_slot_request_test_boot(` before the last `STORED` of the `ota_pending` put — wait for it (§1 order).
- `case OTA_SIG_CANCEL:` in every state handler — the `JOB` superstate handles it once.
- `fw_slot_write(` with a link length not bounded by the buffer and `size_bytes - offset` — `on_downloading`.
- `vTaskDelay(` or `k_sleep(` while the gate is closed — arm `GATE_RETRY`; `malloc(` for the chunk — static.

## Sources

- MCUboot design (test swap, confirm, revert) — https://docs.mcuboot.com/design.html · ESP-IDF OTA and rollback — https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-reference/system/ota.html
- RFC 9019 — https://www.rfc-editor.org/rfc/rfc9019.html · RFC 9124 — https://www.rfc-editor.org/rfc/rfc9124.html · OMA LwM2M Object 5 — https://raw.githubusercontent.com/OpenMobileAlliance/lwm2m-registry/prod/5.xml
- AWS IoT Jobs rollout, abort, timeout — https://docs.aws.amazon.com/iot/latest/developerguide/jobs-configurations-details.html · Memfault OTA checklist — https://memfault.com/blog/ota-update-checklist-for-embedded-devices/ · Unity — https://github.com/ThrowTheSwitch/Unity

See also: [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md) ·
[architecture/execution-model.md](architecture/execution-model.md) ·
[standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) ·
[standards/storage-and-nvm.md](standards/storage-and-nvm.md) · [examples/README.md](examples/README.md)
