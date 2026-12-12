# DISCOVERY — existing-repo scan (Mode A)

Scan the target repo and produce two artifacts — nothing else:

1. A filled **condition-key set** (vocabulary below). MANIFESTs consume these keys;
   this file never mentions output doc paths.
2. **Placeholder values** for [PLACEHOLDERS.md](PLACEHOLDERS.md) rows sourced from
   discovery (real folder names, prefixes, counts — counted, never guessed; defaults —
   read from code, never invented).

Anything absent is marked absent (key = false), so the context documents reality, not
aspiration. Conflicting patterns for the same concern are noted, and the "preferred"
one is decided with the user.

## Condition-key vocabulary

| Key | Meaning |
|---|---|
| `repo.monorepo` | workspace file (pnpm-workspace/turbo/nx) or multiple packages |
| `auth.enabled` / `auth.transport` | auth exists; `cookie` \| `bearer` \| `dual` |
| `auth.session_model` | `jwt` (default: access + refresh tokens) \| `server_session` (a session row behind a `__Host-` cookie): [templates/backend/security/session-variants.md](templates/backend/security/session-variants.md) |
| `auth.admin_surface` | `/admin/*` routes, requireAdmin, admin panel |
| `auth.rbac` / `auth.two_factor` | permission model / 2FA |
| `auth.oauth` / `auth.impersonation` | OAuth/OIDC or social login / admin "act as user" with an audit trail |
| `auth.biometric` / `auth.sso` | biometric unlock or step-up (mobile) / enterprise OIDC single sign-on (mobile) |
| `auth.scoped_roles` | role assignments carry a scope (company, site, org unit) and dates |
| `auth.step_up_levels` | actions ask for a second factor by risk level (HIGH stamp, CRITICAL assertion) |
| `product.family` | `erp` \| `ops-platform` \| `ecommerce` \| `health-tourism` \| `crm` \| `travel-agency` \| `recruiting` \| `corporate-site` \| `session-studio` \| `brand-showcase` \| `none`: [catalog/families/_catalog.md](catalog/families/_catalog.md) |
| `product.priced_catalogue` | `brand-showcase` only: the shown record is a priced catalogue, not a portfolio |
| `modules.realtime` | `ws` (WebSocket/Socket.IO) \| `sse`, else false |
| `modules.jobs` | cron/scheduler (registry or ad-hoc) |
| `modules.queues` | durable queue (BullMQ, pg-boss, SQS, …) |
| `modules.uploads` | file upload/media handling |
| `modules.email` / `modules.payments` / `modules.search` | transactional email / payment provider / full-text search (no doc of its own: it shapes `standards/list-query-contract.md` and the domain docs) |
| `modules.multi_tenancy` | tenant scoping anywhere in the data model |
| `modules.push` | push notifications (Web Push, FCM, APNs) |
| `modules.notifications` | an in-app inbox: rows per person, read state, who hears what |
| `modules.data_classification` / `modules.secrets_ref` | data classes on fields or rows / provider credentials held as references, resolved at use |
| `modules.ops` | true when any `modules.ops.<part>` key is true (the IF-block form of `any modules.ops.*`): the product holds hosts as data. Its docs are rows of the `ops-platform` family, so the keys come with that family |
| `modules.ops.<part>` | one key per part present: `registry` (hosts, environments, ports, domains, forbidden targets; the base of the others), `monitor` (measurements by layer, thresholds, alerts), `vantage` (probes from outside the hosts), `agent` (a pull-agent gateway: enrollment, pin, poll), `scripts` (a signed script catalog, parameter schemas, a dry-run), `deploy` (pipeline specs, release records, gates), `ssh` (a local tool pushing to hosts over SSH) |
| `modules.consent` | a person's consent per purpose gates reads, processing or messages |
| `backend.multi_process` | a role env (`PROCESS_ROLE`) / PM2 tiers / multiple deployables / ENABLE_* gating |
| `backend.device_identity` | device-id header, shadow users, merge-on-login |
| `backend.runtime_db_config` | SystemConfig-like runtime config table |
| `modules.integrations` | true when any `integrations.*` key is set (the IF-block form of `any integrations.*`) |
| `backend.domain_pipeline` | ETL/ingestion/domain pipeline worth its own doc |
| `backend.framework` | `nestjs` (the base: unset means this) \| `express`: an existing Express repo, whose docs come from the frozen variant plus `architecture/express-mapping.md` |
| `backend.arch_style` | `layered-monolith` (default) \| `modular-monolith` \| `hexagonal` \| `cqrs-lite`: the same value as `{{ARCH_STYLE}}`, as a key so a block can depend on it |
| `backend.generic_crud` | a definition-driven generic CRUD service (resource definitions as data) |
| `backend.approvals` | an approval chain: steps as data, people resolved from org units |
| `backend.module_manifest` | one codebase, modules switched per customer or per installation |
| `backend.ledgers` | ledgers or balances: locked periods, reversals, integrity reports |
| `backend.external_clients` | a phone app or another team consumes this API |
| `backend.money_minor_units` | one currency only: money travels as integer minor units in `*Minor` fields |
| `backend.engine_bridge` | this API fronts a separate engine process in another language, over gRPC |
| `ops.ci` | `gitlab` (house default in Mode B) \| `github` |
| `frontend.profile` | `admin` \| `ui` (which kind of frontend this is) |
| `frontend.rendering` | `spa` \| `next` |
| `frontend.lane` | `altek-ui` \| `hand-built`: [catalog/lanes/_catalog.md](catalog/lanes/_catalog.md) |
| `frontend.look` | a slug of [catalog/looks.md](catalog/looks.md), else false |
| `frontend.ui_kit` | package name of an external component kit the project consumes (e.g. `@acme/ui`), else false |
| `frontend.generic_resources` | config-driven resource list and editor screens mirroring a backend resource definition |
| `frontend.lead_capture` | public pages convert through a contact, quote or consultation form and/or direct contact links (`tel:`, `mailto:`, chat) instead of, or beside, signup |
| `frontend.time_zone` | `business` (admin default: one zone for every viewer) \| `viewer` |
| `frontend.scope_selector` | one sign-in works across several companies or units; a selector scopes the panel |
| `frontend.field_screens` | one-handed outdoor screens, with an offline queue where the work needs it |
| `frontend.cms` | staff edit public content: section editor, translations, media library |
| `frontend.design_export` | the site is built from a client-approved design export |
| `frontend.document_editor` | staff write documents from versioned templates; an issued document freezes |
| `frontend.boards` | boards, queues or calendars as work surfaces |
| `i18n.multi` | the interface speaks more than one locale. Multilingual data alone (message templates, translated records) is not this: note it in the domain doc |
| `theme.dark` | the UI ships a dark theme (toggle or system preference) |
| `integrations.<provider>` | one key per discovered provider cluster (e.g. `integrations.stripe`) |
| `integrations.gitlab` / `integrations.hetzner` | a read-only client of the GitLab API / of the Hetzner Cloud API |
| `integrations.healthchecks` | dead-man pings around scheduled job runs |
| `integrations.webhooks_inbound` | any provider calls us back (inbound webhooks) |
| `integrations.webhooks_outbound` | we call customers' or partners' endpoints |
| `integrations.site_revalidation` | a server-rendered or cached site reads this API and is told what changed |
| `integrations.llm` | the backend calls a language model |

