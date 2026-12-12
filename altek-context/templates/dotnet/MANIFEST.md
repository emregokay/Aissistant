# MANIFEST — dotnet template

Single source of file mapping and conditionality (format: META_RULES §9). Assembly =
**core + ONE profile** (`engine` | `service`, key `dotnet.profile`) → flat `ai-context/`
([../../ORCHESTRATOR.md](../../ORCHESTRATOR.md) §Assembly): `core/<dir>/x.md` and
`profiles/<profile>/<dir>/x.md` both land at `<dir>/x.md`. Collision rule: the profile file
replaces the core file. Rows are in generated INDEX reading order; heading rows mark INDEX
groups. `Condition` uses [../../DISCOVERY.md](../../DISCOVERY.md) keys; `always` =
unconditional (for a profile row: always when that profile is chosen). Conditional docs
with a false condition are skipped entirely and never leave INDEX gaps.

| Generated path | Template source | Profile | Condition |
|---|---|---|---|
| **— Meta —** | | | |
| INDEX.md | INDEX.md | — | always |
| PROJECT_MAP.md | PROJECT_MAP.md | — | always |
| **— Architecture —** | | | |
| architecture/architecture.md | core/architecture/architecture.md | — | always |
| architecture/project-structure.md | core/architecture/project-structure.md | — | always |
| **— Platform & style —** | | | |
| standards/platform-baseline.md | core/standards/platform-baseline.md | — | always |
| standards/coding-style.md | core/standards/coding-style.md | — | always |
| standards/analyzers-and-warnings.md | core/standards/analyzers-and-warnings.md | — | always |
| standards/async-discipline.md | core/standards/async-discipline.md | — | always |
| standards/error-handling.md | core/standards/error-handling.md | — | always |
| **— Runtime standards —** | | | |
| standards/dependency-injection.md | core/standards/dependency-injection.md | — | always |
| standards/configuration-and-options.md | core/standards/configuration-and-options.md | — | always |
| standards/hosting-and-lifecycle.md | core/standards/hosting-and-lifecycle.md | — | always |
| standards/logging.md | core/standards/logging.md | — | always |
| standards/observability.md | core/standards/observability.md | — | always |
| standards/resilience.md | core/standards/resilience.md | — | always |
| standards/serialization.md | core/standards/serialization.md | — | always |
| standards/grpc.md | core/standards/grpc.md | — | dotnet.grpc |
| **— Engine profile —** | | | |
| architecture/engine-pipeline.md | profiles/engine/architecture/engine-pipeline.md | engine | always |
| architecture/hot-path.md | profiles/engine/architecture/hot-path.md | engine | always |
| standards/memory-and-allocation.md | profiles/engine/standards/memory-and-allocation.md | engine | always |
| standards/gc-and-runtime-config.md | profiles/engine/standards/gc-and-runtime-config.md | engine | always |
| standards/concurrency-and-channels.md | profiles/engine/standards/concurrency-and-channels.md | engine | always |
| standards/async-hot-path.md | profiles/engine/standards/async-hot-path.md | engine | always |
| standards/time-and-money.md | profiles/engine/standards/time-and-money.md | engine | always |
| standards/latency-measurement.md | profiles/engine/standards/latency-measurement.md | engine | always |
| standards/state-machines-and-results.md | profiles/engine/standards/state-machines-and-results.md | engine | always |
| standards/vectorization.md | profiles/engine/standards/vectorization.md | engine | dotnet.simd |
| domain/order-lifecycle.md | profiles/engine/domain/order-lifecycle.md | engine | dotnet.trading |
| domain/pre-trade-risk.md | profiles/engine/domain/pre-trade-risk.md | engine | dotnet.trading |
| domain/execution-adapters.md | profiles/engine/domain/execution-adapters.md | engine | dotnet.trading |
| domain/strategy-evaluator.md | profiles/engine/domain/strategy-evaluator.md | engine | dotnet.trading |
| **— Service profile —** | | | |
| architecture/request-pipeline.md | profiles/service/architecture/request-pipeline.md | service | always |
| standards/endpoints-and-validation.md | profiles/service/standards/endpoints-and-validation.md | service | always |
| standards/openapi.md | profiles/service/standards/openapi.md | service | always |
| standards/traffic-controls.md | profiles/service/standards/traffic-controls.md | service | always |
| security/auth.md | profiles/service/security/auth.md | service | auth.enabled |
| data/ef-core.md | profiles/service/data/ef-core.md | service | dotnet.data=efcore |
| data/dapper-and-npgsql.md | profiles/service/data/dapper-and-npgsql.md | service | dotnet.data=dapper |
| data/transactions-and-outbox.md | profiles/service/data/transactions-and-outbox.md | service | dotnet.data |
| standards/messaging-and-jobs.md | profiles/service/standards/messaging-and-jobs.md | service | dotnet.messaging or dotnet.jobs |
| **— Security —** | | | |
| security/secrets-and-supply-chain.md | core/security/secrets-and-supply-chain.md | — | always |
| **— Build —** | | | |
| build/repo-layout-and-build-props.md | core/build/repo-layout-and-build-props.md | — | always |
| build/dependencies-nuget.md | core/build/dependencies-nuget.md | — | always |
| build/ci-pipeline.md | core/build/ci-pipeline.md | — | always |
| build/release-and-versioning.md | core/build/release-and-versioning.md | — | always |
| build/containers-and-deployment.md | core/build/containers-and-deployment.md | — | always |
| **— Quality —** | | | |
| quality/testing.md | core/quality/testing.md | — | always |
| quality/testing-integration.md | core/quality/testing-integration.md | — | always |
| quality/benchmarking.md | core/quality/benchmarking.md | — | always |
| **— Development —** | | | |
| development/ai-rules.md | core/development/ai-rules.md | — | always |
| development/feature-checklist.md | core/development/feature-checklist.md | — | always |
| development/documentation.md | core/development/documentation.md | — | always |
| **— Examples —** | | | |
| examples/README.md | core/examples/README.md | — | always |
| examples/directory-build-props.md | core/examples/directory-build-props.md | — | always |
| examples/result-and-options.md | core/examples/result-and-options.md | — | always |
| examples/feature-example.md | profiles/engine/examples/feature-example.md | engine | always |
| examples/feature-example.md | profiles/service/examples/feature-example.md | service | always |
| examples/runtimeconfig-engine.md | profiles/engine/examples/runtimeconfig-engine.md | engine | always |
| examples/order-state-machine.md | profiles/engine/examples/order-state-machine.md | engine | dotnet.trading |
| examples/program-cs-reference.md | profiles/service/examples/program-cs-reference.md | service | always |

