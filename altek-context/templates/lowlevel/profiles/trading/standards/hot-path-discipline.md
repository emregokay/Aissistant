# Hot-Path Discipline

What a trading hot thread may run per event: the banned constructs and their grep gate, runtime proofs,
error paths and branch layout, dispatch, cache warming and changes to `src/hot/`. NOT here: allocation tiers
([standards/memory-and-ownership.md](standards/memory-and-ownership.md)), rings and locks
([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)), the exception policy,
logging and budgets — each linked where this doc relies on it.

## 1. What is hot

| Term | Meaning |
|---|---|
| Hot path | the per-event path: capture → decode → book → strategy → OMS → risk → encode → send ([architecture/trading-architecture.md](architecture/trading-architecture.md)) |
| Hot thread | a `hot` row of [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) — `md_<feed>`, `seq`, `engine`, `gw_<venue>` |
| Hot code | every translation unit under `libs/<component>/src/hot/` ([architecture/project-structure.md](architecture/project-structure.md)) |
| Hot executable | an `exe <target>` line of `cmake/hotpath.txt`, which lists executables only — the `src/hot/` directory is the list of hot translation units ([build/warnings-and-hardening.md](build/warnings-and-hardening.md)) |
| Cold | startup, config, logon, admin commands, `APP_COLD` handlers (§4) and every non-hot thread |

The hot path runs about 0.01 % of the time, so caches and branch predictors are cold unless §6 keeps them
warm; one thrown exception (≥ 1.5 µs) or writeback stall (18–777 µs) outspends an `ultra` budget.

HARD RULE: per event, a hot thread calls only functions defined under a `src/hot/` directory, `noexcept`
header-only code of `libs/common` that obeys §2 (rings, pools, fixed-point types, the clock adapter), the
`APP_LOG_*` frontend and `APP_COLD` handlers; any other per-event call is a defect.

## 2. Banned per event, and the gate

| Construct | Cost | Use instead |
|---|---|---|
| `new`, `malloc`, `free`, `make_shared`, `make_unique`, container growth, `std::string` | glibc `free` runs ≈ 400 lines of bookkeeping; fresh pages fault | `static`, `pool` or `arena` storage ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)) |
| `throw`, `try`, `catch`, throwing calls (`.at()`, `.value()`) | ≥ 1.5 µs per throw | flags and `app::expected` ([standards/error-handling.md](standards/error-handling.md)) |
| mutex, condition variable, semaphore, sleep, `sched_yield` | 2 threads + lock: 118 000 ms vs 300 ms single-threaded for 500 M increments | SPSC ring or seqlock ([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)); busy poll ([architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md)) |
| file I/O, `printf`, `std::cout`, synchronous log sinks, system calls outside §3 | page-cache writeback stalls of 18–777 µs | `APP_LOG_*` through the async facade ([standards/low-latency-logging.md](standards/low-latency-logging.md)) |
| `std::format`, `std::to_string`, `snprintf`, `std::regex`, `std::stod` | heap strings, locale look-ups | raw log arguments; `std::to_chars` into preallocated buffers ([standards/numerics-and-time.md](standards/numerics-and-time.md)) |
| `virtual` call, `std::function`, C `ops->` call, `dynamic_cast`, `typeid`, coroutines | indirect call without inlining; a 24-byte `std::function` capture already called `operator new` | §5 |
| node containers, `std::shared_ptr` dereference | lookups 14–24 ns vs 7–9 ns with open addressing; atomic refcounts | dense arrays ([standards/data-layout-and-cache.md](standards/data-layout-and-cache.md)); seqlock |
| `std::pow`, `exp`, `log` | glibc 2.17 `std::pow` slow path: 478 µs | tables or approximations built at init |
| `rand`, `std::random_device`, `getenv`, thread creation, `munmap`, `madvise`, recursion | libc locks, non-determinism, TLB shootdowns | state seeded from the journal, config read at boot, the fixed thread topology |

