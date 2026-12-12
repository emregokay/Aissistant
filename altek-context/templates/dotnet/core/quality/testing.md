# Testing (unit)

The unit-test contract: platform, framework, assertion and mocking libraries, test project props, naming
and shape, the fake clock, the coverage gate and the tests every kind of change must ship with. It is NOT
the home of host-level, database, snapshot, architecture and mutation tests
([quality/testing-integration.md](quality/testing-integration.md)), of benchmarks
([quality/benchmarking.md](quality/benchmarking.md)) or of the CI job order
([build/ci-pipeline.md](build/ci-pipeline.md)).

## 1. Stack

| Concern | Default (pins of 2026-09-28) | Alternative | Forbidden |
|---|---|---|---|
| Platform | Microsoft.Testing.Platform 2.4.1 via `global.json` | — | VSTest: `Microsoft.NET.Test.Sdk` |
| Framework | `xunit.v3` 4.0.1 + `xunit.analyzers` 2.1.0 | TUnit 1.70.1 (AOT, greenfield) | xUnit v2 |
| Assertions | AwesomeAssertions 9.6.0 | Shouldly 4.3.0; TUnit `Assert.That` | FluentAssertions ≥ 8 |
| Mocking | NSubstitute 6.2.0 + NSubstitute.Analyzers.CSharp 1.0.17 | FakeItEasy 9.0.1; TUnit.Mocks | Moq |
| Clock | `FakeTimeProvider` (TimeProvider.Testing 10.10.0) | — | real clock, `Task.Delay` |
| Coverage | Microsoft.Testing.Extensions.CodeCoverage 18.11.2 | coverlet.MTP 10.1.0 | coverlet.collector |
| Test data | Bogus 35.6.5 with a fixed seed; builders | AutoFixture 4.18.1 | production data dumps |
| Properties | CsCheck 4.9.1 (state machines, money arithmetic) | FsCheck 3.4 + `FsCheck.Xunit.v3` | — |

`{{TEST_FRAMEWORK}}` records the framework. AwesomeAssertions keeps the `FluentAssertions` namespace
(Apache-2.0 fork of 7.x); FluentAssertions 7.x is allowed but frozen, 8.x needs a commercial licence; Moq
is excluded for the SponsorLink incident (4.20.0, 2023-08). Coverage flows cobertura → ReportGenerator
5.5.11. Each library choice carries an ADR ([development/documentation.md](development/documentation.md)).

HARD RULE: test projects run on Microsoft.Testing.Platform; `Microsoft.NET.Test.Sdk`, `coverlet.collector`
and a mix of VSTest and MTP projects in one solution are forbidden.

HARD RULE: `Moq` and `FluentAssertions` ≥ 8.0 are forbidden package references.

## 2. Test projects

| Rule | Value |
|---|---|
| Location and name | `tests/{{ROOT_NAMESPACE}}.<Project>.Tests`, one per `src/` project |
| `tests/Directory.Build.props` | imports the parent, then `OutputType=Exe`, the MTP runner, packages, test analyzer files ([examples/directory-build-props.md](examples/directory-build-props.md) §4) |
| MTP runner | `UseMicrosoftTestingPlatformRunner=true`; `TestingPlatformDotnetTestSupport` is legacy |
| Packages | `xunit.v3`, `Microsoft.Testing.Extensions.CodeCoverage`, `AwesomeAssertions`, `NSubstitute` |
| | `NSubstitute.Analyzers.CSharp` (`PrivateAssets="all"`), `Microsoft.Extensions.TimeProvider.Testing` |
| Analyzer relaxations | `build/CodeAnalysis.test.globalconfig` only; `BannedSymbols.txt` and `BannedSymbols.Tests.txt` apply |
| Parallelism | on by default; no static mutable state; shared setup is a class or collection fixture |
| Determinism | fixed seeds, `FakeTimeProvider`, invariant culture; order-dependent tests are defects |

Run: `dotnet test --solution {{SOLUTION_NAME}}.slnx -c Release --no-build --coverage
--coverage-output-format cobertura --report-trx --results-directory artifacts/test-results
--minimum-expected-tests 1`. `dotnet test <path>.dll` and `dotnet test <name>.sln` are VSTest-mode forms.
MTP exit codes: 0 success · 2 failures · 3 aborted or timed out · 8 zero tests · 9 below the minimum ·
14 coverage threshold (preview). CI fails on every non-zero code; 8 and 9 are never suppressed.

## 3. Naming and shape

