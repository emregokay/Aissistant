# Feature checklist (definition of done)

The ordered checkboxes for one change — a feature, a fix, a refactor — and the final verification that
makes it done. The execution contract (reading order, layer decision, reuse, grep, docs sync) is
[development/ai-rules.md](development/ai-rules.md); each box links the doc that owns its rule. A step
marked *(if applicable)* is skipped only when it does not apply, and the PR description says so.

## Ordered steps

- [ ] **1. Scope** — the INDEX routing row is read; the change is placed in a layer
  ([development/ai-rules.md](development/ai-rules.md) §1); a library, style or dependency decision gets an
  ADR `docs/decisions/NNNN-<kebab>.md` ([development/documentation.md](development/documentation.md)).
- [ ] **2. Domain** *(if a type, invariant or code changes)* — types `sealed` or `record`; state changes
  return `Result`; new codes are `const` entries in the catalog; money `decimal`, time `DateTimeOffset`
  ([standards/coding-style.md](standards/coding-style.md),
  [standards/error-handling.md](standards/error-handling.md)).
- [ ] **3. Application** — use case, stage or rule; port `I<Capability><Role>` exposes Domain types only;
  options type with `[OptionsValidator]` and `required` members
  ([standards/configuration-and-options.md](standards/configuration-and-options.md)); async signatures per
  [standards/async-discipline.md](standards/async-discipline.md); no vendor `using`.
- [ ] **4. Adapter / Infrastructure** *(if applicable)* — port implementation; vendor types never leave the
  project; outbound calls carry the standard resilience pipeline
  ([standards/resilience.md](standards/resilience.md)); wire types are source-generated
  ([standards/serialization.md](standards/serialization.md)).
- [ ] **5. Host** — registration in the layer's `DependencyInjection` class with the right lifetime
  ([standards/dependency-injection.md](standards/dependency-injection.md));
  `AddOptionsWithValidateOnStart<TOptions, TValidator>()` for every new options type; workers via
  `AddHostedService<T>()` plus a readiness check when the component depends on an external system
  ([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md)).
<!-- IF:dotnet.grpc -->
  - gRPC *(if a `.proto` or service changes)*: proto change process followed; deadlines set; thin service
    class; business rejects in the body, not in status codes ([standards/grpc.md](standards/grpc.md)).
<!-- /IF -->
- [ ] **6. Logging and telemetry** — `[LoggerMessage]` methods with unique event ids and the chain id as a
  property ([standards/logging.md](standards/logging.md)); `Meter`/`ActivitySource` names per
  [standards/observability.md](standards/observability.md).
<!-- IF:dotnet.profile=engine -->
- [ ] **7a. Pipeline** *(if a stage or channel changes)* — a row in the stage/channel table with `Capacity`,
  `FullMode`, `SingleReader`, `SingleWriter`
  ([architecture/engine-pipeline.md](architecture/engine-pipeline.md),
  [standards/concurrency-and-channels.md](standards/concurrency-and-channels.md)); one writer per state;
  adapters emit events, the owner applies transitions, an invalid transition is a logged `Result` failure
  ([standards/state-machines-and-results.md](standards/state-machines-and-results.md)).
- [ ] **7b. Hot path** *(if per-event code changes)* — the bans of
  [architecture/hot-path.md](architecture/hot-path.md) hold (no IO await, no per-event log, no
  LINQ/closure/boxing); timing marks ride on the event; the before/after benchmark table is in the PR and
  `Allocated` did not rise ([quality/benchmarking.md](quality/benchmarking.md) §1).
<!-- IF:dotnet.trading -->
- [ ] **7c. Order path** *(if orders, risk or venues change)* — every order passes the risk chain; only the
  OMS sets `OrderStatus`; the client order id is idempotent; new `RISK_*`/`OMS_*`/`BROKER_*` codes are in
  the catalog; a new rule has an accept and a reject test with the exact code
  ([domain/pre-trade-risk.md](domain/pre-trade-risk.md),
  [domain/order-lifecycle.md](domain/order-lifecycle.md),
  [domain/execution-adapters.md](domain/execution-adapters.md)). A simulated feed is labelled end to end; a
  strategy's protective rules run per tick and its position moves on fills
  ([domain/strategy-evaluator.md](domain/strategy-evaluator.md)).
<!-- /IF -->
<!-- /IF -->
<!-- IF:dotnet.profile=service -->
- [ ] **7a. Endpoint** *(if an endpoint changes)* — `MapGroup` declares auth, rate-limit policy and tags
  once; input validated; `Result` mapped to ProblemDetails; no business logic in the endpoint
  ([architecture/request-pipeline.md](architecture/request-pipeline.md),
  [standards/endpoints-and-validation.md](standards/endpoints-and-validation.md),
  [standards/traffic-controls.md](standards/traffic-controls.md)); the OpenAPI document is regenerated
  and committed ([standards/openapi.md](standards/openapi.md)).
<!-- IF:auth.enabled -->
- [ ] **7b. Auth** *(if the endpoint is not anonymous)* — a named policy, not a bare `[Authorize]`; 401/403
  are ProblemDetails, never redirects ([security/auth.md](security/auth.md)).
<!-- /IF -->
<!-- IF:dotnet.data=efcore -->
- [ ] **7c. Data** *(if the model or a query changes)* — migration added and
  `dotnet ef migrations has-pending-model-changes` is clean; reads use `AsNoTracking`; a concurrency token
  on mutable aggregates ([data/ef-core.md](data/ef-core.md)); multi-write use cases in one transaction and
  must-deliver events through the outbox
  ([data/transactions-and-outbox.md](data/transactions-and-outbox.md)).