```bash
# tools/ci/hot_path_gate.sh — prints nothing and exits 0 when every src/hot/ directory is clean
HOT=$(find libs -type d -path '*/src/hot'); [ -n "$HOT" ] || exit 0; status=0
gate() { grep -rnE "$1" $HOT | grep -v '// hot-ok: ' && status=1; }
F='(^|[^.>:_[:alnum:]])'                        # a free function call, not a member call
gate "${F}(malloc|calloc|realloc|free|mmap|munmap|madvise|open|fopen|read|write|fsync|getenv|system)\("
gate "${F}(sleep|usleep|nanosleep|sched_yield|epoll_wait|poll|select|printf|fprintf|sprintf|snprintf)\("
gate "${F}(pow|exp|log|rand|atof|strtod|pthread_create)\(|dynamic_cast<|typeid\(|\bops->|\bvirtual\b"
gate '\bnew +([A-Z_]|[a-z_]+::)|\bdelete(\[\])? +[a-z_][A-Za-z0-9_]*;|make_(shared|unique)<'
gate '(push|emplace)_back\(|\.(resize|reserve)\(|\bthrow +[A-Za-z_:(]|\bthrow;|\btry *\{|\bcatch *\('
gate '\.at\(|\.value\(\)|pthread_(mutex|cond|rwlock)_|this_thread::(sleep_|yield)|\bco_(await|yield)\b'
gate 'std::(string|function|shared_ptr|map|set|unordered_map|list|deque|regex|j?thread|[a-z_]*mutex)\b'
gate 'std::(condition_variable[a-z_]*|lock_guard|unique_lock|scoped_lock|to_string|format|cout|cerr)\b'
gate 'std::(random_device|pow|exp|log|sto(i|l|ll|ul|ull|f|d|ld))\b'
exit $status
```

- `// hot-ok: init-only` marks an allocation made only inside `init()` (a book sizing its ladder), proven by
  the §3 test; other reasons get `NOLINT` review ([quality/static-analysis.md](quality/static-analysis.md));
  a comment that trips a pattern is reworded; recursion is caught by clang-tidy `misc-no-recursion`.

HARD RULE: `tools/ci/hot_path_gate.sh` prints nothing on every pull request, and a `// hot-ok:` tag names a
reason a reviewer accepted — `init-only` or a false match, never a per-event violation.

## 3. Runtime proofs

| Proof | How | Pass |
|---|---|---|
| no heap allocation after init | `tests/integration/hot_path_no_alloc/`: the test binary replaces global `operator new` and `operator delete` (C: `-Wl,--wrap=malloc,--wrap=free`), runs `init()`, then replays ≥ 100 000 recorded events (kit default) through the hot path | 0 heap calls after `init()` returns; order-table acquisitions = orders created |
| no stray system call | `perf trace -s -t <hot tid>` over 60 s of replayed production load, in the `latency` job | only the calls of the table below |

- Per event, only a new entity allocates: a new order takes one slot of its init-sized pool (the order table,
  [domain/order-lifecycle.md](domain/order-lifecycle.md); `OMS_ORDER_TABLE_FULL` when none is free); per-tick,
  per-fill and per-message paths allocate 0 B. Zero page faults after warm-up: the verification table of
  [operations/linux-memory-and-power.md](operations/linux-memory-and-power.md).

| `lowlevel.latency_class` | System calls a hot thread may make |
|---|---|
| `ultra` | none: kernel bypass carries all hot I/O ([operations/network-and-nic.md](operations/network-and-nic.md) §7); the one exception is the AF_XDP wake-up `sendto` issued when the ring's need-wakeup flag is set |
| `low` | kernel-socket I/O on its own sockets: ingress `recvmmsg` batches (UDP) and `recv` (TCP) with `MSG_DONTWAIT`, the `TCP_QUICKACK` re-arm after each `recv`, egress `send` / `sendmsg` with `MSG_DONTWAIT` ([operations/network-and-nic.md](operations/network-and-nic.md) §2, §5) |
| `standard` | the `low` calls plus the waits allowed by [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) §4 (`epoll_wait` with a timeout, futex wait and wake), issued from the thread's run loop outside `src/hot/` |