Notes:

- Template-only (never emitted, no row): `core/architecture/solution-styles.md` — the style
  catalog read at init. The generated `architecture/architecture.md` records `{{DOTNET_LAYOUT}}`
  (default `clean` for engine, `vertical-slice` for service) and keeps only the chosen style's
  section and mapping column; the catalog itself is discarded.
- Assembly: copy `core/*`, then `profiles/<dotnet.profile>/*` into the same flat tree; the other
  profile's rows are skipped whatever their condition. No core file is overridden today; the one
  shared generated path is `examples/feature-example.md` — each profile ships its own source, and
  exactly one is emitted (it appears once in INDEX).
- Profile-implied keys: `dotnet.trading` and `dotnet.simd` are read only for `engine`;
  `dotnet.data`, `dotnet.http`, `dotnet.messaging`, `dotnet.jobs` and `auth.enabled` only for
  `service`. `dotnet.data=none` skips all three `data/` docs.
- Block-level variants are resolved in place, never as rows (C# only — no language blocks):
  `dotnet.profile=…`, `dotnet.logging=serilog|mel` (`standards/logging.md`, examples),
  `dotnet.test_framework=tunit`, `dotnet.tfm=net8.0|net9.0`, `dotnet.layout=modular-monolith`,
  `dotnet.http=controllers`, `dotnet.data=…`, `dotnet.messaging=…`, `dotnet.jobs=…`,
  `dotnet.grpc`, `dotnet.trading`, `dotnet.aot`, `dotnet.aspire`, `auth.*`, `modules.realtime`,
  `modules.multi_tenancy`, `i18n.multi`.
- A link to a row whose condition can be false sits inside a matching IF block in every doc
  emitted under a weaker condition, so pruning never leaves a dead link.
- `templates/dotnet/README.md` is kit documentation — never emitted.
