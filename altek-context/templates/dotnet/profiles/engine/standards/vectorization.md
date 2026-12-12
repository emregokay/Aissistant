# Vectorization (SIMD)

Governs explicit SIMD in engine code: when a loop is vectorized, `TensorPrimitives` before hand-written
kernels, the `Vector128`/`Vector256`/`Vector512` kernel shape, determinism across instruction sets and the
fallback test lanes. It is NOT the allocation rulebook
([standards/memory-and-allocation.md](standards/memory-and-allocation.md)), NOT the hot-path contract
([architecture/hot-path.md](architecture/hot-path.md)) and NOT the benchmark gate
([quality/benchmarking.md](quality/benchmarking.md)).

## 1. Decide before writing a kernel

| Situation | Use | Condition |
|---|---|---|
| Arithmetic, reduction or distance over spans of `float`, `double` or integers | `TensorPrimitives` (§2) | first choice |
| Search, compare or count in a span | `IndexOf`, `IndexOfAny`, `SequenceEqual`, `Contains`, `Count`, `SearchValues<T>` | already vectorized by the BCL |
| Operation with no BCL or `TensorPrimitives` equivalent | hand-written `Vector128<T>` kernel (§3) | a profile attributes ≥ 10 % of the stage's CPU time to the loop (kit heuristic) |
| Wider path | `Vector256`/`Vector512` branch beside the `Vector128` one | benchmark on the production ISA (§5) |
| Operation that one ISA alone offers | `Avx2.*`, `AdvSimd.*` behind `IsSupported` (§6) | ADR + cross-platform or scalar `else` branch |
| Money and quantities (`decimal`) | scalar `decimal` | `Vector128<decimal>.IsSupported` is false; fixed-point `long` only per [standards/time-and-money.md](standards/time-and-money.md) |
| Variable-width `System.Numerics.Vector<T>` | not used in engine code | its width follows the host and `DOTNET_MaxVectorTBitWidth` |

HARD RULE: a hand-written kernel exists only where neither `TensorPrimitives` nor a BCL span method covers
the operation, or where a benchmark at the production length shows it beats them.

## 2. `TensorPrimitives`

- Package `System.Numerics.Tensors` on the runtime-aligned `10.0.x` line, pinned with the other runtime
  packages ([build/dependencies-nuget.md](build/dependencies-nuget.md)); the exact patch is unverified.
- Reductions (`Sum`, `Dot`, `Max`, `IndexOfMax`, `CosineSimilarity`) read spans and return a scalar;
  element-wise operations (`Add`, `Multiply`, two-span `Min`/`Max`) write into a caller-owned `destination`
  (pooled or pre-allocated, `destination.Length ≥ x.Length`). A call allocates 0 B. In-place work passes the
  same span as input and destination; partially overlapping spans are forbidden.
- The vector width is picked from the running CPU, so floating-point results can differ in the last bits
  between hosts; §4 states where that is acceptable.

## 3. Kernel shape

```csharp
namespace {{ROOT_NAMESPACE}}.Application.MarketData.HotPath;

public static class TickKernels
{
    [HotPath]
    public static long SumTicks(ReadOnlySpan<long> values)               // integer kernel: any width (§4)
    {
        ref long start = ref MemoryMarshal.GetReference(values);
        nuint length = (nuint)values.Length, i = 0;
        long total = 0;
        if (Vector256.IsHardwareAccelerated && length >= (nuint)Vector256<long>.Count)
        {
            Vector256<long> acc = Vector256<long>.Zero;
            for (; i <= length - (nuint)Vector256<long>.Count; i += (nuint)Vector256<long>.Count)
                acc += Vector256.LoadUnsafe(ref start, i);                  // offset bounded by length
            total = Vector256.Sum(acc);
        }
        // else if (Vector128.IsHardwareAccelerated && ...): the same block with Vector128<long>
        for (; i < length; i++) total += values[(int)i];                   // scalar tail = scalar path
        return total;
    }
}
```