HARD RULE: a hot thread makes no system call outside its class's row above; whether it may block is decided
by [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) §4, host-side tier words
by [operations/trading-operations.md](operations/trading-operations.md) §1.

## 4. Error paths, asserts and branch layout

Checks accumulate into one flag word and branch once; the branch calls an out-of-line handler that counts
the reason and emits the code, so the happy path stays straight-line.

<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/strategy/src/hot/quoter.cpp — one flag word, one unlikely branch, the handler out of line
APP_COLD void report_skip(std::uint32_t flags, const BookTop& top) noexcept;  // counts, emits the code

std::optional<OrderRequest> Quoter::on_book(const BookTop& top) noexcept {
    std::uint32_t flags = 0;
    flags |= top.bid.m == Price::kNull ? kNoBid : 0U;
    flags |= top.ask.m == Price::kNull ? kNoAsk : 0U;
    flags |= top.quality != Quality::kValid ? kNotValid : 0U;
    if (flags != 0) [[unlikely]] { report_skip(flags, top); return std::nullopt; }
    return make_quote(top);  // the engine hands it to oms.submit() (domain/order-lifecycle.md)
}
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
/* libs/strategy/src/hot/quoter.c — one flag word, one unlikely branch, the handler out of line */
APP_COLD void quoter_report_skip(uint32_t flags, const book_top_t* top);

bool quoter_on_book(const quoter_t* q, const book_top_t* top, order_request_t* out) {
    uint32_t flags = 0;
    flags |= (top->bid.m == APP_PRICE_NULL) ? QUOTER_NO_BID : 0u;
    flags |= (top->ask.m == APP_PRICE_NULL) ? QUOTER_NO_ASK : 0u;
    if (APP_UNLIKELY(flags != 0)) { quoter_report_skip(flags, top); return false; }
    *out = quoter_make_quote(q, top);  /* the engine hands it to oms_submit() */
    return true;
}
```
<!-- /IF -->

- `<app/common/compiler.h>` defines `APP_COLD` — `[[gnu::cold]] [[gnu::noinline]]` in C++,
  `__attribute__((cold, noinline))` in C — and, for C, which has no `[[unlikely]]`, `APP_UNLIKELY(x)` as
  `__builtin_expect(!!(x), 0)`.
- `HOT_ASSERT` checks only invariants the hot code establishes itself — a ring index below capacity, a ladder
  index inside the book, a state-table index in range; wire, venue, strategy and config input becomes flags
  and error values ([standards/error-handling.md](standards/error-handling.md)).
- `[[likely]]` or `[[unlikely]]` beyond the flag branch needs a measured skew ≥ 95/5 and a before/after
  benchmark, never both on one statement; the release engine's branch layout comes from PGO
  ([build/optimization-flags.md](build/optimization-flags.md)). `[[gnu::always_inline]]`, `[[gnu::flatten]]`
  or a `noinline` other than `APP_COLD` carries `// inline: <benchmark>` naming a `tests/bench/` benchmark.

HARD RULE: every error, reject and resync handler reachable from `src/hot/` is `APP_COLD` and is entered
through one `[[unlikely]]` (C: `APP_UNLIKELY`) branch; the happy path formats nothing and logs only the
per-order events of [standards/low-latency-logging.md](standards/low-latency-logging.md).

## 5. Dispatch

- Per event, calls bind at compile time: side, venue, order type and message kind are template parameters
  or `if constexpr` branches; closed sets use `std::variant` with `std::visit` or an `index()` switch; the
  composition root picks `Engine<LiveGateway>` or `Engine<PaperGateway>` once
  ([standards/modular-design-cpp.md](standards/modular-design-cpp.md) §1); a value that selects code is a
  build input ([build/optimization-flags.md](build/optimization-flags.md) §Compile-time configuration).
- Callbacks: a template parameter, else `app::function_ref`, else `inplace_function<Sig, 32>` when stored
  (modular-design-cpp §6). C hot code reaches ports through link seams, `static inline` helpers or a
  `switch` over a closed enum ([standards/modular-design-c.md](standards/modular-design-c.md)).

