# Coding style (C# {{CSHARP_VERSION}})

Naming, file layout, type and method design, documentation comments, and the two domain types every
project shares (money, time). Enforcement machinery (`.editorconfig` severities, analyzer packages,
banned APIs) is owned by [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md);
async signatures by [standards/async-discipline.md](standards/async-discipline.md); `Result` versus
exceptions by [standards/error-handling.md](standards/error-handling.md).

## 1. Naming

| Element | Form | Example |
|---|---|---|
| Namespace, type, method, property, event, constant, enum member | `PascalCase` | `OrderRouter` |
| Interface | `I` + PascalCase | `IExecutionPort` |
| Generic type parameter | `T` + PascalCase | `TEvent` |
| Parameter, local | `camelCase` | `clientOrderId` |
| Private or internal instance field | `_camelCase` | `_ticks` |
| Private static field | `s_camelCase` | `s_defaultOptions` |
| Thread-static field | `t_camelCase` | `t_scratch` |
| Method returning `Task` / `ValueTask` | `Async` suffix | `SubmitAsync` |
| Acronym | 2 letters upper, longer Pascal | `IO`, `Http`, `Id` |
| File | exactly the type name | `OrderRouter.cs` |
| Test method | `Method_State_Expected` | `Submit_KillSwitchActive_Rejects` |

- Names state intent; type or scope prefixes (`strName`, `m_count`, `bIsOpen`) are forbidden.
- Every name is English ASCII — identifiers, files, folders, routes, config keys, DB names, enum
  members; only user-facing text (resources, content) is localized.
- Public identifiers contain no underscore. `.editorconfig` `dotnet_naming_rule.*` blocks encode this table
  with `severity = warning` (IDE1006); IDE rule severities live only in `.editorconfig` (analyzers doc §2).
- One public type per file; file and folder placement:
  [architecture/project-structure.md](architecture/project-structure.md).

## 2. File layout

| Rule | Value |
|---|---|
| Namespace | file-scoped `namespace {{ROOT_NAMESPACE}}.Domain;` — one per file |
| `using` | outside the namespace; `System.*` first, sorted; `global using` only in `GlobalUsings.cs` |
| Braces / indent | Allman braces; 4 spaces; braces on every `if`/`else`/loop body |
| Line length | ≤ 120 columns (`max_line_length = 120` in `.editorconfig`) |
| Statements | one per line; one declaration per line; at most one consecutive blank line |
| Member order | constants → fields → constructors → properties → public methods → private methods |
| Type names | language keywords (`int`, `string`, `object`), never `Int32`, `String`, `Object` |
| Regions | `#region` forbidden — a file that needs folding needs splitting |

HARD RULE: file-scoped namespaces only (`csharp_style_namespace_declarations = file_scoped:warning`);
a block-scoped `namespace X {` fails the build.

## 3. Type design

| Kind of thing | Declaration | Notes |
|---|---|---|
| Service, handler, adapter, rule | `sealed class` | `internal` by default; DI via primary ctor |
| DTO, command, query, event, options | `sealed record` | immutable; `required` members, no ctor guards |
| Value object ≤ 16 bytes | `readonly record struct` | `Price`, `Quantity`, `AccountId`; value equality |
| Entity with identity and invariants | `sealed class` | state changes through methods; no public setters |
| Enumeration | `enum` with explicit values from 0 | own file or `<Subsystem>Enums.cs` (project-structure §4); never renumber |
| Port | `interface`, `I` prefix, role suffix | `IRiskRule`, `IExecutionPort` |

HARD RULE: classes are `sealed` unless a subtype exists in the same PR; `CA1852` (seal internal types)
is a warning and `public` classes get the same review check.

- `abstract` classes exist only with ≥ 2 concrete subtypes in the repo; otherwise an interface plus a
  `static` helper class.
- Static mutable state (`static` non-readonly fields, static caches) is forbidden; shared state is a `sealed`
  singleton registered in DI ([standards/dependency-injection.md](standards/dependency-injection.md)).
- Nullable reference types are enabled in every project; `#nullable disable` is forbidden in source; the
  null-forgiving `!` carries `// why:` on the same line.
<!-- IF:dotnet.data=efcore -->
- EF Core entities are `class`, never `record`: value equality and `with` copies break change tracking.
<!-- /IF -->
<!-- IF:dotnet.profile=engine -->
- Event and tick payloads are `readonly record struct`, passed by `in` above 16 bytes; sizing, pooling and
  string rules for per-event code: [standards/memory-and-allocation.md](standards/memory-and-allocation.md).
<!-- /IF -->

### Primary constructors

| Situation | Verdict |
|---|---|
| `sealed class` capturing injected dependencies | allowed; parameters `camelCase`, used directly |
| `record` / `record struct` | allowed (positional properties) |
| Non-sealed class | forbidden — captured parameters are hidden mutable state for subtypes |
| A parameter needs validation or transformation | forbidden — explicit constructor with guard clauses |

- Never assign a primary-constructor parameter to a field and keep using the parameter (double storage);
  never pass a parameter to `base(...)` and also use it in the body.
- `.editorconfig`: `csharp_style_prefer_primary_constructors = true:silent` — the IDE offers the
  conversion; neither form is flagged.

### Collections and `var`