### Low-level keys (`lowlevel.*`, C/C++ repos)

| Key | Values / meaning |
|---|---|
| `lowlevel.profile` | `embedded` \| `trading` |
| `lowlevel.language` | `c` \| `cpp` \| `mixed` |
| `lowlevel.c_std` / `lowlevel.cpp_std` | `11` \| `17` \| `23` / `17` \| `20` \| `23` (from `CMAKE_*_STANDARD`) |
| `lowlevel.target` | `mcu-baremetal` \| `mcu-rtos` \| `embedded-linux` \| `linux-server` |
| `lowlevel.rtos` | `freertos` \| `zephyr` \| `threadx` \| `none` |
| `lowlevel.sdk` | vendor SDK: `esp-idf` \| `ncs` \| `stm32cube` \| `none` |
| `lowlevel.safety_standard` | `misra-c` \| `misra-cpp` \| `cert` \| `core-guidelines` \| `none` |
| `lowlevel.exceptions` / `lowlevel.heap_after_init` | C++ exceptions enabled / dynamic allocation after init permitted |
| `lowlevel.connectivity.<proto>` | one key per protocol present: `mqtt`, `coap`, `lwm2m`, `ble`, `matter`, `thread`, `lorawan`, `modbus`, `can` |
| `lowlevel.connectivity` | true when any `lowlevel.connectivity.<proto>` key is true |
| `lowlevel.ota` / `lowlevel.secure_boot` / `lowlevel.battery` / `lowlevel.hil` | field update pipeline / signed boot chain / battery-powered / hardware-in-the-loop rig |
| `lowlevel.kernel_bypass` | `none` \| `onload` \| `tcpdirect` \| `ef_vi` \| `xlio` \| `dpdk` \| `af_xdp` |
| `lowlevel.latency_class` | trading: `ultra` (≤ 5 µs p99, bypass + isolated cores) \| `low` (≤ 50 µs p99, default) \| `standard` (≤ 1 ms p99) |
| `lowlevel.market_data_protocols.<p>` | `fix`, `sbe`, `itch`, `ouch`, `websocket-json`, `native-binary` |
| `lowlevel.package_manager` | `conan` \| `vcpkg` \| `fetchcontent` \| `vendored` \| `none` |
| `lowlevel.rust` | Rust components present or planned |

