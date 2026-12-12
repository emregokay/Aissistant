# Error handling

Governs how expected outcomes and unexpected faults are represented (`Result` versus exceptions), coded,
caught, rethrown and handed to a process boundary. It is NOT the HTTP `ProblemDetails` wire shape, the
gRPC status contract or the log-level table — those belong to the boundary and logging docs linked in §6.

## 1. Two categories

| Category | Mechanism | Test |
|---|---|---|
| Expected outcome | `Result`/`Result<T>` + semantic code | a correct caller with valid input can receive it |
| Unexpected fault | exception | only a bug, corrupted state or infrastructure failure produces it |

- Outcomes: a reject by a downstream system (venue, payment provider, policy engine), not found, a limit
  hit, "already running", a session that is down, invalid external input (`*_INVALID`). Faults: a null
  invariant, a parse failure on a trusted contract, a connection lost inside a call, an internal invariant
  violated (`ArgumentException`, `InvalidOperationException`).
- Exceptions never unwind normal control flow: no `throw` to signal "not found", no `catch` to implement
  "if exists".

HARD RULE: expected business outcomes are returned as `Result`/`Result<T>`; exceptions are reserved for
programming and infrastructure faults. A `throw` for a business reject is a defect.

## 2. `Result` and `Result<T>`

```csharp
namespace {{ROOT_NAMESPACE}}.Domain.Results;   // src/{{ROOT_NAMESPACE}}.Domain/Results/Result.cs

// Signatures only; bodies: examples/result-and-options.md. The non-generic Result has IsSuccess,
// IsFailure, Code, Reason, Success() (cached, no allocation) and Failure(code, reason).
public sealed record Result<T> where T : notnull
{
    public bool IsSuccess { get; }
    public bool IsFailure => !IsSuccess;   // [MemberNotNullWhen]: Code and Reason non-null on failure
    public T Value { get; }                // throws on a failure
    public string? Code { get; }           // PREFIX_SNAKE_CASE; null when IsSuccess
    public string? Reason { get; }         // human-readable; no secrets, no personal data
    public static Result<T> Success(T value);
    public static Result<T> Failure(string code, string reason);
    public static Result<T> Failure(Result failed);            // propagation: same code and reason
    public bool TryGetValue([NotNullWhen(true)] out T? value);
    public Result ToResult();
}
```

| Member | Rule |
|---|---|
| `Value` | read only after `IsSuccess`/`TryGetValue`; reading a failure's value throws |
| `Code` | non-null on failure; always a `const` from the catalog (§3), never assembled at runtime |
| `Reason` | text for operators and API `detail`; never parsed by code; no secrets, no personal data |
| Propagation | `Result<TOut>.Failure(inner.ToResult())` (a plain `Result`: `Failure(inner)`); code unchanged, no `!` |
| Type | ONE `Result` family per solution, in the Domain project; no `(bool ok, string error)` tuples |

HARD RULE: `Value` is never read without a preceding `IsSuccess` check or `TryGetValue`.

## 3. Semantic code catalog

| Rule | Value |
|---|---|
| Format | value `PREFIX_SNAKE_CASE` (ASCII upper); prefix = owning subsystem, 2–10 letters |
| Home | `public const string` members of a `static class Codes`, one class per Domain subsystem folder |
| Docs | each member carries an XML `<summary>` stating when the code is returned |
| Stability | never renamed or reused; a retired code stays `[Obsolete]` for one release, then is deleted |
| Data | no runtime data (`ACCOUNT_NOT_FOUND`, never `ACCOUNT_42_NOT_FOUND`); specifics go in `Reason` |
| Mapping | every new code and its boundary mapping (§6) land in the same PR |

- Example member: `public const string OmsInvalidTransition = "OMS_INVALID_TRANSITION";`
- `grep -rn "= \"[A-Z][A-Z0-9_]*\"" --include=Codes.cs` lists the whole catalog.

Standard suffixes (the boundary docs map suffix → status):

| Suffix | Meaning |
|---|---|
| `*_NOT_FOUND` | the referenced entity does not exist for this caller |
| `*_CONFLICT` | state already exists, or the version check failed |
| `*_INVALID` | input shape or value rejected by a rule |
| `*_LIMIT_EXCEEDED` | a configured limit blocked the operation |
| `*_UNAVAILABLE` | a dependency or session is down; the caller may retry later |
| `*_INTERNAL` | an unexpected fault converted to a result at a boundary (§6) |

<!-- IF:dotnet.trading -->
Trading prefixes `RISK_*`, `OMS_*`, `BROKER_*` and their catalogs:
[domain/pre-trade-risk.md](domain/pre-trade-risk.md) ·
[domain/order-lifecycle.md](domain/order-lifecycle.md) ·
[domain/execution-adapters.md](domain/execution-adapters.md).
<!-- /IF -->
<!-- IF:dotnet.profile=service -->
The HTTP edge adds one Host catalog, `Host/Http/Codes.cs` (`REQUEST_INVALID` … `SERVER_INTERNAL`),
under these rules; codes and statuses:
[standards/endpoints-and-validation.md](standards/endpoints-and-validation.md).
<!-- /IF -->

## 4. Library decision

| Option | Version (2026-09) | Choose when | Verdict |
|---|---|---|---|
| Custom `Result` (§2) | — | codes owned by the repo; zero dependencies; AOT-safe | default |
| ErrorOr | 2.1.1 (2026-05) | `Error.Type` → HTTP mapping wanted out of the box | allowed alternative |
| FluentResults | 4.0.0 (2025-06) | several reasons per failure must be aggregated | allowed with an ADR |
| OneOf | 3.0.271 (2024-05) | true discriminated unions, not error signalling | not for errors |
| LanguageExt | 4.4.9 (2024-06) | FP-committed codebase | not adopted |

