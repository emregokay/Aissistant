# Memory and allocation

Governs how engine code allocates, borrows and lays out memory: buffers by size and lifetime, `Span<T>` and
`Memory<T>`, `stackalloc`, pools, struct design, the large object heap, UTF-8 text and lookup structures. NOT
here: GC configuration ([standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md)), which code
is hot ([architecture/hot-path.md](architecture/hot-path.md)), type-design defaults
([standards/coding-style.md](standards/coding-style.md) §3).

## 1. Buffer strategy by size and lifetime

| Size / lifetime | Strategy | Notes |
|---|---|---|
| ≤ 1,024 B, method-scoped, synchronous | `stackalloc` through `Span<T>` (§3) | never in a loop |
| 1 KB – 85,000 B, transient | `ArrayPool<T>.Shared.Rent` + `Return` in `finally` (§4) | slice to the requested length |
| ≥ 85,000 B | pre-allocated at boot or pooled for the process lifetime (§6) | LOH: gen2-only collection |
| Crosses an `await` | `MemoryPool<T>.Shared.Rent()` → `IMemoryOwner<T>` disposed once | `Memory<T>`, not `Span<T>` |
| Streaming parse of a socket or file | `System.IO.Pipelines` with pause/resume thresholds | `AdvanceTo` after every `ReadAsync` |
| Long-lived per-entity buffer | owned array on the entity, sized once | no growth on the hot path |

HARD RULE: per-event code allocates nothing at steady state — every buffer is stack, pooled or
pre-allocated; `new T[]`, `new List<T>()`, `new Dictionary<,>()` in a `.HotPath` method fail review.

## 2. `Span<T>` and `Memory<T>`