| Rule | Value |
|---|---|
| Initialization | collection expressions `[]`, `[a, b]`, `[.. left, .. right]` (IDE0300–IDE0305 warning) |
| Empty collection | `[]`; `Array.Empty<T>()` and `new List<T>()` as initializers are forbidden |
| `var` | when the type is apparent from the right-hand side (`new T()`, cast, literal) |
| Explicit type | after a method call, in `foreach`, for numeric literals whose width matters |
| `.editorconfig` | `csharp_style_var_when_type_is_apparent = true:warning` |
| | `csharp_style_var_for_built_in_types = false:warning`, `csharp_style_var_elsewhere = false:suggestion` |
| Return types | public: abstractions (`IReadOnlyList<T>`); private: concrete types (`CA1859`) |

## 4. Method design

| Guide | Threshold | Enforcement |
|---|---|---|
| Method length | > 40 lines = split candidate; 80 lines = cap | Sonar S138 `max = 80` when enabled; review |
| Cognitive complexity | ≤ 15 | Sonar S3776 `threshold = 15` when enabled; review |
| Parameters | ≤ 7; ≥ 4 related parameters become a `record` | Sonar S107 `max = 7` when enabled |
| Nesting | ≤ 3 levels; guard clauses first, early `return` | review |
| Expression-bodied members | single expression only | `csharp_style_expression_bodied_*` |

- A method does one thing at one level of abstraction; a name containing `And` names two methods.
- Guard clauses return early — `return Result.Failure(Codes.AccountLimitExceeded, reason);` — never an
  `if` pyramid; the `Result` contract is in [standards/error-handling.md](standards/error-handling.md).
- Strings: interpolation and raw string literals (`"""`) in cold code; `StringBuilder` in loops; log
  calls use message templates, never interpolation ([standards/logging.md](standards/logging.md)).
- `CancellationToken` position, `Async` suffix and `async void`:
  [standards/async-discipline.md](standards/async-discipline.md).

## 5. Money and time

| Concept | Type | Rule |
|---|---|---|
| Money, price, quantity, rate | `decimal` | `float`/`double` on a monetary member fails review |
| Instant | `DateTimeOffset` in UTC | `DateTime` is forbidden on domain, event and DTO members |
| Wall clock | injected `TimeProvider` | `DateTime.Now/UtcNow`, `DateTimeOffset.Now/UtcNow` are banned |
| Duration, latency | `TimeSpan`; `GetTimestamp()` + `GetElapsedTime()` | never subtract two instants |
| Calendar date, time of day | `DateOnly` / `TimeOnly` | never a midnight `DateTime` |

HARD RULE: money is `decimal` — a fixed-point `long` needs a benchmark proving `decimal` is the bottleneck
plus an ADR — and the wall clock is read only through `TimeProvider`.

Wire encodings (JSON §2, protobuf §4): [standards/serialization.md](standards/serialization.md).
<!-- IF:dotnet.profile=engine -->
Fixed-point `long` opt-in and rounding modes: [standards/time-and-money.md](standards/time-and-money.md).
<!-- /IF -->

## 6. Comments and documentation

- XML doc comments (`<summary>`, `<param>`, `<returns>`, `<exception>`) on every public type and member
  of a shipped project and on every port interface regardless of visibility — ports are contracts.
  Doc-file generation and CS1591 scope: [development/documentation.md](development/documentation.md).
- Comments explain why, not what; a comment that restates the code is deleted in review.
- `// TODO(#123): ...` carries an issue number; `// HACK` and `// FIXME` are forbidden — open the issue.
- Suppressions carry `// why: ...`; policy in
  [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md).

## Anti-patterns

- `namespace X {` — file-scoped namespace.
- `public class Foo` with no subtype in the repo — `sealed`.
- `Int32`, `String`, `Boolean` in code — `int`, `string`, `bool`.
- `new List<int> { 1, 2 }`, `Array.Empty<T>()` in an initializer — `[1, 2]`, `[]`.
- `var total = Compute();` — explicit type after a method call.
- `public string Name { get; set; }` on an event or DTO — `sealed record` with `init`/`required`.
- `double Price`, `float Quantity` — `decimal`.
- `DateTime.Now`, `DateTimeOffset.UtcNow`, `DateTime CreatedAt` — `TimeProvider`, `DateTimeOffset`.
- `#nullable disable`; `value!` without `// why:`.
- `#region`, `m_count`, `strName`, `_PascalField`.
- `static Dictionary<string, X> Cache = new();` — `sealed` singleton via DI.
- `class H(ILogger log) { private readonly ILogger _log = log; ... log.Log(...) }` — double storage.

## Sources

- C# coding conventions —
  https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/coding-style/coding-conventions
- dotnet/runtime coding style —
  https://github.com/dotnet/runtime/blob/main/docs/coding-guidelines/coding-style.md
- Framework Design Guidelines, capitalization —
  https://learn.microsoft.com/en-us/dotnet/standard/design-guidelines/capitalization-conventions
- Framework Design Guidelines, naming —
  https://learn.microsoft.com/en-us/dotnet/standard/design-guidelines/naming-guidelines
- Naming rules (.editorconfig) —
  https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/style-rules/naming-rules
- CA1852 seal internal types —
  https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/quality-rules/ca1852
- Primary constructors tutorial —
  https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/tutorials/primary-constructors
- Records — https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/types/records
- Nullable reference types —
  https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/null-safety/nullable-reference-types
- sonar-dotnet rule sources (S138, S3776, S107 defaults) —
  https://github.com/SonarSource/sonar-dotnet/tree/master/analyzers/src

See also: [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) ·
[standards/platform-baseline.md](standards/platform-baseline.md) ·
[standards/async-discipline.md](standards/async-discipline.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[architecture/project-structure.md](architecture/project-structure.md) ·
[development/documentation.md](development/documentation.md)