| Rule | Value |
|---|---|
| Class | `<TypeUnderTest>Tests`, `sealed`, one file per type under test; namespace mirrors `src/` |
| Method | `Method_State_Expected` — `Submit_DuplicateClientId_ReturnsExistingSnapshot` |
| Structure | Arrange / Act / Assert separated by one blank line; no comments naming the phases |
| Control flow | no `if`, `for`, `foreach`, `while`, `switch`, `try` in a test body; cases are a `[Theory]` |
| Assertions | one behaviour per test; several assertions on the one result object are allowed |
| Async | `async Task`/`ValueTask`; `TestContext.Current.CancellationToken` on every await (xUnit1051) |
| Skips | `[Fact(Skip = "…")]` names an issue URL; a skip older than 30 days is fixed or deleted |
| Doubles | `Substitute.For<IPort>()` for ports (interfaces); hand-written `Fake*` for adapters and channels |
| Verification | `Received(1)` for exactly-once, `DidNotReceive()` for idempotency; never mock the SUT |

```csharp
public sealed class OrderServiceTests
{
    private readonly FakeTimeProvider _time = new(new DateTimeOffset(2026, 1, 5, 9, 30, 0, TimeSpan.Zero));
    private readonly IExecutionPort _venue = Substitute.For<IExecutionPort>();

    [Fact]
    public async Task Submit_DuplicateClientId_ReturnsExistingSnapshotWithoutSecondSubmit()
    {
        var ct = TestContext.Current.CancellationToken;
        var sut = new OrderService(_venue, _time);
        var request = new OrderRequestBuilder().WithClientId("c-1").Build();
        await sut.SubmitAsync(request, ct);

        var result = await sut.SubmitAsync(request, ct);

        result.IsSuccess.Should().BeTrue();
        await _venue.Received(1).SubmitAsync(Arg.Any<OrderSubmit>(), Arg.Any<CancellationToken>());
    }
}
```

HARD RULE: a test body has no branch, loop or `try`; a table of cases is a `[Theory]` with `[InlineData]`
or `[MemberData]`.

## 4. Time and asynchrony

| Need | Do | Never |
|---|---|---|
| Wall clock | `FakeTimeProvider` as `TimeProvider`; `Advance()` fires timers and delays | `DateTime.UtcNow` |
| Worker wait | `tcs.Task`, `reader.WaitToReadAsync(ct)`, `reader.Completion` | `Task.Delay`, `Thread.Sleep` |
| Timeouts | `new CancellationTokenSource(ts, fakeTime)` then `Advance` | `Task.WhenAny(t, Task.Delay(` |

`Task.Delay(int)`, `Thread.Sleep` and `DateTime.Now/UtcNow` are build errors in test projects through
`BannedSymbols.txt` and `BannedSymbols.Tests.txt`
([standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) §5).

HARD RULE: no test waits on the real clock; time is `FakeTimeProvider` and synchronisation is a completion
primitive (`TaskCompletionSource`, channel completion, `WaitToReadAsync`).

## 5. Coverage gate

| Scope | Line | Branch |
|---|---|---|
| Repository (all `src/` assemblies), and `{{ROOT_NAMESPACE}}.Domain`, `.Application` each on its own | ≥ 80 % | ≥ 70 % |
<!-- IF:dotnet.trading -->
| Order path: state machine, risk chain, execution ports | ≥ 90 % | ≥ 80 % |
<!-- /IF -->

