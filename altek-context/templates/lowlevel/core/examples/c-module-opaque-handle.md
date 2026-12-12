# C module with an opaque handle — reference implementation

A complete C17 component — ports, public header, source with a static instance pool, CMake wiring and a
Unity + FFF unit test — demonstrating [standards/modular-design-c.md](standards/modular-design-c.md).
Comments name the doc that owns each choice; the one rule this file adds is how to reuse it.

## 1. How to adapt it

- Files: two `ports` headers, the `batcher` component (`services`) with its test, the `sw_crc32` adapter.
- `app`/`APP_` stand for the package name in [PROJECT_MAP.md](PROJECT_MAP.md); `error_blocks.h` gains
  `APP_BLOCK_SINK = 6000` and `APP_BLOCK_BATCHER = 7000`. `APP_ASSERT` is the embedded assertion macro, a
  trading repo writes `EXPECT` ([standards/error-handling.md](standards/error-handling.md)).
- C23 pin: `nullptr` for `NULL` and `= {}` for `= { 0 }`
  ([standards/language-editions.md](standards/language-editions.md) §5); another test framework
  (`{{TEST_FRAMEWORK}}`) swaps the macros only.
- Reuse: a new C component with ports or state copies this file set with `batcher`/`BATCHER` renamed, a new
  block in `error_blocks.h` and `<mod>_status_str()` done per standards/error-handling.md; its header carries
  the full Doxygen blocks of [development/documentation.md](development/documentation.md) §2 (shortened here).

## 2. Ports and public header

```c
/* libs/ports/include/app/ports/sink.h — ops-table port, bound at boot: one image drives several sinks.
 * write() copies the frame before it returns and runs in the caller's task, never in an ISR. */
#pragma once /* guard style: standards/coding-style.md */
#include <stddef.h>
#include <stdint.h>
#include <app/common/error_blocks.h>
typedef enum sink_status {
    SINK_OK = 0,
    SINK_BUSY = APP_BLOCK_SINK + 1, /* transport queue full: retry later */
} sink_status_t;
typedef struct sink_ops { sink_status_t (*write)(void* ctx, const uint8_t* frame, size_t len); } sink_ops_t;
typedef struct sink_port { const sink_ops_t* ops; void* ctx; } sink_port_t;

/* libs/ports/include/app/ports/crc32.h — link seam: each image links hw_crc32 (MCU) or sw_crc32 (host) */
#pragma once
#include <stddef.h>
#include <stdint.h>
#include <app/common/compiler.h>
APP_NODISCARD uint32_t crc32_compute(const uint8_t* data, size_t len); /* CRC-32/ISO-HDLC */

/* libs/batcher/include/app/batcher/batcher.h — the whole public surface of component "batcher" */
#pragma once
#include <stddef.h>
#include <stdint.h>
#include <app/common/compiler.h>     /* APP_NODISCARD */
#include <app/common/error_blocks.h> /* APP_BLOCK_BATCHER */
#include <app/ports/sink.h>

/* Packs records into CRC-32 framed frames for one sink. Allocation: pool — BATCHER_MAX_INSTANCES slots.
 * Context: one task per instance, never an ISR; sink.write runs inside push and flush. The owning task
 * calls batcher_flush() once per period, so no record waits longer than one period. */
typedef struct batcher batcher_t; /* opaque */
typedef struct batcher_config { /* plain data: loaded, validated and logged at boot */
    uint16_t frame_bytes;       /* payload bytes per frame: 16..256 */
} batcher_config_t;
typedef enum batcher_status {
    BATCHER_OK = 0,
    BATCHER_BAD_CONFIG = APP_BLOCK_BATCHER + 1,
    BATCHER_POOL_EXHAUSTED = APP_BLOCK_BATCHER + 2,
    BATCHER_BAD_RECORD = APP_BLOCK_BATCHER + 3,  /* empty, or longer than frame_bytes */
    BATCHER_SINK_FAILED = APP_BLOCK_BATCHER + 4, /* frame kept: the next push or flush retries */
} batcher_status_t;

/** Validates cfg, takes a slot, writes *out only on BATCHER_OK. @sideeffect takes a pool slot */
APP_NODISCARD batcher_status_t batcher_create(const batcher_config_t* cfg, sink_port_t sink,
                                              batcher_t** out);
/** Frees the slot and drops pending bytes (flush first); NULL: no-op. @sideeffect frees a pool slot */
void batcher_destroy(batcher_t* self);
/** Appends one record, flushing first when it does not fit. @sideeffect sink write */
APP_NODISCARD batcher_status_t batcher_push(batcher_t* self, const uint8_t* rec, size_t len);
/** Sends the pending frame; BATCHER_OK when empty. @sideeffect sink write */
APP_NODISCARD batcher_status_t batcher_flush(batcher_t* self);
APP_NODISCARD uint32_t batcher_pool_exhausted_count(void);             /* exported metric */
APP_NODISCARD const char* batcher_status_str(batcher_status_t status); /* "BATCHER_BAD_RECORD" */
```