### .NET keys (`dotnet.*`, non-Unity C# repos)

| Key | Values / meaning |
|---|---|
| `dotnet.profile` | `engine` \| `service` |
| `dotnet.tfm` | `net8.0` \| `net9.0` \| `net10.0` (from csproj / `Directory.Build.props`) |
| `dotnet.layout` | `clean` \| `vertical-slice` \| `modular-monolith` \| `minimal-layered` |
| `dotnet.http` | `minimal-api` \| `controllers` \| `none` |
| `dotnet.grpc` | `server` \| `client` \| `both` \| `none` |
| `dotnet.data` | `efcore` \| `dapper` \| `none` |
| `dotnet.messaging` / `dotnet.jobs` | `none` \| `channels` \| `wolverine` \| `masstransit` \| `kafka` / `none` \| `hangfire` \| `quartz` \| `tickerq` |
| `dotnet.logging` | `mel` \| `serilog` |
| `dotnet.aot` / `dotnet.aspire` / `dotnet.hosted_services` / `dotnet.result_pattern` | NativeAOT targeted / Aspire AppHost / BackgroundService workers / `Result<T>` in use |
| `dotnet.test_framework` | `xunit` \| `xunit3` \| `tunit` \| `nunit` \| `mstest` |
| `dotnet.central_package_mgmt` | `Directory.Packages.props` present |
| `dotnet.trading` / `dotnet.simd` | engine profile: trading domain docs / SIMD hot loops |

### Unity keys (`unity.*`)

| Key | Values / meaning |
|---|---|
| `unity.version` / `unity.render_pipeline` | `6000.3.x` / `urp` \| `hdrp` \| `builtin` |
| `unity.platform.<p>` | one key per build target: `pc`, `steam`, `mobile`, `console`, `webgl` |
| `unity.multiplayer` / `unity.netcode` | netcode present or planned / `ngo` \| `fishnet` \| `mirror` \| `fusion` \| `quantum` \| `netcode-entities` (set only when `unity.multiplayer` is true) |
| `unity.steam` / `unity.dedicated_server` | Steamworks present / Dedicated Server build target |
| `unity.ui` | `uitk` \| `ugui` \| `mixed` |
| `unity.di` | `vcontainer` \| `reflex` \| `zenject` \| `none` |
| `unity.dots` / `unity.addressables` / `unity.localization` / `unity.input_system` | Entities-Burst-Jobs / Addressables / Localization package / new Input System |
| `unity.save_cloud` / `unity.ugs.<service>` | Cloud Save or Steam Cloud / `lobby`, `relay`, `vivox`, `remote-config`, `cloud-save`, `analytics`, `leaderboards`, `economy` (the Multiplayer Services package `com.unity.services.multiplayer` sets `lobby` and `relay`; Matchmaker ships in it and has no key of its own) |
| `unity.ci` | `gameci` \| `unity-build-automation` \| `none` |