- ReportGenerator merges `artifacts/test-results/**/*.cobertura.xml` with
  `-reporttypes:Html;MarkdownSummaryGithub;Cobertura`; the CI step compares the summary to the table
  (MTP's native threshold, exit code 14, replaces the script when it leaves preview).
- `[ExcludeFromCodeCoverage]` is allowed on generated code, `Program.cs`, migrations and `DependencyInjection`
  classes only, each with a `// why:` comment. A PR never lowers a row; a new `src/` project joins the gate
  in the PR that creates it.

HARD RULE: coverage below the table fails CI.

## 6. Mandatory tests per change

| Change | Tests that merge with it |
|---|---|
| New options type | a valid sample binds; each `[Required]` member removed fails naming the member |
| New `Result` code | at least one test produces the code through the public API |
| New state transition | the valid transition and the invalid one returning `*_INVALID_TRANSITION` |
| New chain rule (risk, policy) | limits are inclusive: accept exactly at the limit; reject one increment above with the exact code; chain position |
| Idempotent operation | second call returns the first outcome; the port `DidNotReceive()` a second call |
| Channel-fed stage | declared full mode: `DropOldest` drops the oldest, `Wait` blocks, nothing is lost |
| Adapter (real or paper twin) | ack/fill mapping; each failure → its semantic code; a `Fake*` for callers |
| Bug fix | a failing test first; the issue id appears in the test name or a comment |
<!-- IF:dotnet.profile=engine -->
| State machine change | `Check.SampleModelBased` on the transition table; 1 000 runs per PR, 10 000 nightly |
<!-- /IF -->

Owners of the rules under test:
[standards/configuration-and-options.md](standards/configuration-and-options.md) ·
[standards/error-handling.md](standards/error-handling.md)
<!-- IF:dotnet.profile=engine -->
· [standards/state-machines-and-results.md](standards/state-machines-and-results.md) ·
[standards/concurrency-and-channels.md](standards/concurrency-and-channels.md)
<!-- /IF -->
<!-- IF:dotnet.trading -->
· [domain/order-lifecycle.md](domain/order-lifecycle.md) ·
[domain/pre-trade-risk.md](domain/pre-trade-risk.md) ·
[domain/execution-adapters.md](domain/execution-adapters.md)
<!-- /IF -->

HARD RULE: a change to an options type, a `Result` code, a state transition, a chain rule or an idempotent
operation merges only with the tests in the table.

## Anti-patterns

- `Include="Microsoft.NET.Test.Sdk"`, `Include="coverlet.collector"`, `Include="Moq"`,
  `Include="FluentAssertions" Version="8` — the forbidden column of §1.
- `public async void` in a test class; `[Fact]` on a method returning `void` that awaits.
- `Task.Delay(`, `Thread.Sleep(`, `DateTime.UtcNow`, `Stopwatch.StartNew()` in a test — fake clock and TCS.
- `if (`, `foreach (`, `try {` inside a test body; `Assert.True(true)`; a test without an assertion.
- `Substitute.For<OrderService>()` (mocking the SUT); `Random.Shared` or `new Faker()` without `UseSeed(`.
- `[Fact(Skip = "flaky")]` without an issue URL; `[Collection]` used to serialise tests sharing statics.
- `#pragma warning disable xUnit1051`; `.ConfigureAwait(false)` in a test (xUnit1030).
- `dotnet test path/to/Tests.dll` in a workflow; `TestingPlatformDotnetTestSupport` in a csproj.

## Sources

- xUnit.net v3: what's new — https://xunit.net/docs/getting-started/v3/whats-new · migration —
  https://xunit.net/docs/getting-started/v3/migration · 4.0.0 notes — https://xunit.net/releases/v3/4.0.0
- xUnit.net v3 on MTP — https://xunit.net/docs/getting-started/v3/microsoft-testing-platform
- Microsoft.Testing.Platform overview —
  https://learn.microsoft.com/en-us/dotnet/core/testing/microsoft-testing-platform-intro
- `dotnet test` (MTP mode) — https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-test-mtp
- MTP exit codes —
  https://learn.microsoft.com/en-us/dotnet/core/testing/microsoft-testing-platform-troubleshooting
- MTP code coverage —
  https://learn.microsoft.com/en-us/dotnet/core/testing/microsoft-testing-platform-code-coverage
- TUnit — https://github.com/thomhurst/TUnit · CsCheck — https://github.com/AnthonyLloyd/CsCheck
- AwesomeAssertions — https://github.com/AwesomeAssertions/AwesomeAssertions · Shouldly —
  https://github.com/shouldly/shouldly · Xceed licensing —
  https://xceed.com/products/unit-testing/fluent-assertions/
- Moq SponsorLink issue #1372 — https://github.com/devlooped/moq/issues/1372
- NSubstitute — https://nsubstitute.github.io/help/getting-started/
- Bogus — https://github.com/bchavez/Bogus · ReportGenerator —
  https://github.com/danielpalme/ReportGenerator
- TimeProvider overview — https://learn.microsoft.com/en-us/dotnet/standard/datetime/timeprovider-overview
- D. Fowler, Async guidance —
  https://github.com/davidfowl/AspNetCoreDiagnosticScenarios/blob/master/AsyncGuidance.md

See also: [quality/testing-integration.md](quality/testing-integration.md) ·
[quality/benchmarking.md](quality/benchmarking.md) · [build/ci-pipeline.md](build/ci-pipeline.md) ·
[standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) ·
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[development/feature-checklist.md](development/feature-checklist.md)