HARD RULE: per-event code makes no `virtual` call, no `std::function` call and no C `ops->` call — the C
form of a virtual call; the run-time choice between implementations happens once, at composition.

## 6. Cache warming

- A hot thread that has seen no event for `warm_interval_us` — 10–100 µs, default 50 µs (kit heuristic) —
  runs one warm pass over its own stages on a canned event built at init: `md_<feed>` decode, `engine`
  book → strategy → risk, `gw_<venue>` encode, stopping before the send call.
- Warm passes record no latency sample; the interval is kept only when the `latency` job shows a better p99
  ([standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md)). Warming
  primes caches and branch predictors; it does not replace prefaulting at init.
- `tests/integration/warm_pass/` runs 10 000 warm passes and asserts a byte-identical engine snapshot and
  zero bytes handed to the gateway's socket fake.

HARD RULE: a warm pass never reaches the wire and never changes engine state — books, positions, OMS state,
risk counters, throttles, sequence numbers and the journal are identical before and after it.

## 7. Changing hot code

- A change under `src/hot/`, to a ring, to a hot thread's core or to a hot executable's flags carries the
  measurement note of [development/ai-rules.md](development/ai-rules.md) §6: the component benchmark before
  and after, plus the `latency` job result. A new file under `src/hot/` arrives with its benchmark in
  `tests/bench/<component>/` and passes §2 and §3 in the same PR; a hand-written loop in it carries
  `// hot-loop: <benchmark>` ([standards/functional-style.md](standards/functional-style.md)).

## Anti-patterns

- `std::function<void(const Tick&)> on_tick_;` in a hot class — a template parameter or `inplace_function`.
- `if (!ok) { APP_LOG_WRN(...); return; }` inline in a tick handler — set a flag; the cold handler logs.
- `HOT_ASSERT(len <= kMaxFrame)` on wire input — validate into flags and reject with a code.
- `fills_.push_back(f)` in `on_fill` — a pool slot or a pre-sized array.
- A warm pass that sends with a "test" flag, takes an order id or writes the journal — stop before send.
- `sched_yield()` or `std::this_thread::yield()` in a poll loop — busy poll.
- `*_hot.cpp` under `src/`, or `tu` lines in `cmake/hotpath.txt` — the `src/hot/` directory is the list.
- `// hot-ok:` without a reason, or on a per-event allocation — fix the code.

## Sources

- C. Cook, When a Microsecond Is an Eternity (CppCon 2017) — https://github.com/CppCon/CppCon2017/blob/master/Presentations/When%20a%20Microsecond%20Is%20an%20Eternity/When%20a%20Microsecond%20Is%20an%20Eternity%20-%20Carl%20Cook%20-%20CppCon%202017.pdf
- D. Gross, When Nanoseconds Matter (CppCon 2024) — https://cppcon.org/2024-keynote-david-gross/ · Optiver, Low Latency C++ Systems for Trading — https://www.optiver.com/insights/technology-blog/designing-low-latency-cpp-systems/ · arXiv 2309.04259, C++ Design Patterns for Low-latency Applications Including HFT — https://arxiv.org/abs/2309.04259
- cppreference, `likely`/`unlikely` — https://en.cppreference.com/w/cpp/language/attributes/likely · P0792R14, `function_ref` — https://www.open-std.org/jtc1/sc22/wg21/docs/papers/2023/p0792r14.html
- M. Thompson, Single Writer Principle — https://mechanical-sympathy.blogspot.com/2011/09/single-writer-principle.html · E. Rigtorp, Latency implications of virtual memory — https://rigtorp.se/virtual-memory/
- Linux kernel, AF_XDP — https://docs.kernel.org/networking/af_xdp.html · B. Gregg, Linux perf examples — https://www.brendangregg.com/perf.html

See also: [standards/memory-and-ownership.md](standards/memory-and-ownership.md) ·
[standards/modular-design-cpp.md](standards/modular-design-cpp.md) ·
[architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md)