<!-- /IF -->
<!-- IF:dotnet.data=dapper -->
- [ ] **7c. Data** *(if a query changes)* — parameters only; `NpgsqlDataSource` injected
  ([data/dapper-and-npgsql.md](data/dapper-and-npgsql.md)); transactions and outbox per
  [data/transactions-and-outbox.md](data/transactions-and-outbox.md).
<!-- /IF -->
<!-- IF:dotnet.messaging or dotnet.jobs -->
- [ ] **7d. Messaging / jobs** *(if applicable)* — consumer idempotent by message id; job in the registry,
  never an ad-hoc timer ([standards/messaging-and-jobs.md](standards/messaging-and-jobs.md)).
<!-- /IF -->
<!-- /IF -->
- [ ] **8. Tests** — unit tests named `Method_State_Expected`, AAA, `FakeTimeProvider`, no `Task.Delay`,
  the mandatory coverage table applied ([quality/testing.md](quality/testing.md)); an adapter, endpoint or
  query change adds an integration test (Testcontainers / `WebApplicationFactory`,
  [quality/testing-integration.md](quality/testing-integration.md)); a new project joins the
  architecture-test loader ([architecture/architecture.md](architecture/architecture.md) §3); every row of
  the coverage table ([quality/testing.md](quality/testing.md) §5) still holds.
- [ ] **9. Build gates (local, before the PR)** — `dotnet restore --locked-mode`,
  `dotnet build -c Release -warnaserror`, `dotnet format --verify-no-changes`, `dotnet test` exit 0
  ([build/ci-pipeline.md](build/ci-pipeline.md)); no new suppression without `// why:`, no `<NoWarn>`
  ([standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md)).
- [ ] **10. Dependencies and secrets** *(if applicable)* — a new package has a `Directory.Packages.props`
  entry, an allowed licence and an updated `packages.lock.json`
  ([build/dependencies-nuget.md](build/dependencies-nuget.md)); new configuration is an env var NAME with
  no value in any committed file
  ([security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md)).
- [ ] **11. Docs sync** — the [development/ai-rules.md](development/ai-rules.md) §6 table applied: INDEX,
  PROJECT_MAP, catalogs, ADR, "Known deviations"; a `CHANGELOG.md` entry under Unreleased
  ([development/documentation.md](development/documentation.md)).

HARD RULE: a change is not done without its tests — a diff that touches `src/` and no `tests/` carries a
"no behaviour change" justification in the PR description; a new rule, transition, endpoint, adapter or
query without a test is rejected.

HARD RULE: the step 9 gates pass locally before the PR is opened; CI is the second gate, never the first.

HARD RULE: a skipped *(if applicable)* step is named in the PR description with the reason; an unexplained
skip fails review.

## Final verification

| Check | Pass condition |
|---|---|
| Ban-list grep ([ai-rules §4](development/ai-rules.md)) | 0 hits in touched files; older hits listed in the PR |
| `dotnet test` exit code | 0 — never 2 (failed), 8 (zero tests), 9 (below minimum count), 14 (coverage) |
| File placement | per [project-structure §6](architecture/project-structure.md); file name = type name |
| Packages | no `Version=` on a `PackageReference`; `packages.lock.json` changed only with a package |
| Secrets | `git diff \| grep -iE 'password\|secret\|token\|connectionstring'` shows names only, no values |
| Deviations | every `HARD RULE` read for the task holds, or a "Known deviations" row + ADR explains |
| PR description | layers touched, new codes, options keys, env var names, docs updated, skipped steps |
<!-- IF:dotnet.profile=engine -->
| Benchmarks | `Mean` and `Allocated` of every touched benchmark equal or better than the baseline |
<!-- /IF -->
<!-- IF:dotnet.profile=service -->
| OpenAPI | the document diff contains only the intended operations; the CI diff gate is clean |
<!-- /IF -->

## Anti-patterns

- "Tests in a follow-up PR", `// TODO: add tests`, `[Fact(Skip = "later")]` on a new test.
- CI as the first run of `dotnet build` — step 9 was never executed locally.
- `<NoWarn>`, a raised `alert-threshold` or a lowered coverage threshold to turn the PR green.
- A step marked *(if applicable)* skipped without a sentence in the PR description.
- `Version="` on a `PackageReference`; a package added without a licence check or lock-file update.
- A new doc without an INDEX row; a new project missing from PROJECT_MAP and the architecture-test loader.
- A "Known deviations" row added for a rule the change itself broke — the row documents pre-existing
  reality, it is not a licence to break a rule.

## Sources

- `dotnet test` with Microsoft.Testing.Platform —
  https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-test-mtp
- Microsoft.Testing.Platform exit codes —
  https://learn.microsoft.com/en-us/dotnet/core/testing/microsoft-testing-platform-troubleshooting
- Compiler options: errors and warnings (`-warnaserror`) —
  https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/compiler-options/errors-warnings
- dotnet format — https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-format
- PackageReference lock files —
  https://learn.microsoft.com/en-us/nuget/consume-packages/package-references-in-project-files
- NuGetAudit — https://learn.microsoft.com/en-us/nuget/concepts/auditing-packages
- EF Core, applying migrations —
  https://learn.microsoft.com/en-us/ef/core/managing-schemas/migrations/applying
- ArchUnitNET — https://github.com/TNG/ArchUnitNET
- ADR / MADR — https://adr.github.io/

See also: [development/ai-rules.md](development/ai-rules.md) ·
[examples/feature-example.md](examples/feature-example.md) · [quality/testing.md](quality/testing.md) ·
[quality/testing-integration.md](quality/testing-integration.md) ·
[build/ci-pipeline.md](build/ci-pipeline.md) · [INDEX.md](INDEX.md)
