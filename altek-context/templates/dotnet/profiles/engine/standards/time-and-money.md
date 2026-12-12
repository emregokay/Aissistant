# Time and money

Which clock stamps which field, how elapsed time is measured, how venue-local calendars are derived, and how
money is represented, rounded and converted at the engine's edges. NOT here: `TimeProvider` registration,
timers and delays ([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §6), the banned
clock APIs ([standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) §5) and wire encodings
([standards/serialization.md](standards/serialization.md) §4).

## 1. Time sources

| Source | API → type | Read by | Used for | Never |
|---|---|---|---|---|
| Wall clock | `timeProvider.GetUtcNow()` → `DateTimeOffset`, offset 0 | producers, when an event is created | `Ts`, audit, expiry deadlines | inside a stage; to time work |
| Event time | `evt.Ts`, `evt.VenueTs` | stages | business intervals: expiry, staleness, cooldown, sessions | re-stamped by a consumer |
| Monotonic marks | `Stopwatch.GetTimestamp()` → `long` | stage boundaries ([architecture/hot-path.md](architecture/hot-path.md) §4) | latency | converted to wall time, compared across processes or restarts |
| Monotonic, testable | `timeProvider.GetTimestamp()` + `GetElapsedTime(start)` | adapters, egress writers, workers | IO timeouts, `SLOW_OP`, retry budgets | per-event code |

- A duration comes from two timestamps of ONE source: `Stopwatch.GetElapsedTime(a, b)` or
  `timeProvider.GetElapsedTime(a, b)`. Under `FakeTimeProvider` the two sources differ, so mixing them is a
  defect; tests move the testable sources with `FakeTimeProvider.Advance`
  ([quality/testing.md](quality/testing.md) §4).
- The "never subtract two instants" rule of [standards/coding-style.md](standards/coding-style.md) §5 governs
  timing work. Inside a stage a business interval is `evt.Ts - state.LastTs`: both values come from the
  journal and replay identically ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §4).

HARD RULE: an event is stamped once, by its producer, with `timeProvider.GetUtcNow()` at creation; no
consumer re-stamps `Ts` and no stage reads the wall clock.

HARD RULE: latency and the elapsed time of work come from monotonic timestamps of one source; the
difference of two wall-clock readings is never a latency.

## 2. Event timestamps

| Field | Type | Set by | Rule |
|---|---|---|---|
| `Ts` | `DateTimeOffset`, offset 0 | ingress adapter or timer source | journaled (`Ts:8`); the replay clock |
| `VenueTs` | `DateTimeOffset`, offset 0 | ingress adapter, parsed from the counterparty message | counterparty business time: trade date, session |
| `Marks` | `StageMarks` (4 × `long`) | stage boundaries | latency only; excluded from the replay comparison |
| `TimerFired.Ts` | `DateTimeOffset`, offset 0 | timer source, journaled | the cause of every time-based transition |

- Ingress converts a foreign offset with `ToUniversalTime()`; a non-zero offset never reaches a stage.
- `DateTimeOffset` resolves 100 ns; a counterparty timestamp with finer precision keeps its raw integer in a
  `long` field beside `VenueTs` (its encoding: [standards/serialization.md](standards/serialization.md)).
- Counterparty clock skew = the venue's server time minus `GetUtcNow()`, measured at connect and every 60 s:
  `|skew|` > 500 ms logs a `Warning`, > 1,000 ms sets the adapter session `Degraded`
  ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §7).

## 3. Calendars and time zones

- Stages compute in UTC. Venue-local concepts — session open and close, trading day, daily-limit reset,
  holidays — are derived from `Ts`/`VenueTs` through a `TimeZoneInfo` resolved once at boot from an IANA id in
  options (`TimeZoneInfo.FindSystemTimeZoneById("America/New_York")`); results are `DateOnly` days and
  `TimeOnly` bounds.