| Rule | Value |
|---|---|
| Guard | `VectorN.IsHardwareAccelerated && length >= VectorN<T>.Count`; generic kernels add `VectorN<T>.IsSupported` |
| Dispatch order | widest first: `Vector512` → `Vector256` → `Vector128` → scalar; a wider branch needs §5 evidence |
| Loads and stores | `VectorN.LoadUnsafe(ref start, i)` / `StoreUnsafe` with `i + Count ≤ length` proven by the loop bound in the same method |
| Forbidden | `unsafe`, `fixed`, pointer overloads, `LoadAligned*`/`StoreAligned*`: managed arrays carry no 16/32/64-byte alignment guarantee |
| Tail | scalar loop over the last `< Count` elements; the overlapping-last-vector trick only for idempotent operations (min, max, search) |
| Integer overflow | vector arithmetic wraps and ignores `checked`: prove the range or widen (`Math.BigMul`, `Int128`) |
| Placement | `static` methods in the subsystem's `.HotPath` namespace; 0 B allocated per call |
| Reference | the scalar path is also the reference implementation of the tests (§5) |

HARD RULE: kernels contain no `unsafe` block, pointer, `fixed` statement or aligned load; every
`LoadUnsafe`/`StoreUnsafe` offset is bounded by the span length inside the same method.

## 4. Determinism across instruction sets

Stages are a pure function of the journal and replay compares emitted actions byte for byte, possibly on
another CPU ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §4). Integer SIMD is exact
in any lane order; floating-point addition is not associative, so lane count and reduction order change the
last bits.

| Kernel output | Paths allowed | Proof (§5) |
|---|---|---|
| Integer or fixed-point `long` | widest-first dispatch, `TensorPrimitives` | equal to the scalar reference on every lane |
| Floating-point read by a stage decision (signal, threshold, order field) | one `Vector128<T>` path, no width check; horizontal sum in index order (`acc.GetElement(0) + acc.GetElement(1)`) | bit-identical on every lane (`BitConverter.DoubleToInt64Bits`) |
| Floating-point for reports, dashboards or research only | widest-first dispatch, `TensorPrimitives` | relative error ≤ 1e-12 (`double`) / 1e-5 (`float`) against the scalar reference (kit heuristic) |

- Accelerated and software-fallback (scalar lane) runs are bit-identical only for IEEE-exact operations
  (+ − × ÷, `Sqrt`, comparisons, `FusedMultiplyAdd`); transcendentals (`Exp`, `Log`, `Sin`, `Cos`, vector or
  scalar `Math.*`) are approximations that differ by implementation and ISA, so no decision kernel calls
  them. Production x64 and Arm64 servers accelerate `Vector128`.
- APIs named `*Native` or `*Estimate` (`MinNative`, `MaxNative`, `ConvertToInt32Native`) are
  platform-specific by contract; `FusedMultiplyAdd` rounds once and is allowed.

HARD RULE: a floating-point value read by a stage decision is computed bit-identically on every CPU: one
`Vector128<T>` path, reductions in index order, no `TensorPrimitives`, no `*Native` or `*Estimate` API and
no transcendental (`Exp`, `Log`, `Sin`, `Cos`, vector or scalar).

## 5. Proof: lanes, tests, benchmarks

| Lane (x64) | Environment | Path taken | Probe expects `SIMD_LANE_BITS` |
|---|---|---|---|
| default | — | widest accelerated (`Vector512` on AVX-512 runners) | the runner's documented width |
| no-512 (AVX-512 runners) | `DOTNET_PreferredVectorBitWidth=256` | `Vector256` | 256 |
| 128 | `DOTNET_EnableAVX2=0` | `Vector128` | 128 |
| scalar | `DOTNET_EnableHWIntrinsic=0` | scalar | 0 |

- Arm64 runners run the default lane (`Vector128` over AdvSimd; wider types are not accelerated) and the
  scalar lane. The runtime reads the variables at start-up, so each lane is its own `dotnet test` run of the
  kernel tests, and a probe test fails when the widest accelerated width differs from `SIMD_LANE_BITS`
  (wiring: [build/ci-pipeline.md](build/ci-pipeline.md)).
- Tests compare each kernel with its scalar reference for every length from 0 to
  `3 × Vector512<T>.Count + 1` (`[MemberData]`) and in a CsCheck property over 1,000 generated spans of up
  to 4,096 elements with a fixed seed ([quality/testing.md](quality/testing.md)).
- One benchmark class per kernel: baseline = the scalar reference; candidates = `TensorPrimitives` (when it
  has the operation) and each width, forced in the same run by jobs setting the lane variables
  (`Job.WithEnvironmentVariables`); `[Params]` = production span lengths; `Allocated = 0 B`.