### Mobile keys (`mobile.*`, Flutter repos)

| Key | Values / meaning |
|---|---|
| `mobile.profile` | `consumer` (store-facing B2C app) \| `enterprise` (B2B, field or internal app) |
| `mobile.state` | `bloc` (default, the house style: flutter_bloc + get_it/injectable) \| `riverpod` (Riverpod is also the DI container); what the code uses wins |
| `mobile.backend` | `rest` (default) \| `graphql` \| `firebase` \| `supabase` |
| `mobile.platform.<p>` | one key per build target: `ios`, `android`, `web`, `desktop` |
| `mobile.tablet` | large-screen / tablet layouts required (two-pane, navigation rail) |
| `mobile.offline` | `cache` (default: read cache + stale-while-revalidate) \| `offline-first` (writes offline, outbox + sync; enterprise profile only) |
| `mobile.local_db` | `drift` (default) \| `isar` \| `hive` \| `sqflite` \| `none` |
| `mobile.deep_links` | App Links / Universal Links handled (default true) |
| `mobile.push` / `mobile.analytics` | push notifications / product analytics |
| `mobile.crash_reporter` | `sentry` (default) \| `crashlytics` \| `none` |
| `mobile.iap` / `mobile.ads` | in-app purchases or subscriptions / ads (consumer) |
| `mobile.background` | background work (sync, uploads) |
| `mobile.device.<cap>` | one key per device capability in use: `camera`, `location`, `biometrics`, `scanner`, `bluetooth`, `nfc`, `files`, `contacts`, `health` |
| `mobile.native_code` | platform channels / Pigeon / FFI code present |
| `mobile.code_push` | `none` (default) \| `shorebird` |
| `mobile.ci` | `github-actions` (default) \| `codemagic` \| `bitrise` \| `none` |
| `mobile.mdm` / `mobile.kiosk` | enterprise: managed configuration or MDM distribution / kiosk or shared-device mode |

### Host agent keys (`agent.*`, host-side agent repos)