## 3. Source

```c
/* libs/batcher/src/batcher.c — batcher_status_str() (one case per enumerator) is not repeated here */
#include <app/batcher/batcher.h>
#include <stdbool.h>
#include <string.h>
#include <app/common/app_assert.h> /* APP_ASSERT: standards/error-handling.md */
#include <app/ports/crc32.h>       /* link seam: the executable resolves crc32_compute */

enum { BATCHER_FRAME_MIN = 16, BATCHER_FRAME_MAX = 256, BATCHER_CRC_BYTES = 4 }; /* 260 B = sink MTU */

struct batcher {
    batcher_config_t cfg; /* copied in batcher_create */
    sink_port_t sink;
    size_t used;          /* payload bytes in buf */
    bool in_use;
    uint8_t buf[BATCHER_FRAME_MAX + BATCHER_CRC_BYTES];
};
static struct batcher s_pool[BATCHER_MAX_INSTANCES]; /* size from the build; with its counter, the */
static uint32_t s_exhausted;                          /* only mutable file-scope objects */

APP_NODISCARD static bool config_ok(const batcher_config_t* cfg) /* pure */
{
    return cfg->frame_bytes >= BATCHER_FRAME_MIN && cfg->frame_bytes <= BATCHER_FRAME_MAX;
}

batcher_status_t batcher_create(const batcher_config_t* cfg, sink_port_t sink, batcher_t** out)
{
    APP_ASSERT(cfg != NULL && out != NULL);
    APP_ASSERT(sink.ops != NULL && sink.ops->write != NULL); /* a NULL op is a wiring bug */
    if (!config_ok(cfg)) {
        return BATCHER_BAD_CONFIG; /* config is outside input: a code, never an assertion */
    }
    for (size_t i = 0u; i < (size_t)BATCHER_MAX_INSTANCES; ++i) {
        if (!s_pool[i].in_use) {
            s_pool[i] = (struct batcher){ .cfg = *cfg, .sink = sink, .in_use = true };
            *out = &s_pool[i];
            return BATCHER_OK;
        }
    }
    ++s_exhausted;
    return BATCHER_POOL_EXHAUSTED; /* never a fallback to the heap */
}

void batcher_destroy(batcher_t* self)
{
    if (self != NULL) {
        APP_ASSERT(self->in_use);
        self->in_use = false;
    }
}

batcher_status_t batcher_push(batcher_t* self, const uint8_t* rec, size_t len)
{
    APP_ASSERT(self != NULL && self->in_use && rec != NULL);
    if (len == 0u || len > (size_t)self->cfg.frame_bytes) {
        return BATCHER_BAD_RECORD;
    }
    if (len > (size_t)self->cfg.frame_bytes - self->used) { /* used <= frame_bytes: no wrap */
        const batcher_status_t st = batcher_flush(self);
        if (st != BATCHER_OK) {
            return st; /* record refused, frame kept */
        }
    }
    memcpy(&self->buf[self->used], rec, len);
    self->used += len;
    return BATCHER_OK;
}

batcher_status_t batcher_flush(batcher_t* self)
{
    APP_ASSERT(self != NULL && self->in_use);
    if (self->used == 0u) {
        return BATCHER_OK;
    }
    const uint32_t crc = crc32_compute(self->buf, self->used); /* direct call: LTO may inline it */
    for (size_t i = 0u; i < (size_t)BATCHER_CRC_BYTES; ++i) {
        self->buf[self->used + i] = (uint8_t)(crc >> (8u * i)); /* little-endian trailer */
    }
    const size_t len = self->used + (size_t)BATCHER_CRC_BYTES;
    if (self->sink.ops->write(self->sink.ctx, self->buf, len) != SINK_OK) {
        return BATCHER_SINK_FAILED; /* the port's code becomes this component's code */
    }
    self->used = 0u;
    return BATCHER_OK;
}

uint32_t batcher_pool_exhausted_count(void) { return s_exhausted; }
```

## 4. Build wiring