- Holiday and half-day calendars are data with effective dates, not options: loaded from the store at boot,
  changed by an event on the owner's command channel, never read mid-event
  ([standards/configuration-and-options.md](standards/configuration-and-options.md)).
- Plain chiseled images carry no tzdata: a host that resolves zones ships on the `-extra` image family
  ([build/containers-and-deployment.md](build/containers-and-deployment.md)).

HARD RULE: venue-local time is derived through an IANA `TimeZoneInfo` resolved at boot; fixed UTC offsets,
`TimeZoneInfo.Local` and `timeProvider.GetLocalNow()` are forbidden in engine code.

## 4. Money representation

| Where | Type | Condition |
|---|---|---|
| Domain, application, adapters, journal, APIs | `decimal` in `readonly record struct` wrappers | default |
| A measured hot kernel (book aggregation, matching) | `long` fixed-point, scale fixed per instrument | ADR citing a benchmark in which `decimal` is the bottleneck ([quality/benchmarking.md](quality/benchmarking.md) §1) |
| Dimensionless statistics (volatility, correlation, z-score) | `double` | becomes a price or quantity only through §5 rounding |
| IEEE `Decimal32/64/128` (.NET 11) | not used | [standards/platform-baseline.md](standards/platform-baseline.md) §4 |

| `decimal` fact | Consequence |
|---|---|
| 128 bits: 96-bit integer, sign, scale 0–28; range ±7.9 × 10²⁸ | exact decimal fractions; 16 B, passed by `in` ([standards/memory-and-allocation.md](standards/memory-and-allocation.md) §5) |
| Arithmetic runs in software | slower than `long` — the only reason a fixed-point kernel may exist |
| Overflow throws `OverflowException` in any context | inputs are range-checked at ingress; an overflow is a fault |
| Division rounds to 28–29 significant digits | quotients are rounded (§5) before they reach an order, a report or a wire |
| 16 B reads and writes are not atomic | a shared value travels inside an immutable snapshot ([standards/concurrency-and-channels.md](standards/concurrency-and-channels.md)) |

- Dimensions are types: `Price * Quantity` yields `Notional`, `Price + Quantity` does not compile; currency
  is an attribute of the instrument or account, not a field of every value.

Fixed-point kernel rules:

- A scaled `long` never exists without its instrument in scope; the scale `s` (fractional digits, e.g. 8)
  comes from the instrument table loaded at boot and is immutable for the session.
- `decimal → long` is exact or fails: `value × 10^s` must be an integer inside the `long` range, otherwise
  the kernel returns a `*_INVALID` failure; a truncating `(long)(value * factor)` cast is forbidden.
- Products are computed as `Int128` (`(Int128)price * quantity` or `Math.BigMul`) and rescaled with a §5
  mode; sums run in a `checked` context.
- `long → decimal` happens at the kernel boundary; a CsCheck round-trip property (`decimal → long →
  decimal`) covers each instrument's range ([quality/testing.md](quality/testing.md) §1).

HARD RULE: fixed-point `long` lives only inside a kernel whose ADR cites the benchmark; it never crosses the
kernel boundary, the journal or a wire.

## 5. Rounding

| Value | `MidpointRounding` | Increment | Why |
|---|---|---|---|
| Buy limit price | `ToNegativeInfinity` | tick size | never pays more than intended |
| Sell limit price | `ToPositiveInfinity` | tick size | never sells below intended |
| Order quantity | `ToZero` | step (lot) size | never exceeds the intent or the balance |
| Display, reports, statistics | `ToEven`, named explicitly | presentation precision | unbiased over many values |

```csharp
public static class Increments                                    // Domain; allocation-free
{
    public static decimal Round(decimal value, decimal increment, MidpointRounding mode) =>
        decimal.Round(value / increment, 0, mode) * increment;        // exact when value is a multiple
}
```

- The directed modes (`ToZero`, `ToNegativeInfinity`, `ToPositiveInfinity`) move every value; `ToEven` and
  `AwayFromZero` differ only at exact midpoints.