- A wider path stays only when it beats the next narrower one by more than the gate's 10 % noise band on a
  runner whose BenchmarkDotNet `HardwareIntrinsics` line matches production
  ([quality/benchmarking.md](quality/benchmarking.md) §1, §5).

HARD RULE: every kernel has a scalar path and a test comparing each width it uses with the scalar reference;
CI runs that test on the default, `DOTNET_EnableAVX2=0` and `DOTNET_EnableHWIntrinsic=0` lanes.

## 6. Platform-specific intrinsics

- `System.Runtime.Intrinsics.X86` and `.Arm` classes serve only an operation the cross-platform API lacks;
  an ADR names the operation, both paths and the benchmark.
- Instruction sets the runtime disables by default (AVX10.2: `DOTNET_EnableAVX10v2` defaults to 0) and
  intrinsic classes marked `[Experimental]` are not used — the stance of the preview-API ban in
  [standards/platform-baseline.md](standards/platform-baseline.md) §4.
- `DOTNET_Enable*` and `DOTNET_PreferredVectorBitWidth` are lane and benchmark knobs; a production host
  sets one only with an ADR and a benchmark
  ([standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md)).
<!-- IF:dotnet.aot -->
- NativeAOT fixes the instruction-set target at publish time (`IlcInstructionSet`, unverified): the §5
  lanes and benchmarks also run against the published binary.
<!-- /IF -->

HARD RULE: every platform-specific intrinsic call sits inside its `IsSupported` check with a cross-platform
or scalar `else` branch; an unguarded `Avx2.` or `AdvSimd.` call fails review.

## Anti-patterns

- `Vector<T>` or `Vector<float>.Count` in engine code — use `Vector128<T>`, and add
  ``T:System.Numerics.Vector`1`` to `BannedSymbols.HotPath.txt`
  ([standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) §5).
- `if (Vector256.IsHardwareAccelerated)` with no `Vector128` branch or scalar tail — the full §3 chain.
- `unsafe {`, `fixed (`, `LoadAligned(`, `StoreAligned(`, unguarded `Avx2.` / `AdvSimd.` — §3 and §6.
- `Vector128<decimal>`, or `(double)price` to vectorize money — scalar `decimal` or fixed-point `long`.
- `TensorPrimitives.Sum(`, `Dot(`, `Vector128.Sum(`, `Vector128.Exp(`, `Math.Log(` or `MinNative(` on `double`
  feeding a signal — §4.
- Overlapping last vector in a sum or an in-place update — scalar tail.
- A `for` loop re-implementing `TensorPrimitives.Add` or `Multiply`; `new double[` per call for its
  destination — call the primitive with a caller-owned buffer.
- Kernel tests that run only in the default CI lane — the lanes of §5.

## Sources

- Use SIMD and hardware intrinsics in .NET — https://learn.microsoft.com/en-us/dotnet/standard/simd
- What's new in the .NET 10 runtime (AVX10.2) —
  https://learn.microsoft.com/en-us/dotnet/core/whats-new/dotnet-10/runtime
- S. Toub, Performance Improvements in .NET 10 —
  https://devblogs.microsoft.com/dotnet/performance-improvements-in-net-10/
- dotnet/runtime clrconfigvalues.h (`EnableHWIntrinsic`, `EnableAVX2`, `PreferredVectorBitWidth`) —
  https://github.com/dotnet/runtime/blob/main/src/coreclr/inc/clrconfigvalues.h
- System.Decimal (128-bit software arithmetic) — https://learn.microsoft.com/en-us/dotnet/api/system.decimal
- Aeron Cluster tutorial (deterministic core) — https://github.com/aeron-io/aeron/wiki/Cluster-Tutorial
- BenchmarkDotNet good practices — https://benchmarkdotnet.org/articles/guides/good-practices.html
- CsCheck — https://github.com/AnthonyLloyd/CsCheck

See also: [architecture/hot-path.md](architecture/hot-path.md) ·
[standards/memory-and-allocation.md](standards/memory-and-allocation.md) ·
[standards/time-and-money.md](standards/time-and-money.md) ·
[quality/benchmarking.md](quality/benchmarking.md) · [build/ci-pipeline.md](build/ci-pipeline.md) ·
[architecture/engine-pipeline.md](architecture/engine-pipeline.md)