```cmake
# libs/batcher/CMakeLists.txt — target contract: build/cmake.md §2
add_library(batcher STATIC)
add_library(app::batcher ALIAS batcher)
target_sources(batcher PRIVATE src/batcher.c
  PUBLIC FILE_SET HEADERS BASE_DIRS include FILES include/app/batcher/batcher.h)
set_target_properties(batcher PROPERTIES ARCH_LAYER services)
target_compile_definitions(batcher PUBLIC BATCHER_MAX_INSTANCES=4) # worst case: 4 telemetry streams
target_link_libraries(batcher PUBLIC app::ports app::common        # crc32_compute stays undefined here
  PRIVATE $<BUILD_INTERFACE:app::warnings> $<BUILD_INTERFACE:app::hardening> $<BUILD_INTERFACE:app::reproducible>)
if(BUILD_TESTING) # the module, host twins of its ports, the runner
  add_executable(test_batcher tests/test_batcher.c)
  target_link_libraries(test_batcher PRIVATE app::batcher app::sw_crc32 unity fff)
  add_test(NAME test_batcher COMMAND test_batcher)
  set_tests_properties(test_batcher PROPERTIES LABELS unit TIMEOUT 60)
endif()
# libs/sw_crc32/CMakeLists.txt — seam adapters are OBJECT libraries, linked by executables only
add_library(sw_crc32 OBJECT src/sw_crc32.c)
add_library(app::sw_crc32 ALIAS sw_crc32)
set_target_properties(sw_crc32 PROPERTIES ARCH_LAYER adapters)
target_link_libraries(sw_crc32 PUBLIC app::ports app::common
  PRIVATE $<BUILD_INTERFACE:app::warnings> $<BUILD_INTERFACE:app::hardening> $<BUILD_INTERFACE:app::reproducible>)
# libs/app/CMakeLists.txt (excerpt): the image picks the engine; main.c binds uart_sink_port(uart)
target_link_libraries(firmware PRIVATE app::batcher app::hw_crc32 app::uart_sink)
```

| Mistake | Rejected by |
|---|---|
| `batcher_push(b, rec, n);` with the status dropped | `APP_NODISCARD` → `-Wunused-result`, an error under [build/warnings-and-hardening.md](build/warnings-and-hardening.md) |
| `b->used` in another module | compile error: `struct batcher` is incomplete outside `batcher.c` |
| an executable that links no CRC adapter, or two | link error: undefined reference to, or multiple definition of, `crc32_compute` |
| an exported symbol without the `batcher_` prefix | the `nm` gate of [standards/modular-design-c.md](standards/modular-design-c.md) |

## 5. Unit test