| Key | Values / meaning |
|---|---|
| `agent.gateway` | the repo holds the client of a gateway's contract: enrollment, poll, results, measurements |
| `agent.manifest` | scripts ship in a signed catalog that the host verifies before every run |
| `agent.runner` | `rootless` (probes run under the agent's user) \| `root-owned` (a small root-owned runner for a signed, fixed list) |
| `agent.systemd` | hosts run systemd: transient units, a finish hook and an exit file, timers |
| `agent.deploy_gates` | a read-only probe answering what a deploy must know, as one JSON object |
| `agent.db_probes` | a probe reads a database's inventory with `SELECT` |
| `agent.security_probes` | indicators of compromise and an evidence package, read without changing anything |

## Scan checklist

### Root & package

- `package.json` / workspace files — monorepo? package manager? scripts (`dev`,
  `build`, `test`, `lint`, `migrate`).
- Runtime and minimum version (Node/Go/Python…). TypeScript? strictness?

### Source tree

- Source root (`src/`, `app/`, `packages/*/src/`), entry point.
- Route/controller/handler layout; service layer? repository/DAO layer? ORM
  (Prisma/TypeORM/Drizzle/raw SQL)? `express` as the HTTP framework → `backend.framework=express`; `@nestjs/*` leaves it unset.

### API & contracts

- REST / GraphQL / tRPC; API prefix + version; OpenAPI spec present?
- Standard response envelope (success/pagination/error codes)? Validation library
  (Zod/Joi/class-validator) and where it runs in the chain.
- Global error handler; error factory/AppError pattern.

### Security

- Auth model: JWT access+refresh (rotation? reuse detection?), sessions, cookies vs
  bearer vs both, OAuth, 2FA. → `auth.*` keys. A session row behind an opaque cookie → `auth.session_model=server_session`.
- RBAC (roles + permission constants + middleware)? Scope and dates on assignments →
  `auth.scoped_roles`. Admin surface (audit log, step-up reauth by risk level → `auth.step_up_levels`)?
  Rate limiting (tiers, store), CORS, helmet.

### Data & transactions

- Transaction helper (`withTx`-like? timeout/retry?), advisory/distributed locks.
- Migrations dir + command; model count. Soft-delete / status-filter conventions.
- Indexing conventions worth documenting.

### Observability

- Logger (Winston/Pino), request id, categories/profiles, redaction.
- Metrics/tracing (OTel, Prometheus), error tracking (Sentry), health endpoints.
- Perf wrappers (`timeAsync`-like, slow-op thresholds).

### Cache, jobs, queues

- Redis/Memcached usage; cache facade (namespace/wrap/TTL)? central invalidation?
- Queue vs cron-as-worker; scheduler registry vs ad-hoc timers; run persistence;
  DB schedule override.

### Config

- Central env module; boot-time guards; env-name normalization.
- Runtime DB config table + precedence + hot-reload. → `backend.runtime_db_config`.

### Integrations & realtime

- Provider clusters (note auth/config keys, client location, sync jobs) →
  `integrations.<provider>` per cluster.
- WebSocket channels, permission model, Redis adapter, tier split.
- Push/email/storage/geo services. Device identity → `backend.device_identity`.
- `gitlab.com/api/v4` or `PRIVATE-TOKEN` → `integrations.gitlab`; `api.hetzner.cloud` → `integrations.hetzner`; `hc-ping.com` or a `/ping/<key>/` base → `integrations.healthchecks`.
- A language-model SDK → `integrations.llm`. Feed or ETL jobs → `backend.domain_pipeline`. A gRPC client to a sibling engine package → `backend.engine_bridge`.
- `*Minor` money fields on one currency → `backend.money_minor_units`. An `app/*` surface, `X-App-Version` handling or a client team's docs → `backend.external_clients`. Consent rows per purpose → `modules.consent`.

### Process & operations

- Multi-process/tier deployment, a role env (`PROCESS_ROLE`) or ENABLE_* gating → `backend.multi_process`.
- Graceful shutdown, health/readiness probes. Docker/compose/K8s files. Per service: the
  explicit grace (`stop_grace_period`, `terminationGracePeriodSeconds`, PM2 `kill_timeout`) and
  `FORCE_EXIT_MS`; a grace not above the timer, or no explicit grace, is a Known deviation.
- `scripts/` categories; admin script-runner registry.
- Hosts as data → `modules.ops.*`: a host table with a state and a forbidden flag → `registry`; measurements by layer, thresholds and alert rows → `monitor`; a job probing DNS, TLS and HTTP from outside → `vantage`; routes under an agent prefix behind a client-certificate pin → `agent`; a signed manifest and a script catalog → `scripts`; pipeline specs and release records with a full commit SHA → `deploy`; one module wrapping the OpenSSH binary, with its own `known_hosts` → `ssh`. A table with no writer yet is recorded as such in `MAINTENANCE_NOTES.md`.

### Testing & CI

- Test framework, test dirs, coverage config; CI workflows and their gates: `.gitlab-ci.yml` or `.github/workflows` → `ops.ci`.
- Fences: tests that fail on a deliberate violation (`tests/fences/`, `check:*` scripts).

### Frontend (if present)

- Framework + rendering mode → `frontend.rendering`; admin panel or client UI →
  `frontend.profile`. TS? central API client? server-state lib? UI kit? form stack?
  design tokens/theme system? existing design language (note it — it wins over
  template styles)? i18n → `i18n.multi`; localized public URLs → route map (localized
  folder, route or identifier names are a Known deviation); env prefixes; analytics/consent;
  error tracking; storybook; a lead/contact form or tracked `tel:`/`mailto:`/chat links as
  the conversion → `frontend.lead_capture`. A `@altek/ui` dependency → `frontend.lane=altek-ui`, its git tag →
  `{{UI_KIT_VERSION}}`; no kit → `hand-built`. Section editor, translations, media library → `frontend.cms`. A design export folder → `frontend.design_export`.

### Product kind (backend and frontend)

- Which family fits the domain words, per [catalog/families/_catalog.md](catalog/families/_catalog.md)? → `product.family`, asked when unsure.
- A `ai-context/context.stamp.json` already there? Its choices are the starting answers.

### C/C++ (if the repo has `CMakeLists.txt` / `Makefile` / `*.c` / `*.cpp`)

- Language + standard: `CMAKE_C_STANDARD`/`CMAKE_CXX_STANDARD`, `CMAKE_CXX_EXTENSIONS`,
  `-std=` flags → `lowlevel.language`, `lowlevel.c_std`, `lowlevel.cpp_std`; unpinned →
  flag it (the generated `standards/language-editions.md` pins it).
- Build: CMake version floor, `CMakePresets.json` (schema), toolchain files, generator;
  package manager (`conanfile.*`, `vcpkg.json`, `FetchContent`, `external/`) →
  `lowlevel.package_manager`; ccache/sccache; reproducibility flags.
- Target: cross toolchain (`arm-none-eabi`, `riscv`), linker script (flash/RAM sizes →
  `{{FLASH_KB}}`/`{{RAM_KB}}`), RTOS (`FreeRTOSConfig.h`, `prj.conf`/`west.yml`,
  `tx_user.h`) → `lowlevel.rtos`; Yocto/Buildroot → `lowlevel.target=embedded-linux`;
  otherwise `linux-server`.
- Profile signal: MCU/RTOS/drivers → `embedded`; FIX/SBE/ITCH codecs, order books,
  exchange gateways → `trading` → `lowlevel.profile`.
- Safety/standard: MISRA/CERT tool configs, `.clang-tidy` (which modules), cppcheck,
  Coverity/Polyspace configs → `lowlevel.safety_standard`; `-fno-exceptions`,
  `-fno-rtti` → `lowlevel.exceptions`; allocator policy (`malloc` after init?) →
  `lowlevel.heap_after_init`.
- Quality: test framework (GoogleTest/Catch2/doctest/Unity+CMock/cmocka) →
  `{{TEST_FRAMEWORK}}`; sanitizer lanes in CI; fuzz targets; coverage tooling;
  `.clang-format`; benchmarks (google/benchmark/nanobench).
- Embedded extras: bootloader (MCUboot/IDF), OTA → `lowlevel.ota`; secure boot / TF-M /
  secure element → `lowlevel.secure_boot`; power management config → `lowlevel.battery`;
  protocol stacks (MQTT/CoAP/LwM2M/BLE/Matter/Modbus/CAN) → `lowlevel.connectivity.*`;
  HIL scripts/Twister hardware map → `lowlevel.hil`; logging/tracing (RTT, SystemView).
- Trading extras: kernel-bypass libs (Onload/ef_vi/DPDK/AF_XDP) → `lowlevel.kernel_bypass`;
  protocols → `lowlevel.market_data_protocols.*`; venue names → `{{EXCHANGE}}`; price
  representation (`int64` + exponent) → `{{PRICE_SCALE}}`; journaling/replay code;
  latency measurement (HdrHistogram, timestamps); CPU isolation scripts / tuned profiles.
- Rust: `Cargo.toml`, `cxx`/`bindgen` → `lowlevel.rust`.

### .NET (if `*.sln`/`*.slnx`/`*.csproj` and NOT a Unity project)

- TFM per project, `Directory.Build.props/targets`, `Directory.Packages.props`,
  `global.json`, `.editorconfig`, analyzers (NetAnalyzers level/mode, Meziantou,
  Roslynator, Sonar, VSTHRD, BannedSymbols) → `dotnet.tfm`, `dotnet.central_package_mgmt`.
- Project graph: layers (Domain/Application/Infrastructure/Host or Features/) and
  references → `dotnet.layout`; composition root; DI registrations; Options types
  (`ValidateOnStart`?); hosted services → `dotnet.hosted_services`.
- Profile signal: ASP.NET Core host (`WebApplication`, controllers/minimal APIs) →
  `service` (`dotnet.http`); worker/engine host with channels, `BackgroundService`
  pipelines, gRPC server, no HTTP API → `engine` → `dotnet.profile`.
- Boundaries: gRPC packages/proto → `dotnet.grpc`; EF Core/Dapper/Npgsql → `dotnet.data`;
  MassTransit/Wolverine/Kafka/Hangfire/Quartz → `dotnet.messaging`/`dotnet.jobs`;
  Serilog vs MEL + OpenTelemetry → `dotnet.logging`; Aspire AppHost → `dotnet.aspire`;
  `PublishAot` → `dotnet.aot`.
- Engine extras: `Channel<T>` capacities and full modes (read the code), `Result<T>` types
  → `dotnet.result_pattern`, state machines, `TimeProvider` usage, `decimal` vs fixed-point,
  latency measurement, trading domain (orders/risk/adapters) → `dotnet.trading`,
  `Vector128`/intrinsics → `dotnet.simd`.
- Quality: test framework + runner (VSTest vs Microsoft.Testing.Platform) →
  `dotnet.test_framework`; mocking/assertion libs; Testcontainers; BenchmarkDotNet
  projects; coverage; CI workflows; container publish.

### Unity (if the repo is a Unity project)

- Unity version (`ProjectSettings/ProjectVersion.txt`) → `unity.version`; render
  pipeline (`Settings/*RenderPipelineAsset`, `GraphicsSettings`) → `unity.render_pipeline`.
- `Packages/manifest.json`: Input System → `unity.input_system`; Localization →
  `unity.localization`; Addressables → `unity.addressables`; Entities/Burst/Collections
  → `unity.dots`; Netcode for GameObjects / Netcode for Entities / FishNet / Mirror /
  Photon Fusion / Quantum → `unity.multiplayer`, `unity.netcode`; Multiplayer Services,
  Remote Config, Cloud Save, Analytics, Vivox → `unity.ugs.*`; Steamworks.NET /
  Facepunch → `unity.steam`; VContainer / Reflex / Zenject → `unity.di`; UI Toolkit
  assets (`.uxml`/`.uss`, `PanelSettings`) vs Canvas prefabs → `unity.ui`.
- Build Profiles / `EditorBuildSettings` / platform modules → `unity.platform.*`;
  Dedicated Server target → `unity.dedicated_server`; Cloud Build / GameCI workflow
  files → `unity.ci`.
- Source root (`Assets/_Project/` or equivalent); third-party at root?
- asmdefs — does the Sim/game-logic assembly reference UnityEngine? `rootNamespace` →
  `{{ROOT_NAMESPACE}}`; Editor asmdef isolation; test asmdefs.
- Scene list + additive/bootstrap pattern; SO usage (data catalogs / event channels);
  save system (format/location/versioning, Cloud Save / Steam Cloud →
  `unity.save_cloud`); Presets/AssetPostprocessor import automation; EditMode/PlayMode
  test assemblies; perf markers (pooling, Update count, profiler history); Enter Play
  Mode / domain reload setting; IL2CPP + stripping level.
  Routing table: [ORCHESTRATOR.md](ORCHESTRATOR.md) §Unity discovery → doc mapping.

### Flutter mobile (if the repo has `pubspec.yaml` with a `flutter:` section and `android/` or `ios/`)

- `pubspec.yaml`: `environment.sdk` / `flutter` constraints, `.fvmrc` → `{{FLUTTER_VERSION}}`,
  `{{DART_VERSION}}`; package `name` → `{{PACKAGE_NAME}}`; dependencies → `mobile.state`
  (`flutter_riverpod` / `flutter_bloc`), `mobile.backend` (`dio`/`http` → `rest`, `graphql_flutter`
  → `graphql`, `firebase_*` → `firebase`, `supabase_flutter` → `supabase`), `mobile.local_db`,
  `mobile.push` (`firebase_messaging`), `mobile.analytics`, `mobile.crash_reporter`
  (`sentry_flutter` / `firebase_crashlytics`), `mobile.iap` (`in_app_purchase` /
  `purchases_flutter`), `mobile.ads`, `mobile.background` (`workmanager`), `mobile.code_push`
  (`shorebird_code_push`), `mobile.device.*` (`camera`/`image_picker`, `geolocator`,
  `local_auth` → also `auth.biometric`, `mobile_scanner`, `flutter_blue_plus`, `nfc_manager`…),
  `flutter_appauth` → `auth.sso`.
- `android/app/build.gradle(.kts)`: `applicationId` → `{{APP_ID}}`, `minSdk`/`targetSdk` →
  `{{MIN_ANDROID_SDK}}`/`{{TARGET_ANDROID_SDK}}`, product flavors → `{{FLAVORS}}`;
  `ios/Runner.xcodeproj`: `IPHONEOS_DEPLOYMENT_TARGET` → `{{MIN_IOS}}`, bundle id, schemes.
  `AndroidManifest.xml` intent filters with `autoVerify` + `Info.plist` associated domains →
  `mobile.deep_links`, `{{DEEP_LINK_HOST}}`, `{{URL_SCHEME}}`; `lockTaskMode` → `mobile.kiosk`;
  `app_restrictions.xml` / managed-config reads → `mobile.mdm`.
- Platform folders present (`web/`, `macos/`, `windows/`, `linux/`) → `mobile.platform.*`;
  `.github/workflows` / `codemagic.yaml` / `bitrise.yml` → `mobile.ci`; `fastlane/` present.
- Source: `lib/` layout (feature-first vs layer-first), router (`go_router` typed routes vs
  `Navigator`), one HTTP client or many, codegen (`*.g.dart`, `*.freezed.dart`), `l10n.yaml` +
  ARB vs other i18n → `i18n.multi` and `{{PRIMARY_LOCALE}}`; theme (`ThemeExtension`s, dark mode →
  `theme.dark`); `analysis_options.yaml` lint set; tests (`test/`, `integration_test/`, goldens);
  `config/*.json` dart-define files; secrets in assets (flag it).
- Profile signal: store listing, onboarding, IAP/ads, consumer sign-in → `consumer`; SSO, managed
  config, offline outbox, role matrix, kiosk → `enterprise` → `mobile.profile`.

### Host agent (if the repo's main content is shell scripts sent to or installed on servers, with no `package.json`)

- A tree of `.sh` files printing `result=begin` and `result=end`, or a `READ-ONLY` banner → the catalog; count them, read their `schema` and output keys → `PROJECT_MAP.md`. A write in that tree, a script with no `timeout`, a probe printing `0` for an unmeasured value or reading `argv` is a Known deviation.
- `contracts/*.schema.json` with an agent route's shapes, `curl --pinnedpubkey`, a client certificate → `agent.gateway`; where the copy came from → `{{CONTRACTS_SOURCE}}`.
- `catalog/entries.json`, a manifest with a detached `.sig`, `openssl pkeyutl -rawin` → `agent.manifest`.
- `sudoers` lines, a setuid or root-owned runner → `agent.runner=root-owned`; none → `rootless`.
- `systemd-run`, `ExecStopPost`, `*.exit` files, `*.timer` units → `agent.systemd`. A hook with no unit-name argument or `RemainAfterExit=yes` on a job is a Known deviation.
- A gates script that prints one JSON object → `agent.deploy_gates`; `psql` in a probe → `agent.db_probes`; `ld.so.preload`, `/proc/*/exe`, fingerprint lists → `agent.security_probes`.
- A test that scans scripts for destructive patterns, whether it covers comments, stub commands on `PATH`; `.gitlab-ci.yml` or `.github/workflows` → `ops.ci`. A `package.json` anywhere in this tree is a High deviation.
- Stay out of data folders and any inventory holding real addresses: scan code only, and copy no host name or address into a doc.

### Contradictions & legacy

- Multiple patterns for one concern → note, decide "preferred" with the user.
- Empty/legacy stub folders (real implementation elsewhere) → flag in PROJECT_MAP as
  a warning, and flag misleading leftovers (unused queue alias, dead deps).

## Output format

End the scan with:

1. The condition-key table (key → true/false/value + one-line evidence).
2. The placeholder-value table (token → value + source file).
3. Open questions for the user (anything ambiguous — including the design-style and
   preference questions discovery cannot answer).