- Arithmetic keeps full precision; a value is rounded once, at a named boundary: order build, report line or
  wire encode.

HARD RULE: every rounding call names its `MidpointRounding`; `Math.Round(x, n)` or `decimal.Round(x, n)`
(implicit `ToEven`) on a monetary value is forbidden.

<!-- IF:dotnet.trading -->
Tick, lot and minimum-notional conformance checks and their `RISK_*` codes:
[domain/pre-trade-risk.md](domain/pre-trade-risk.md).
<!-- /IF -->

## 6. Money at the edges

- Encodings — decimal string by default, `DecimalValue { int64 units; sfixed32 nanos }` as the alternative,
  invariant culture — are owned by [standards/serialization.md](standards/serialization.md) §4; UTF-8 parsing
  without transcoding by [standards/memory-and-allocation.md](standards/memory-and-allocation.md) §7.
- Before encoding, a value is rounded to its instrument's scale with the §5 mode; an unrounded 28-digit
  quotient never reaches a wire.
- A 9-decimal contract (`DecimalValue`) accepts only values with ≤ 9 fractional digits; a longer value is a
  `*_INVALID` failure at the encoder.

HARD RULE: a conversion that would lose digits (`decimal → long`, `decimal → DecimalValue`) returns a
failure; it never truncates silently.

## Anti-patterns

- `GetUtcNow(` inside a stage or a `.HotPath` namespace — use `evt.Ts`.
- `evt.Ts =` or `with { Ts =` outside the producer — stamp once, at creation.
- `GetUtcNow() - start` or `DateTimeOffset.UtcNow - ` to time work — monotonic timestamps of one source.
- `Stopwatch.GetElapsedTime(` over a `timeProvider.GetTimestamp()` value — one source per duration.
- `TimeZoneInfo.Local`, `GetLocalNow()`, `TimeSpan.FromHours(` as a venue offset — IANA zone at boot.
- `Math.Round(price, 2)`, `decimal.Round(qty, 8)` without a mode — the §5 table.
- `(long)(price * 100_000_000m)` — exact conversion or a failure.
- `Convert.ToDouble(` or `(double)` on a price, quantity or amount — stay in `decimal`.
- `Interlocked.` or `Volatile.` around a `decimal` field — publish an immutable snapshot.
- A `DecimalValue` built from an unrounded quotient — round to the instrument scale first.

## Sources

- TimeProvider overview — https://learn.microsoft.com/en-us/dotnet/standard/datetime/timeprovider-overview
- TimeProvider.GetUtcNow — https://learn.microsoft.com/en-us/dotnet/api/system.timeprovider.getutcnow
- Stopwatch.GetTimestamp — https://learn.microsoft.com/en-us/dotnet/api/system.diagnostics.stopwatch.gettimestamp
- Stopwatch.GetElapsedTime —
  https://learn.microsoft.com/en-us/dotnet/api/system.diagnostics.stopwatch.getelapsedtime
- System.Decimal — https://learn.microsoft.com/en-us/dotnet/api/system.decimal
- MidpointRounding — https://learn.microsoft.com/en-us/dotnet/api/system.midpointrounding
- Create Protobuf messages for .NET apps (decimals) — https://learn.microsoft.com/en-us/aspnet/core/grpc/protobuf
- .NET memory model — https://github.com/dotnet/runtime/blob/main/docs/design/specs/Memory-model.md
- Aeron Cluster tutorial (deterministic time) — https://github.com/aeron-io/aeron/wiki/Cluster-Tutorial
- .NET container images — https://learn.microsoft.com/en-us/dotnet/core/docker/container-images

See also: [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[standards/serialization.md](standards/serialization.md) ·
[standards/coding-style.md](standards/coding-style.md) ·
[architecture/engine-pipeline.md](architecture/engine-pipeline.md) ·
[standards/latency-measurement.md](standards/latency-measurement.md) ·
[standards/concurrency-and-channels.md](standards/concurrency-and-channels.md)