| Rule | Value |
|---|---|
| API parameter | synchronous: `Span<T>`/`ReadOnlySpan<T>`; asynchronous: `Memory<T>`/`ReadOnlyMemory<T>` |
| Read-only input | always the `ReadOnly*` form; a writable span is a promise to write |
| Lease of a `Memory<T>` argument | ends when a `void` method returns or the returned `Task`/`ValueTask` completes; the callee never stores it |
| `IMemoryOwner<T>` | disposed or transferred exactly once; the owner is the type holding the field |
| Fields | `Memory<T>` fields only on the owner; `Span<T>` fields only in a `ref struct` |
| Generic / variadic hot APIs | `where T : allows ref struct` so span types flow through; `params ReadOnlySpan<T>` (no array allocation) |
| Conversions | first-class span conversions (C# 14); no `.ToArray()` "to be safe" |

```csharp
public interface IFrameDecoder                                          // synchronous: spans
{
    bool TryDecode(ReadOnlySpan<byte> frame, out FeedEvent evt, out int consumed);
}
public interface IFrameSource                                           // asynchronous: memory + owner
{
    ValueTask<int> ReadAsync(Memory<byte> buffer, CancellationToken cancellationToken);
}
```

HARD RULE: a `Span<T>`/`Memory<T>` received as a parameter is never stored beyond the lease in the table;
data that must outlive the call is copied into an owned buffer.

## 3. `stackalloc` guard

```csharp
private const int MaxStackAlloc = 1024;                                  // bytes; one constant per assembly

byte[]? rented = null;
Span<byte> buffer = byteCount <= MaxStackAlloc
    ? stackalloc byte[MaxStackAlloc]                                     // constant size: fixed frame
    : (rented = ArrayPool<byte>.Shared.Rent(byteCount));
buffer = buffer[..byteCount];
try { Encode(buffer); }
finally { if (rented is not null) { ArrayPool<byte>.Shared.Return(rented); } }
```

| Rule | Value |
|---|---|
| Form | only as `Span<T>`/`ReadOnlySpan<T>`; the `unsafe` pointer form is forbidden |
| Placement | never inside a loop or a recursive method — the frame grows until the method returns |
| Content | undefined until written: `Clear()` or write every element before reading |
| Element type | unmanaged only (`byte`, `char`, `long`, `readonly record struct` of unmanaged fields) |
| `[SkipLocalsInit]` | allowed on a hot-path method that clears or fully writes every `stackalloc` (needs `AllowUnsafeBlocks`) |

## 4. Pools

| Pool | Use for | Rules |
|---|---|---|
| `ArrayPool<T>.Shared` | transient arrays, 16 to 2^30 elements | `Rent(n)` returns ≥ n: slice; `Return` in `finally`; `clearArray: true` for secrets/references |
| `ArrayPool<T>.Create(maxLen, perBucket)` | one hot subsystem with fixed sizes | private `static readonly` field; sized from the measured burst |
| `MemoryPool<T>.Shared` | buffers crossing an `await` | `IMemoryOwner<T>` disposed exactly once |
| `Microsoft.Extensions.ObjectPool` | objects with measured expensive init (encoders, `StringBuilder`) | `IResettable`; `MaximumRetained` set explicitly |
| Owner-local free list | per-entity state records reused across events | single-writer stage only |

- `ArrayPool<T>.Shared` caches per thread in front of per-core stacks and trims on gen2: rent and return on
  the same stage thread. A pool bounds retained objects, not created ones — it is no limiter or semaphore.

HARD RULE: every `Rent(` has exactly one `Return(` in a `finally` (or a `using` over an `IMemoryOwner<T>`);
a pooled buffer never escapes its lease.

## 5. Struct design

| Kind | Declaration | Size and passing |
|---|---|---|
| Event, tick, command payload | `readonly record struct` | ≤ 16 B by value; larger by `in`; > 128 B split or pool (kit heuristic) |
| Identifier | `readonly record struct` over `int`/`long`/`Guid` | `SymbolId(int)`, `OrderId(long)` |
| Money, quantity | `readonly record struct` wrapping `decimal` | 16 B; by `in` inside loops |
| Cross-thread counter or cursor | `[StructLayout(LayoutKind.Explicit, Size = 128)]` | one per cache line; 128 B covers ARM64 and x64 |
| Entity with identity | `sealed class`, reused for its lifetime | never copied per event |
| Handler, rule, evaluator | `sealed class` singleton | no per-event state |

- `readonly` on every struct not mutated in place: a mutable struct passed as an `in` argument, held in a
  `readonly` field, returned by a property or boxed to an interface is copied silently on every use.
- Struct dispatch goes through a generic constraint (`where TRule : struct, IRule`), never through `object`
  or a non-generic interface; a type that cannot follow this is a class.
- Inline fixed-capacity storage uses `[InlineArray(N)]`, never `fixed` buffers or `unsafe`; padded-counter
  discipline: [standards/concurrency-and-channels.md](standards/concurrency-and-channels.md).

## 6. Large object heap

| Rule | Value |
|---|---|
| Threshold | objects ≥ 85,000 B live on the LOH; collected with gen2 only, swept not compacted |
| Collections | `List<T>`/`Dictionary<,>` created with `capacity`; growth doubles and lands on the LOH |
| Payloads | messages ≥ 85,000 B are chunked or streamed; one `byte[]` per message hits the LOH |
| Knobs | `System.GC.LOHThreshold`, `GCConserveMemory`: [standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md) |

HARD RULE: an array ≥ 85,000 B allocated more than once per process lifetime is a defect: pool it or
pre-allocate it.

## 7. Text: UTF-8 parsing and strings

| Rule | Value |
|---|---|
| Wire numbers in | `IUtf8SpanParsable<T>.TryParse(bytes, CultureInfo.InvariantCulture, out v)` on `decimal`, `long`, `int`, `Guid`; only fields that must become a `string` are decoded |
| Wire numbers out | `IUtf8SpanFormattable.TryFormat(Span<byte>, out written, format, InvariantCulture)` |
| Identifiers | interned once at ingress into `SymbolId`/`AccountId`; compare integers, not strings |
| Building strings | `string.Create(length, state, static (span, s) => ...)` or `TryFormat` into a stack buffer |
| Comparison, culture | `StringComparison.Ordinal`, `MemoryExtensions.SequenceEqual` for spans; invariant culture on every wire, `InvariantGlobalization=true` in the host |
| Interpolation | `$"..."` only in cold code; log sites use `[LoggerMessage]` templates |

HARD RULE: a `decimal`/`long` on the wire is parsed from UTF-8 bytes directly; `GetString` + `Parse` per
event fails review.

## 8. Lookups

| Need | Structure | Rule |
|---|---|---|
| Search a byte/char set | `static readonly SearchValues<byte>` via `SearchValues.Create` | CA1870: never created per call |
| Boot-time table | `FrozenDictionary<K,V>` / `FrozenSet<T>` via `ToFrozenDictionary()` | built once at boot; never per event |
| String-keyed hot lookup | `Dictionary<string,T>.GetAlternateLookup<ReadOnlySpan<char>>()` | look up by span; no substring |
| Struct-valued update | `CollectionsMarshal.GetValueRefOrAddDefault(dict, key, out _)` | update in place; no get + set copy |
| Per-key channel or state | `ConcurrentDictionary<K,V>.GetOrAdd(key, static k => ...)` | single writer; `static` factory |

## 9. Zero-allocation gate

- A zero-allocation claim is proven by the `[MemoryDiagnoser]` gate (`Allocated = 0 B` at steady state) of
  [quality/benchmarking.md](quality/benchmarking.md) §1, never by the JIT's escape analysis; in production
  the warm engine's allocation rate is watched through `dotnet.gc.heap.total_allocated`
  ([standards/latency-measurement.md](standards/latency-measurement.md)).

## Anti-patterns

- `new byte[`, `new char[`, `new List<`, `new Dictionary<` in `.HotPath` — pool or pre-size.
- `.ToArray()` / `.ToList()` / `.ToString()` per event — spans and `TryFormat`.
- `stackalloc` inside `for`/`while`, or without the `MaxStackAlloc` guard — the §3 pattern.
- `.Rent(` without `Return(` in `finally`; `Return(` twice or of an array not rented; use after `Return(`.
- `Memory<T>` stored in a field of a non-owner; `Span<T>` captured by a lambda — copy or own.
- `Encoding.UTF8.GetString(` followed by `decimal.Parse(` per event — `IUtf8SpanParsable`.
- `SearchValues.Create(` or `ToFrozenDictionary(` inside a per-event method — `static readonly`; boot.
- `string.Format(`, `$"`, `+ "`, `string.Join(` in `.HotPath` — `TryFormat`; `[LoggerMessage]`.
- `params object[]`; `(object)` cast of a struct; `IEnumerable<T>` walked per event — generics, arrays.
- Mutable struct as `in` parameter, `readonly` field or property result — defensive copies.
- `new MemoryStream()` / `new StringBuilder()` per event — pool after a benchmark, or move off the hot path.
- `GC.Collect(`, `GC.AddMemoryPressure(` in engine code — GC decisions live in gc-and-runtime-config.

## Sources

- Memory<T> and Span<T> usage guidelines — https://learn.microsoft.com/en-us/dotnet/standard/memory-and-spans/memory-t-usage-guidelines
- ArrayPool<T> — https://learn.microsoft.com/en-us/dotnet/api/system.buffers.arraypool-1
- Sitnik, Pooling large arrays with ArrayPool — https://adamsitnik.com/Array-Pool/
- Object reuse with ObjectPool — https://learn.microsoft.com/en-us/aspnet/core/performance/objectpool
- stackalloc expression — https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/operators/stackalloc
- Large object heap — https://learn.microsoft.com/en-us/dotnet/standard/garbage-collection/large-object-heap
- String.Create — https://learn.microsoft.com/en-us/dotnet/api/system.string.create · IUtf8SpanParsable<TSelf> — https://learn.microsoft.com/en-us/dotnet/api/system.iutf8spanparsable-1
- SearchValues — https://learn.microsoft.com/en-us/dotnet/api/system.buffers.searchvalues · FrozenDictionary — https://learn.microsoft.com/en-us/dotnet/api/system.collections.frozen.frozendictionary
- What's new in .NET 9 libraries (alternate lookup) — https://learn.microsoft.com/en-us/dotnet/core/whats-new/dotnet-9/libraries
- System.IO.Pipelines — https://learn.microsoft.com/en-us/dotnet/standard/io/pipelines
- Toub, Performance Improvements in .NET 10 — https://devblogs.microsoft.com/dotnet/performance-improvements-in-net-10/
- BenchmarkDotNet diagnosers — https://benchmarkdotnet.org/articles/configs/diagnosers.html
- What's new in C# 13 (`params ReadOnlySpan<T>`, `allows ref struct`) — https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/csharp-13 · C# 14 (span conversions) — https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/csharp-14

See also: [architecture/hot-path.md](architecture/hot-path.md) ·
[standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md) ·
[standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) ·
[standards/coding-style.md](standards/coding-style.md) · [quality/benchmarking.md](quality/benchmarking.md)