```c
/* libs/batcher/tests/test_batcher.c — Unity 2.7.0 + FFF 1.1; names and doubles: quality/testing.md.
 * The batcher_status_str() enumerator test of standards/error-handling.md also lives here. */
#include <string.h>
#include <fff.h>
#include <unity.h>
#include <app/batcher/batcher.h>
#include <app/ports/crc32.h>

DEFINE_FFF_GLOBALS;
FAKE_VALUE_FUNC(sink_status_t, sink_write_stub, void*, const uint8_t*, size_t);
static const sink_ops_t k_sink_ops = { .write = sink_write_stub };
static const batcher_config_t k_cfg = { .frame_bytes = 16u };
static uint8_t s_frame[16u + 4u];
static size_t s_frame_len;
static batcher_t* s_b;

static sink_port_t stub_sink(void) { return (sink_port_t){ .ops = &k_sink_ops, .ctx = NULL }; }
static sink_status_t capture(void* ctx, const uint8_t* frame, size_t len) /* copy: buf is reused */
{
    (void)ctx;
    TEST_ASSERT_TRUE(len <= sizeof s_frame);
    memcpy(s_frame, frame, len);
    s_frame_len = len;
    return SINK_OK;
}

void setUp(void)
{
    RESET_FAKE(sink_write_stub);
    sink_write_stub_fake.custom_fake = capture;
    s_frame_len = 0u;
    TEST_ASSERT_EQUAL_INT(BATCHER_OK, batcher_create(&k_cfg, stub_sink(), &s_b));
}
void tearDown(void) { batcher_destroy(s_b); }

void test_batcher_create_fails_when_frame_bytes_below_16(void)
{
    const batcher_config_t cfg = { .frame_bytes = 15u };
    batcher_t* b = NULL;
    TEST_ASSERT_EQUAL_INT(BATCHER_BAD_CONFIG, batcher_create(&cfg, stub_sink(), &b));
    TEST_ASSERT_NULL(b); /* *out untouched on failure */
}

void test_batcher_create_fails_when_pool_is_exhausted(void)
{
    batcher_t* more[BATCHER_MAX_INSTANCES] = { NULL };
    const uint32_t before = batcher_pool_exhausted_count();
    for (size_t i = 1u; i < (size_t)BATCHER_MAX_INSTANCES; ++i) { /* setUp holds one slot */
        TEST_ASSERT_EQUAL_INT(BATCHER_OK, batcher_create(&k_cfg, stub_sink(), &more[i]));
    }
    TEST_ASSERT_EQUAL_INT(BATCHER_POOL_EXHAUSTED, batcher_create(&k_cfg, stub_sink(), &more[0]));
    TEST_ASSERT_EQUAL_UINT32(before + 1u, batcher_pool_exhausted_count());
    for (size_t i = 1u; i < (size_t)BATCHER_MAX_INSTANCES; ++i) {
        batcher_destroy(more[i]);
    }
}

void test_batcher_push_sends_crc_framed_frame_when_record_does_not_fit(void)
{
    const uint8_t rec[10] = { 1u, 2u, 3u };
    TEST_ASSERT_EQUAL_INT(BATCHER_OK, batcher_push(s_b, rec, sizeof rec));
    TEST_ASSERT_EQUAL_UINT(0u, sink_write_stub_fake.call_count);
    TEST_ASSERT_EQUAL_INT(BATCHER_OK, batcher_push(s_b, rec, sizeof rec)); /* 20 B > 16 B: flush */
    TEST_ASSERT_EQUAL_size_t(sizeof rec + 4u, s_frame_len);
    TEST_ASSERT_EQUAL_UINT8_ARRAY(rec, s_frame, sizeof rec);
    const uint32_t trailer = (uint32_t)s_frame[10] | ((uint32_t)s_frame[11] << 8) |
                             ((uint32_t)s_frame[12] << 16) | ((uint32_t)s_frame[13] << 24);
    TEST_ASSERT_EQUAL_HEX32(crc32_compute(rec, sizeof rec), trailer);
}

void test_batcher_push_keeps_frame_when_sink_fails(void)
{
    const uint8_t rec[10] = { 0 };
    TEST_ASSERT_EQUAL_INT(BATCHER_OK, batcher_push(s_b, rec, sizeof rec));
    sink_write_stub_fake.custom_fake = NULL; /* the stub now answers return_val */
    sink_write_stub_fake.return_val = SINK_BUSY;
    TEST_ASSERT_EQUAL_INT(BATCHER_SINK_FAILED, batcher_push(s_b, rec, sizeof rec));
    sink_write_stub_fake.custom_fake = capture;
    TEST_ASSERT_EQUAL_INT(BATCHER_OK, batcher_flush(s_b)); /* the kept 10 B frame goes out */
    TEST_ASSERT_EQUAL_size_t(sizeof rec + 4u, s_frame_len);
}

int main(void) /* Ceedling generates this runner; a CMake/CTest build keeps it */
{
    UNITY_BEGIN();
    RUN_TEST(test_batcher_create_fails_when_frame_bytes_below_16);
    RUN_TEST(test_batcher_create_fails_when_pool_is_exhausted);
    RUN_TEST(test_batcher_push_sends_crc_framed_frame_when_record_does_not_fit);
    RUN_TEST(test_batcher_push_keeps_frame_when_sink_fails);
    return UNITY_END();
}
```

## Anti-patterns

- `add_library(sw_crc32 STATIC …)` for a seam adapter — `OBJECT`: an image with two engines fails to link.
- `target_link_libraries(batcher … sw_crc32)` — only executables pick a link-seam implementation.
- Reading `sink_write_stub_fake.arg1_val` after the call — the buffer is reused; copy in `custom_fake`.
- `#define BATCHER_MAX_INSTANCES` in `batcher.c` or the header — the build sets it beside its worst case.
- `APP_ASSERT(cfg->frame_bytes >= 16)` — config is outside input: return `BATCHER_BAD_CONFIG`.

## Sources

- Memfault Interrupt, Opaque Pointers and Objects in C — https://interrupt.memfault.com/blog/opaque-pointers · Embedded Artistry, Practical decoupling techniques applied to a C-based radio driver — https://embeddedartistry.com/blog/2019/08/05/practical-decoupling-techniques-applied-to-a-c-based-radio-driver/
- Unity — https://github.com/ThrowTheSwitch/Unity · Ceedling — https://github.com/ThrowTheSwitch/Ceedling · FFF — https://github.com/meekrosoft/fff
- Holzmann, The Power of Ten (rule 9, function pointers) — https://spinroot.com/gerard/pdf/P10.pdf · SEI CERT C Coding Standard (ERR33-C) — https://cmu-sei.github.io/secure-coding-standards/sei-cert-c-coding-standard/
- GCC Warning Options (`-Wunused-result`) — https://gcc.gnu.org/onlinedocs/gcc/Warning-Options.html · ctest(1) — https://cmake.org/cmake/help/latest/manual/ctest.1.html

See also: [standards/modular-design-c.md](standards/modular-design-c.md) · [quality/testing.md](quality/testing.md) ·
[standards/memory-and-ownership.md](standards/memory-and-ownership.md) ·
[examples/cpp-static-polymorphism-and-expected.md](examples/cpp-static-polymorphism-and-expected.md)