- Exactly one result type per solution, recorded in an ADR
  ([development/documentation.md](development/documentation.md)); mixing two is a defect. Language-level
  unions arrive with C# 15 and stay unused while
  [standards/platform-baseline.md](standards/platform-baseline.md) §4 forbids C# 15.

## 5. Exception hygiene

| Situation | Rule |
|---|---|
| Catch scope | `catch (Exception)` only at the boundaries listed below the table |
| Inner layers | catch only the specific type the layer can handle (`HttpRequestException`) |
| Filters | `catch (X ex) when (condition)` instead of catch-test-rethrow |
| Rethrow | `throw;` (CA2200); wrap as `throw new AppException("context", ex)` to add context |
| Cross-context | `ExceptionDispatchInfo.Capture(ex).Throw()` to rethrow later or on another thread |
| Swallow | `catch { }` and `catch (Exception) { return null; }` are forbidden |
| Logging | logged ONCE at the catch site, as the `ILogger` exception argument, not in the template |
| Cancellation | `OperationCanceledException` on a cancelled token passes through; never an `Error` log |
| Guards | `ArgumentNullException.ThrowIfNull`, `ArgumentOutOfRangeException.ThrowIfNegative` and kin |
| Custom types | `sealed`, suffix `Exception`, one per invariant class; never one per code |
| Adapter faults | converted inside the adapter to `Result.Failure(Codes.<Prefix>Unavailable, …)` |
| Corruption | `Environment.FailFast(message, ex)`; owner: hosting-and-lifecycle.md |

- `catch (Exception)` boundaries: the hosted-service loop, `IExceptionHandler`, the gRPC exception
  interceptor, a message consumer's handler, `Program.cs`.
- No transport or driver exception type (`SocketException`, `NpgsqlException`, `RpcException`) crosses
  from Infrastructure into Application; the adapter converts it and publishes its health state.

HARD RULE: `catch (Exception)` only at the boundaries listed above; `catch { }` is forbidden everywhere.

HARD RULE: rethrow with `throw;`, never `throw ex;` (CA2200).

## 6. Boundary mapping

| Boundary | `Result` failure | Unexpected exception |
|---|---|---|
| HTTP endpoint | `ProblemDetails` + `code` extension; status by §3 suffix | 500, masked detail, trace id |
| gRPC | response fields `accepted=false` + `reject_code`; never `RpcException` | `INTERNAL`, masked |
| Hosted loop | `Warning` + `Code`, counted, continue | `Error`, degrade health, back off, continue |
| Message consumer | ack + outcome event | nack / dead-letter after the retry budget |
| State machine | invalid transition = `Result` failure that is LOGGED, never discarded | — |

- At every boundary an unexpected exception is logged ONCE with the correlation id
  ([standards/logging.md](standards/logging.md)); the caller gets a generic message plus that id.
- A `Result` failure is logged at `Warning` at most once per operation, at the boundary, with `Code` as a
  structured property; inner layers return it, they do not log it.

HARD RULE: an exception converted to a result at a boundary uses a `*_INTERNAL` code and never copies
`ex.Message` into `Reason`; stack traces never leave the process.

<!-- IF:dotnet.profile=service -->
HTTP status per suffix and the `ProblemDetails` shape:
[standards/endpoints-and-validation.md](standards/endpoints-and-validation.md).
<!-- /IF -->
<!-- IF:dotnet.grpc -->
gRPC status contract and the exception interceptor: [standards/grpc.md](standards/grpc.md).
<!-- /IF -->
<!-- IF:dotnet.profile=engine -->
Transition results and per-subsystem catalogs:
[standards/state-machines-and-results.md](standards/state-machines-and-results.md).
<!-- /IF -->
Loop boundary and `FailFast` thresholds:
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md).

## Anti-patterns

- `throw new` for a reject, not-found or limit — `return Result.Failure(Codes.X, reason)`.
- `catch (Exception)` in Domain or Application — catch the specific type or let it propagate.
- `catch { }`, `catch (Exception) { return ` — log once and rethrow, or convert at a boundary.
- `throw ex;` — `throw;`.
- `.Value` without a preceding `IsSuccess` / `TryGetValue` — check first.
- `Failure(inner.Code!, inner.Reason!)` — `Result<TOut>.Failure(inner.ToResult())`.
- `Failure("` with an inline literal, or `Failure($"` — a `Codes.<Member>` constant; data in `Reason`.
- `new RpcException(` for a business reject — response field `accepted=false`.
- `ex.Message` in an HTTP or gRPC response body — masked message plus trace id.
- `catch (OperationCanceledException)` that logs `Error` — cancellation is a clean exit (§5).

## Sources

- Milan Jovanović, Functional error handling with the Result pattern —
  https://www.milanjovanovic.tech/blog/functional-error-handling-in-dotnet-with-the-result-pattern
- ErrorOr — https://github.com/amantinband/error-or
- FluentResults — https://github.com/altmann/FluentResults
- OneOf — https://github.com/mcintyre321/OneOf
- language-ext — https://github.com/louthy/language-ext
- ASP.NET Core error handling — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/error-handling
- RFC 9457 Problem Details — https://www.rfc-editor.org/rfc/rfc9457.html
- Environment.FailFast — https://learn.microsoft.com/en-us/dotnet/api/system.environment.failfast
- Code analysis (CA2200) — https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/overview

See also: [examples/result-and-options.md](examples/result-and-options.md) ·
[standards/async-discipline.md](standards/async-discipline.md) ·
[standards/logging.md](standards/logging.md) ·
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[standards/resilience.md](standards/resilience.md) ·
[development/documentation.md](development/documentation.md)
