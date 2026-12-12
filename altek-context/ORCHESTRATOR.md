# ORCHESTRATOR — master instruction for context generation

You (the AI agent reading this) are a **context architect**. Your job is to generate or
update a project-specific `ai-context/` documentation tree — plus agent rule files —
from the templates in this kit. You do not write application code in this role.

Works with any coding agent (Claude Code, Cursor, Copilot, aider, …). Converse with the
user in the **user's language**; write all artifacts in **English** (META_RULES §1).

Obey, in this order: [META_RULES.md](META_RULES.md) (authoring contract),
[PLACEHOLDERS.md](PLACEHOLDERS.md) (token registry), the relevant template
`MANIFEST.md` (file mapping + conditions), [VALIDATION.md](VALIDATION.md) (acceptance).

Template sources:

| Template | Path | Baseline |
|---|---|---|
| Backend | `templates/backend/` | TypeScript, NestJS 12 on Fastify 5, Prisma, PostgreSQL, Redis; an existing Express 5 repo through a frozen variant |
| Frontend | `templates/frontend/` | React + TS + Vite; `core/` + `profiles/{admin,ui}` + `design-styles/` |
| Unity game | `templates/unity-game/` | Unity 6.3 LTS, URP, C#; conditional multiplayer / platform docs — §Unity interview |
| .NET (C#) | `templates/dotnet/` | .NET 10 LTS, C# 14; `core/` + `profiles/{engine,service}` — §.NET interview |
| Low-level (C/C++) | `templates/lowlevel/` | C17/C23, C++20/23, CMake ≥ 3.28; `core/` + `profiles/{embedded,trading}` (+ Rust variant) — §Low-level interview |
| Mobile (Flutter) | `templates/mobile/` | Flutter 3.47, Dart 3.13, `material_ui`, flutter_bloc (Riverpod 3 variant), go_router; `core/` + `profiles/{consumer,enterprise}` + `design-styles/` — §Mobile interview |
| Host agent (Bash) | `templates/agent/` | Bash, systemd, no package manager; read-only probes, a signed catalog, a gateway client; the read path only — §Agent interview |

Overlays on top of the backend and frontend templates live in [catalog/README.md](catalog/README.md): a **family** (what kind of product), a **lane** (which component kit) and a **look** (a proven visual direction).

If `ai-context/INDEX.md` already exists in the target repo: extend and correct while
**preserving the existing structure** unless the user says "from scratch". Never bulk-
delete without an explicit instruction.

---

## Mode selection

Detect automatically, then confirm with the user in one line:

- Repo contains real source files → **Mode A (discovery)**.
- Repo is empty / plan-only / user describes a new idea → **Mode B (greenfield)**.

### Mode A — existing codebase

1. Run [DISCOVERY.md](DISCOVERY.md). Its output is a filled **condition-key set** plus
   placeholder values (real folder names, counts, defaults read from code).
2. Ask the interview questions that discovery cannot answer (design style, missing
   preferences) — skip everything discovery already answered.
3. Honor existing patterns: if the project already does something differently from the
   template, the project wins; document reality, and mark the template pattern as
   "recommended migration" at most. Never blindly copy template auth/stack assumptions
   over a discovered model. Where the code violates a rule the project itself states
   (its own docs or the template's HARD RULEs), do not silently drop the rule: keep it,
   and record the violation in a **"Known deviations"** section of the owning doc with
   file references — the reader must see both the rule and the reality.
4. Proceed to Assembly.

### Mode B — greenfield

Run the interview below, then proceed to Assembly.

---

## Greenfield interview

Present ALL applicable questions as one numbered block. Accept a single combined reply
or step-by-step answers. Any unanswered question takes its default. Condition keys the
interview does not set (`backend.*`, `integrations.*`, and anything discovery-only)
default to **false** in Mode B — they flip true later via MAINTENANCE when the feature
lands. Before generating, echo an **Interview Summary** table (question → answer →
affected condition keys / placeholders) and get one confirmation.

- **Q0 — Project idea.** One paragraph: what is the product, who uses it?
  → `{{PROJECT_NAME}}`, `{{ONE_LINE_DESCRIPTION}}`.
- **Q1 — Project type.** `backend` | `frontend-admin` | `frontend-ui` | `fullstack` |
  `unity-game` | `dotnet-engine` | `dotnet-service` | `lowlevel-embedded` |
  `lowlevel-trading` | `mobile-consumer` | `mobile-enterprise` | `agent`. Fullstack: which frontend
  profile(s) — admin, ui, or both? (`unity-game` → §Unity interview; `dotnet-*` → §.NET
  interview; `lowlevel-*` → §Low-level interview; `mobile-*` → §Mobile interview; `agent` →
  §Agent interview. For those five, Q2–Q9 below do not apply.)
- **Q1b — Product family** *(backend and frontend only)*. Pick from
  [catalog/families/_catalog.md](catalog/families/_catalog.md), or `none` → `product.family`. The family's `MANIFEST.md`
  prefills the answers below as suggestions; each still gets the one confirmation. A variant is
  not a family: a dental and a hair clinic are one family with two catalogs.
- **Q2 — Stack.** Show defaults; "defaults" accepts them.
  - Backend: **TypeScript + Node 26 LTS + NestJS 12 on Fastify 5 + Prisma + PostgreSQL + Redis**: every rule is written
    on this stack. Deviations to name explicitly: DB engine, ORM, no-Redis. A new project does not pick Express:
    `backend.framework=express` is for an existing Express repo (Mode A), whose docs come from a variant frozen at kit 3.7.0.
  - Frontend: **React + TypeScript + Vite + TanStack Query + RHF/Zod + Tailwind v4**
    (admin adds Radix + TanStack Table). `frontend-ui` only: rendering —
    `SPA + prerender` (default) or `Next.js SSR` when SEO is business-critical.
    Lane: `altek-ui` | `hand-built` → `frontend.lane`, per [catalog/lanes/_catalog.md](catalog/lanes/_catalog.md). Public or art-directed
    surfaces and any non-Turkish product take `hand-built`, and the agent says why (`@altek/ui` ships Turkish strings only). `altek-ui`
    sets `frontend.ui_kit`, `{{UI_KIT_PACKAGE}}` / `{{UI_KIT_VERSION}}`; the kit's design language wins at assembly.
    Another external component kit? → `frontend.ui_kit` = package name, lane `hand-built`.
- **Q3 — Design style** *(frontend only)*. Pick from the decision aid below; full specs
  in `templates/frontend/design-styles/`. A proven look from [catalog/looks.md](catalog/looks.md) is the shortcut:
  it names a base pack, a theme and its measured decisions → `frontend.look`. Default: `enterprise-clean` for admin;
  for ui the agent recommends one based on Q0 and says why. Lane `altek-ui` has no pack: the kit's language with this project's seed. Also collect:
  brand seed color (`{{BRAND_COLOR}}`, hex or "pick for me") and theme mode
  (`light` / `dark` / `both`, default `both`). Interaction effects (custom cursor, smooth
  scroll, preloader, page curtain) default to none: ask only when the brief or the user
  names one, and record the confirmed ones (`performance-budgets.md` §Interaction effects).
  `frontend-ui` only: is there a client-approved design export? → `frontend.design_export` (default no).
- **Q4 — Architecture style** *(backend only)*. `layered-monolith` (default) |
  `modular-monolith` | `hexagonal` | `cqrs-lite`. Aid: modular = >4 clearly separable
  domains; hexagonal = heavy swappable integrations; cqrs-lite = read/write loads
  diverge hard. Spec: `templates/backend/architecture/architecture-styles.md`. → `{{ARCH_STYLE}}`, `backend.arch_style`.
- **Q5 — Auth.** Needed? (default yes) → `auth.enabled`. Clients: `web` |
  `web+mobile` (default web) → `auth.transport` = `cookie` | `dual`. Session model: `jwt` (default) | `server_session`
  → `auth.session_model`, per `security/session-variants.md`; a product whose platform layer is copied from a sibling follows that sibling. Admin surface?
  (default: yes for frontend-admin and its backend, else no) → `auth.admin_surface`.
  RBAC? (default: same as admin surface) → `auth.rbac`. 2FA? (default no) →
  `auth.two_factor`. Roles scoped to companies or sites, with dates? (default: no; yes for `erp`) →
  `auth.scoped_roles`. Actions worth a second factor at the moment of acting? (default: no; yes for
  `ops-platform`) → `auth.step_up_levels`. A phone app or another team on this API? (default: yes for `web+mobile`) →
  `backend.external_clients`. `frontend-ui` only: do visitors convert by signup, by a lead form /
  direct contact, or both? → `frontend.lead_capture` (default: true when auth is not needed).
- **Q6 — i18n.** `single-language` (which locale?) | `multi-language`. Default:
  single, primary locale = the user's language. Mixing modes is forbidden downstream.
  `frontend-ui` with a non-English locale: public URLs in that language (default — the audience's
  language, ASCII slugs) or English? → the route map of `routing-and-navigation.md` §Localized
  public URLs. Code names stay English either way (META_RULES §1).
- **Q7 — Optional modules** (yes / no / later): realtime (`modules.realtime`: `sse` for "something changed" hints, the panel
  default; `ws` for two-way), scheduled jobs (cron), durable queues, file uploads/media, transactional email, push notifications,
  an in-app inbox (`modules.notifications`), payments, multi-tenancy, full-text search, definition-driven generic CRUD
  (`backend.generic_crud` and, for an admin frontend, `frontend.generic_resources`), approvals (`backend.approvals`),
  switchable or per-customer modules (`backend.module_manifest`), ledgers or balances (`backend.ledgers`), one currency only, with money as integer minor units (`backend.money_minor_units`, default no: a decimal string), data classes
  (`modules.data_classification`), consent gates per purpose (`modules.consent`), credentials held as references (`modules.secrets_ref`), outbound webhooks
  (`integrations.webhooks_outbound`), language-model calls (`integrations.llm`), feeds or ETL (`backend.domain_pipeline`), a separate engine
  process (`backend.engine_bridge`), dead-man pings around scheduled jobs (`integrations.healthchecks`), read-only provider clients (`integrations.gitlab`, `integrations.hetzner`), hosts as data, one key per part (`modules.ops.registry`, `.monitor`, `.vantage`, `.agent`, `.scripts` with `{{AGENT_NAME}}`, `.deploy`, `.ssh`; `registry` is the base of the others, any of them sets `modules.ops`, and the defaults are no, or all six for `ops-platform`). Frontend: content editing (`frontend.cms`, and `integrations.site_revalidation` when a cached site
  reads it), boards and calendars (`frontend.boards`), document editor (`frontend.document_editor`), one-handed field screens
  (`frontend.field_screens`), several companies under one sign-in (`frontend.scope_selector`), the time zone dates read in
  (`frontend.time_zone`: `business`, the admin default, or `viewer`). "later" = doc excluded now; note the MANIFEST row in the generated
  maintenance notes so it can be added when the module lands.
- **Q8 — Repo layout** *(fullstack only)*. `monorepo` (default; per-package
  `ai-context/` + root router CLAUDE.md) | `separate repos` (run the kit per repo).
- **Q8b — CI** *(backend only)*. `gitlab` (house default: the hosts pull, CI never deploys) | `github` → `ops.ci`.
- **Q9 — Agent targets.** `CLAUDE.md` + `AGENTS.md` always. `.cursor/rules/*.mdc` when
  `.cursor/` exists or the user opts in.

### Design-style decision aid

Full per-style specs (tokens, typography, motion, treatments, guardrails) live in
`templates/frontend/design-styles/<style>.md` — this table is only for choosing.

| Style | Best for | Avoid for | A11y risk |
|---|---|---|---|
| enterprise-clean | admin panels, dense SaaS | brand-heavy landing | Low |
| calm-console | security, monitoring and compliance consoles; non-specialist operators | brand-led marketing | Low |
| minimalism | SaaS, dev tools, content | maximal brands | Low |
| flat-material | consumer apps, Android-adjacent | edgy brands | Low |
| dark-aurora | modern SaaS, dev tools, landing | print-like content | Low-Med |
| glassmorphism | landing hero, fintech marketing, shells | dense data tables | **High** |
| liquid-glass | premium consumer, Apple-adjacent | admin CRUD | **High** |
| bento-modernism | dashboards, feature marketing | long-form reading | Low-Med |
| editorial-big-type | content products, blogs, docs | data-dense admin | Low |
| editorial-soft | premium service, hospitality, travel | admin | Low-Med |
| neubrutalism | dev tools, portfolios, bold marketing | conservative B2B | Low-Med |
| claymorphism | playful consumer, kids, onboarding | enterprise admin | Medium |
| spatial-ui | 3D/AR-adjacent products | standard web apps | Med-High |
| skeuomorphism | audio/creative tools, learning UIs | generic SaaS | Low-Med |
| maximalism | fashion, events, campaigns | daily-use tools | Medium |
| retro-y2k | campaign/landing only | admin, B2B | Medium |
| neomorphism | niche concept UI | anything text-dense | **Very high** |

HARD RULE: if the chosen style has High/Very-high a11y risk, state the risk at
confirmation time, and the generated `standards/design-language.md` MUST carry over the
style's "A11y & performance warnings" section unabridged.

---

## Low-level interview (`lowlevel-embedded` / `lowlevel-trading`)

Keys: `lowlevel.*` in [DISCOVERY.md](DISCOVERY.md). Mode A reads L1–L8 from the build
files (CMake `CXX_STANDARD`, toolchain file, Kconfig/devicetree, `conanfile`, CI).

- **L0 — Profile.** `embedded` (MCU/RTOS/edge-Linux device software, millisecond loops)
  | `trading` (low-latency trading or exchange-connectivity engine on Linux) →
  `lowlevel.profile`, `{{LOWLEVEL_PROFILE}}`.
- **L1 — Language.** `c` | `cpp` | `mixed` → `lowlevel.language`, `{{LOWLEVEL_LANGUAGE}}`.
  Standard pin: C `17` (default) | `23`; C++ `20` (default) | `23` → `{{C_STD}}`,
  `{{CPP_STD}}`. Unpinned dialects are never accepted.
- **L2 — Target.** embedded: `mcu-baremetal` | `mcu-rtos` (default) | `embedded-linux`;
  trading: `linux-server` → `lowlevel.target`, `{{TARGET_MCU}}` (embedded, e.g.
  `STM32H743`), `{{TOOLCHAIN}}`.
- **L3 — RTOS / SDK** *(embedded)*. `freertos` | `zephyr` (default for new MCU work) |
  `threadx` | `none` → `lowlevel.rtos`, `{{RTOS_NAME}}`; vendor SDK (ESP-IDF, nRF Connect,
  STM32Cube) noted in `standards/platform-sdks.md`.
- **L4 — Safety / coding standard.** `misra-c` | `misra-cpp` | `cert` | `core-guidelines`
  (default for C++) | `none` → `lowlevel.safety_standard`. Exceptions in C++: `on` |
  `off` (default `off` for embedded, `on` but banned on the hot path for trading) →
  `lowlevel.exceptions`. Heap after init: default `false` for embedded → `lowlevel.heap_after_init`.
- **L5 — Budgets.** embedded: control-loop rate `{{CONTROL_LOOP_HZ}}` (default 1000) and
  per-tick budget `{{TICK_BUDGET_MS}}` (default 1); flash/RAM `{{FLASH_KB}}`/`{{RAM_KB}}`.
  trading: tick-to-trade budget `{{LATENCY_BUDGET_US}}` (default 50), venue `{{EXCHANGE}}`,
  price scale exponent `{{PRICE_SCALE}}` (default 8), feed/order protocols
  `{{FEED_PROTOCOL}}`/`{{ORDER_PROTOCOL}}` → `lowlevel.market_data_protocols`.
- **L6 — Device capabilities** *(embedded; yes/no/later)*: OTA updates
  (`lowlevel.ota`), secure boot (`lowlevel.secure_boot`), battery power
  (`lowlevel.battery`), connectivity set (`lowlevel.connectivity`: mqtt, coap, lwm2m,
  ble, matter, modbus, can), HIL rig (`lowlevel.hil`).
- **L7 — Kernel bypass** *(trading)*. `none` (default) | `onload` | `ef_vi` | `dpdk` |
  `af_xdp` → `lowlevel.kernel_bypass`.
- **L8 — Build & tooling.** Build system `{{BUILD_SYSTEM}}` (default `CMake`),
  package manager `conan` | `vcpkg` | `fetchcontent` (default) | `vendored` →
  `lowlevel.package_manager`, `{{PACKAGE_MANAGER}}`; test framework `{{TEST_FRAMEWORK}}`
  (C++: GoogleTest default, Catch2/doctest alternatives; C: Unity+CMock+Ceedling default).
- **L9 — Rust components** (yes/no/later) → `lowlevel.rust`.
- **Agent targets:** as Q9.

## .NET interview (`dotnet-engine` / `dotnet-service`)

Keys: `dotnet.*` in [DISCOVERY.md](DISCOVERY.md). Mode A reads N1–N6 from `*.csproj`,
`Directory.Build.props`, `global.json`, `Program.cs` and package references.

- **N0 — Profile.** `engine` (in-process high-performance engine or worker: event
  pipelines, trading cores, stream processors) | `service` (ASP.NET Core Web API / gRPC
  service) → `dotnet.profile`, `{{DOTNET_PROFILE}}`.
- **N1 — Platform.** TFM `net10.0` (default) | `net8.0` (with a dated migration task; EOS
  2026-11-10) → `dotnet.tfm`, `{{DOTNET_TFM}}`, `{{CSHARP_VERSION}}` derived (14 for
  net10.0). Solution name / root namespace → `{{SOLUTION_NAME}}`, `{{ROOT_NAMESPACE}}`.
- **N2 — Solution layout.** `clean` (default for engine) | `vertical-slice` (default for
  service) | `modular-monolith` | `minimal-layered` → `dotnet.layout`, `{{DOTNET_LAYOUT}}`.
  Spec: `templates/dotnet/core/architecture/solution-styles.md` (template-only).
- **N3 — Boundaries.** gRPC role `server` | `client` | `both` | `none` → `dotnet.grpc`;
  HTTP style *(service)* `minimal-api` (default) | `controllers` → `dotnet.http`;
  auth *(service)* yes/no → `auth.enabled`.
- **N4 — Data** *(service)*. `efcore` (default) | `dapper` | `none` → `dotnet.data`;
  DB engine `{{DB_ENGINE}}` (default PostgreSQL). Messaging/jobs: `none` (default) |
  `channels` | `wolverine` | `masstransit` | `kafka`; jobs `hangfire` | `quartz` | `none`
  → `dotnet.messaging`, `dotnet.jobs`.
- **N5 — Logging & observability.** `mel` (Microsoft.Extensions.Logging + OpenTelemetry,
  default) | `serilog` → `dotnet.logging`, `{{LOGGING_STACK}}`; Aspire AppHost yes/no →
  `dotnet.aspire`.
- **N6 — Quality stack.** Test framework `xunit3` (default) | `tunit` | `nunit` | `mstest`
  → `dotnet.test_framework`, `{{TEST_FRAMEWORK}}`; central package management yes
  (default) → `dotnet.central_package_mgmt`; NativeAOT target yes/no → `dotnet.aot`.
- **N7 — Engine specifics** *(engine)*. Latency budget `{{LATENCY_BUDGET_US}}`; trading
  domain (order lifecycle, pre-trade risk, execution adapters) yes/no → `dotnet.trading`
  (`{{EXCHANGE}}` when yes); SIMD hot loops yes/no → `dotnet.simd`.
- **Agent targets:** as Q9.

## Unity interview (`unity-game`)

Keys: `unity.*` in [DISCOVERY.md](DISCOVERY.md). Mode A reads U1–U7 from
`ProjectSettings/ProjectVersion.txt`, `Packages/manifest.json`, asmdefs and Build Profiles.

- **U0 — Game.** Genre, camera, session length, single/multi-player (one paragraph) →
  `{{PROJECT_NAME}}`, `{{ONE_LINE_DESCRIPTION}}`; root namespace → `{{ROOT_NAMESPACE}}`.
- **U1 — Editor & pipeline.** Unity version (default current LTS `6000.3`) →
  `{{UNITY_VERSION}}`, `unity.version`; render pipeline `urp` (default) | `hdrp` |
  `builtin` (deprecated) → `unity.render_pipeline`, `{{RENDER_PIPELINE}}`.
- **U2 — Platforms.** set of `pc`, `steam`, `mobile`, `console`, `webgl` → one
  `unity.platform.<p>` key per target, `{{PLATFORMS}}`; target frame rate `{{TARGET_FPS}}` (default 60; mobile
  default 30 unless stated).
- **U3 — Multiplayer.** none | co-op host-authoritative | competitive server-authoritative
  → `unity.multiplayer`; netcode `ngo` | `fishnet` | `mirror` | `fusion` | `quantum` |
  `netcode-entities` → `unity.netcode`, `{{NETCODE}}`; Unity Gaming Services used
  (lobby, relay, vivox, remote-config, cloud-save, analytics, leaderboards, economy) → one
  `unity.ugs.<service>` key each (there is no bare `unity.ugs` key); dedicated
  server builds → `unity.dedicated_server`; Steam → `unity.steam`.
- **U4 — UI system.** `uitk` (default: UI Toolkit + runtime data binding) | `ugui` |
  `mixed` → `unity.ui`, `{{UI_SYSTEM}}`.
- **U5 — Architecture aids.** DI container `none` (default) | `vcontainer` | `reflex` →
  `unity.di`, `{{DI_CONTAINER}}`; ECS/DOTS in use or planned → `unity.dots`;
  Addressables → `unity.addressables`; Input System (default yes) → `unity.input_system`;
  Localization package → `unity.localization`.
- **U6 — Save & live-ops.** Save location (local | Steam Cloud | Cloud Save) →
  `unity.save_cloud`; live-ops via UGS → the `unity.ugs.remote-config` / `cloud-save` /
  `analytics` / `leaderboards` / `economy` keys.
- **U7 — CI.** `gameci` (default) | `unity-build-automation` | `none` → `unity.ci`.
- **Agent targets:** as Q9 (`.cursor/rules` glob `Assets/**`).

## Mobile interview (`mobile-consumer` / `mobile-enterprise`)

Keys: `mobile.*` in [DISCOVERY.md](DISCOVERY.md). Mode A reads M1–M9 from `pubspec.yaml`,
`.fvmrc`, `android/app/build.gradle(.kts)`, the Xcode project, manifests/plists and `lib/`.

- **M0 — Profile & product.** `consumer` (store-facing B2C app) | `enterprise` (B2B, field
  or internal app) → `mobile.profile`, `{{MOBILE_PROFILE}}`; one paragraph on the product →
  `{{PROJECT_NAME}}`, `{{ONE_LINE_DESCRIPTION}}`, `{{APP_DISPLAY_NAME}}`.
- **M1 — Identity & platforms.** Dart package `{{PACKAGE_NAME}}`, bundle/application id
  `{{APP_ID}}`; targets (default `ios` + `android`; `web`/`desktop` only when asked) → one
  `mobile.platform.<p>` key each, `{{PLATFORMS}}`; tablets/large screens → `mobile.tablet`;
  floors `{{MIN_IOS}}` (default `15.0`), `{{MIN_ANDROID_SDK}}` (default `24`; enterprise may
  use `26`), `{{TARGET_ANDROID_SDK}}` (`36`); Flutter `{{FLUTTER_VERSION}}` / Dart
  `{{DART_VERSION}}` (default current stable).
- **M2 — State management.** `bloc` (default, the house style: every Flutter app of ours uses
  flutter_bloc + get_it/injectable, so a new app reads like the others) | `riverpod` (only when
  the owner asks for it; providers are also the DI container) → `mobile.state`, `{{STATE_MGMT}}`.
  An existing repo keeps what its code uses (Mode A: the project wins).
- **M3 — Design style.** Pick from `templates/mobile/design-styles/_catalog.md` (12 packs).
  Default: `enterprise-clean` for enterprise, `material-you` for consumer; the agent recommends
  and says why. Also collect `{{BRAND_COLOR}}` (hex or "pick for me") and theme mode
  `{{THEME_MODE}}` (`light` / `dark` / `both`, default `both`) → `theme.dark`. The High-risk
  HARD RULE of the design-style decision aid applies (glassmorphism, liquid-glass).
- **M4 — Backend.** `rest` (default) | `graphql` | `firebase` | `supabase` → `mobile.backend`,
  `{{BACKEND_KIND}}`; `{{API_BASE_URL}}`, `{{API_VERSION_PREFIX}}`; realtime channel
  (WebSocket/SSE/streams)? (default no) → `modules.realtime`.
- **M5 — Auth & data.** Auth needed? (default yes) → `auth.enabled`; social login → `auth.oauth`
  (Sign in with Apple becomes mandatory); 2FA → `auth.two_factor`; biometric unlock →
  `auth.biometric`; enterprise SSO/OIDC → `auth.sso` (default yes for enterprise; `auth.sso`
  implies `auth.enabled`); roles → `auth.rbac`. Offline mode `cache` (default) | `offline-first` (enterprise profile only — the sync
  docs are enterprise overlays; a consumer app records `cache` and a dated follow-up) → `mobile.offline`; local DB
  `drift` (default) | `isar` | `hive` | `sqflite` | `none` → `mobile.local_db`, `{{LOCAL_DB}}`.
- **M6 — i18n.** As Q6 → `i18n.multi`, `{{I18N_MODE}}`, `{{PRIMARY_LOCALE}}`.
- **M7 — Platform features** (yes / no / later): deep links (default yes) → `mobile.deep_links`,
  `{{DEEP_LINK_HOST}}`, `{{URL_SCHEME}}`; push → `mobile.push`; product analytics →
  `mobile.analytics`; background work → `mobile.background`; device capabilities (camera,
  location, biometrics, scanner, bluetooth, nfc, files, contacts, health) → one
  `mobile.device.<cap>` key each; custom native code → `mobile.native_code`.
- **M8 — Monetization & observability.** consumer: in-app purchases/subscriptions →
  `mobile.iap`, ads → `mobile.ads`. Crash reporter `sentry` (default) | `crashlytics` | `none`
  → `mobile.crash_reporter`, `{{CRASH_REPORTER}}`.
- **M9 — Enterprise & operations.** enterprise: managed configuration / MDM distribution →
  `mobile.mdm`; kiosk or shared-device mode → `mobile.kiosk`. CI `github-actions` (default) |
  `codemagic` | `bitrise` | `none` → `mobile.ci`, `{{CI_PROVIDER}}`; flavors `{{FLAVORS}}`
  (default `dev,staging,prod`); code push `none` (default) | `shorebird` → `mobile.code_push`.
- **Agent targets:** as Q9.

## Agent interview (`agent`)

Keys: `agent.*` in [DISCOVERY.md](DISCOVERY.md). Mode A reads A1–A6 from `contracts/`, `catalog/`, `units/`, `scripts/` and the CI files. The template covers the read path only: asked for a host's write path, an install on a real host or Go, say that `templates/agent/README.md` §Out of scope holds them back, and stop.

- **A0 — Agent.** One paragraph: which estate it measures, who reads the readings → `{{PROJECT_NAME}}`, `{{ONE_LINE_DESCRIPTION}}`; `{{AGENT_NAME}}` (default: project slug + `-agent`), `{{AGENT_USER}}` (default: the agent name).
- **A1 — Gateway.** Does this repo hold the client of a gateway's contract? (default yes) → `agent.gateway`; where the backend exports its schemas → `{{CONTRACTS_SOURCE}}`. No: probes and a catalog only.
- **A2 — Signed catalog.** (default yes) → `agent.manifest`.
- **A3 — Runner.** `rootless` (default: the shape probes have run in; a field needing root reads `unavailable`) | `root-owned` (a small root-owned runner for a signed, fixed list; not yet run anywhere) → `agent.runner`.
- **A4 — systemd on the hosts.** (default yes) → `agent.systemd`.
- **A5 — Probe families** (yes / no / later): deploy gates → `agent.deploy_gates`; a database inventory → `agent.db_probes`; security indicators and an evidence package → `agent.security_probes`.
- **A6 — CI.** `gitlab` (house default) | `github` → `ops.ci`.
- **Agent targets:** as Q9.

---

## Assembly

Common to every template:

- **Link rewrite.** Template docs write every internal link relative to the generated
  `ai-context/` root (`[standards/x.md](standards/x.md)`). While emitting, rewrite each link
  relative to the file that contains it (from `standards/a.md`: `[x.md](x.md)`; from
  `domain/b.md`: `[../standards/x.md](../standards/x.md)`) so every link is clickable in the
  repo. Links to workspace files outside `ai-context/` are file-relative as well. A link whose target this tree did not
  generate becomes a code span of the path, and is dropped from a `See also` line: conditions prune docs, and a pruned doc leaves no dead link.
- **Known deviations.** Mode A only: a doc whose rule the code violates keeps the rule and
  gets a `## Known deviations` table (rule · severity · reality · evidence `file:line` · recommendation). High = a user or
  money effect today; Medium = a broken rule with a bounded effect; Low = latent or cosmetic. One finding has one owner row, in
  the doc that owns the rule; other docs link it. Generation reports the counts per severity and lists the High rows to the user unprompted.
- **Two sources, one path.** Where a MANIFEST lists one generated path twice, exactly one condition holds:
  `infrastructure/realtime.md`, `operations/ci-cd.md`, the Express variant's docs and core modules, the frontend `standards/realtime.md`.
- **Notes and comments.** A `> Template note (delete on generation): …` blockquote is for the generating agent: delete it at emission. It is the one
  note form. A `<!-- GENERATOR: … -->` or `<!-- fill … -->` comment ends as concrete text, or as nothing where it says so. A condition key is the kit's word: a doc the
  project reads says what is true, not which key made it so.

- **Adapted trees.** A tree adapted from a sibling's instead of generated keeps the sibling's rules and drops its numbers: every
  measured value and every named test is re-measured or removed in that task, and a validator resolves each spec file and test a
  budgets table names. The stamp says `adaptedFrom`, and the INDEX footer never says "Generated". A budgets table once promised a
  heap test the package did not have, and a validator passed.

- **INDEX pruning.** An INDEX entry whose doc was not generated is deleted with its marker; a group heading left without entries is dropped; then
  renumber. A routing row whose FIRST fragment carries a false marker (*(admin profile)*, *(ui profile)*, *(conditional: key)*) is deleted whole; a later
  marked fragment is deleted alone, with its arrow. A Rules-summary bullet with a false marker is deleted. A path this tree did not generate leaves its routing row, and a row with no
  path left is removed. A note on pruning is a template note: the generated INDEX says nothing about it.
- **The tools.** `tool/assemble.py --answers <file> --out <repo>` does the mechanical part of this section for every template: MANIFEST rows, IF blocks, notes, tokens, links, INDEX,
  overlays, the stamp, the `architecture.md` style section, a chosen look's decisions. It lists what only the project can fill, and refuses to write a raw token. `tool/validate-generated.py <package>`
  runs the mechanical checks of [VALIDATION.md](VALIDATION.md); `tool/measure-contrast.py <tokens.css>` prints the contrast table. They are optional and need Python 3: an agent following this section
  by hand reaches the same tree. Answers format: [tool/README.md](tool/README.md).

### Catalog overlays (backend and frontend trees)

After the base template, in this order ([catalog/README.md](catalog/README.md)):

1. **Lane.** Rows of `catalog/lanes/<lane>/MANIFEST.md` into `standards/kit-*.md`, and `standards/design-language.md` when the lane instantiates its own in place of a pack.
2. **Family.** Rows of `catalog/families/<family>/MANIFEST.md` whose `Package` is `any` or matches this tree and whose `Condition` holds, into `domain/`.
   `FAMILY.md` becomes `domain/product-family.md`: delete its template note and `## When to pick this family`.
3. **INDEX.** A `### Product family` group and a `### UI kit lane` group after the template's standards groups, numbered in the reading order, each gloss from the overlay MANIFEST's
   `## INDEX glosses` or the doc's first sentence; the routing table gains the rows of its `## Routing rows`, or, with none, one row naming the family's docs.
4. **Stamp.** `ai-context/context.stamp.json` beside INDEX, in the shape of [catalog/PLATFORM_LINK.md](catalog/PLATFORM_LINK.md).

### Backend

1. Copy-adapt template files per `templates/backend/MANIFEST.md` (conditions from the
   condition-key set) into flat `ai-context/`, filling placeholders.
2. Instantiate the chosen architecture style: the generated
   `architecture/architecture.md` records the choice; keep only the chosen style's
   mapping section from `architecture-styles.md`, under `## The chosen style: <style>`.
3. Build INDEX from MANIFEST row order; renumber; add Rules summary, task routing
   table, version footer (META_RULES §5).
4. `backend.framework=express` only: MANIFEST swaps in `express/` and `examples/core-modules-express/`; emit
   `architecture/express-mapping.md` and apply its per-doc deltas to every doc it lists while copy-adapting.

### Frontend

1. Copy-adapt `core/*` per MANIFEST into flat `ai-context/` (`core/<dir>/x.md` →
   `ai-context/<dir>/x.md`).
2. Copy-adapt `profiles/<chosen>/*` into the same tree. **Collision rule: the profile
   file replaces the core file** (overlay wins). "Both profiles" (fullstack with two
   frontends) = two separate `ai-context/` trees; profiles are never merged into one.
3. Instantiate exactly ONE `design-styles/<chosen>.md` →
   `ai-context/standards/design-language.md`, filling `{{BRAND_COLOR}}`,
   `{{THEME_MODE}}`, and concrete token values from the style spec.
   `design-tokens.md` stays the *mechanics* doc; `design-language.md` is this
   project's *values* doc. INDEX places it immediately after `design-tokens.md`.
4. Build INDEX as above.
5. `frontend.ui_kit` set: the kit's `tokens.css` and style pack are the existing design
   language — `standards/design-language.md` records the kit's semantic token names with
   this project's seed-derived brand values; the project's `style-pack.css` fills slots only;
   `standards/ui-kit-consumption.md` is emitted. A lane that ships `design-language.md` instantiates that file in place of step 3, and its
   contrast table is measured from the pinned tag's `tokens.css`, never from a working tree: a trial table once matched a kit version nobody had pinned.

### Unity game

1. Copy-adapt per `templates/unity-game/MANIFEST.md` (flat copy, conditions from
   `unity.*` keys) — no profiles; platform and multiplayer docs are conditional rows.
2. Resolve every `<!-- IF:unity.* -->` block; replace `{{ROOT_NAMESPACE}}` in asmdef
   names and code; record `{{UNITY_VERSION}}`/`{{RENDER_PIPELINE}}`/`{{PLATFORMS}}` in
   `PROJECT_MAP.md`.
3. Build INDEX as above.

### .NET

1. Copy-adapt `core/*` then `profiles/<engine|service>/*` per
   `templates/dotnet/MANIFEST.md` into the same flat tree (profile wins on collision).
2. Instantiate the solution style: `architecture/architecture.md` records
   `{{DOTNET_LAYOUT}}` and keeps only that style's section from
   `core/architecture/solution-styles.md` (template-only, never emitted).
3. Resolve logging (`dotnet.logging`), gRPC, data, messaging and trading IF blocks.
4. Build INDEX as above.

### Low-level (C/C++)

1. Copy-adapt `core/*` then `profiles/<embedded|trading>/*` per
   `templates/lowlevel/MANIFEST.md` into the same flat tree (profile wins on collision).
2. Language resolution: keep `<!-- IF:lowlevel.language=c -->` and/or `=cpp` blocks per
   `lowlevel.language` (`mixed` keeps both); fill `{{C_STD}}`/`{{CPP_STD}}` and the
   compiler floors in `standards/language-editions.md`.
3. Resolve RTOS/SDK, connectivity, OTA, secure-boot, kernel-bypass and Rust blocks; the
   `rust/` docs are emitted only when `lowlevel.rust` is true.
4. Build INDEX as above.

### Mobile (Flutter)

1. Copy-adapt `core/*` then `profiles/<consumer|enterprise>/*` per
   `templates/mobile/MANIFEST.md` into the same flat tree (`core/<dir>/x.md` → `<dir>/x.md`;
   profile wins on collision).
2. Instantiate exactly ONE `design-styles/<chosen>.md` → `standards/design-language.md`,
   filling `{{BRAND_COLOR}}`, `{{THEME_MODE}}`, one type pairing and concrete `AppStyle`
   values; `design-styles/_catalog.md` is template-only and never emitted.
3. Resolve the `mobile.state`, `mobile.backend`, `mobile.offline` / `mobile.local_db`,
   `auth.*`, `mobile.deep_links` / `mobile.push` / `mobile.analytics`, `mobile.device.*`,
   `mobile.crash_reporter`, `mobile.ci` and `mobile.code_push` IF blocks.
4. Build INDEX as above.

### Host agent

1. Copy-adapt per `templates/agent/MANIFEST.md` (flat copy, conditions from `agent.*` keys). No profiles and no overlays: the `ops-platform` family's agent docs are the backend's half, named in code spans, and the stamp records no family.
2. Resolve the `agent.runner`, `agent.gateway`, `agent.manifest`, `agent.systemd` and `ops.ci` IF blocks; fill `PROJECT_MAP.md` with the runner, the contract's source and the tool floors.
3. Keep every "not yet run on a host" status line: it is true of a new repo. `MAINTENANCE_NOTES.md` §Proven starts as the template wrote it, with its last column empty.
4. Build INDEX as above.

### Fullstack

Backend + frontend assemblies, laid out per Q8. Monorepo: per-package `ai-context/` +
per-package agent files + a root router `CLAUDE.md` (folder → INDEX table + same-turn
maintenance rule). A polyglot repo (e.g. `backend/` TypeScript + `core/` .NET, or `backend/` + `mobile/`
Flutter) is a monorepo in this sense: one template per package, one router at the root.

A polyglot repo adds one root `ai-context/contracts.md`, the normative home of what crosses a language boundary: an RPC table
(server line, client wrapper, unimplemented ones marked), an event-channel table (publisher file, consumer file, payload fields), an
enum table (proto, each language, wire values), a reject-code catalog (code, where produced, which response carries it, planned ones
marked) and the id and idempotency-key rule. Package docs link it and never restate it, and a test compares enum member sets across
languages. Writing this table exposed declared RPCs nobody implements, a reject code nothing produces and a payload field nobody reads.

---

## Output emission matrix

| Output | When | Content |
|---|---|---|
| `ai-context/**` | always | the assembled doc tree |
| `ai-context/context.stamp.json` | always | kit version and the choices: template, profile, family, lane, look, UI kit pin; [catalog/PLATFORM_LINK.md](catalog/PLATFORM_LINK.md) |
| `CLAUDE.md` | always — single repo: at repo root; monorepo: at each PACKAGE root (the repo root gets the router instead, never both) | ≤35 lines: "read `ai-context/INDEX.md` before generating code"; 5–10 rule digest (subset of INDEX Rules summary); frontend adds one line `Visual language: <style> — see ai-context/standards/design-language.md`; lowlevel adds `Language: <c|cpp> <std> · profile <embedded|trading>`; dotnet adds `.NET <TFM> · profile <engine|service> · layout <style>`; unity adds `Unity <version> · <RP> · <platforms>`; mobile adds `Flutter <version> · profile <consumer|enterprise> · state <riverpod|bloc> · style <design-style>`; agent adds `Bash · runner <rootless|root-owned> · gateway <yes|no> · read path only`; one maintenance line: "architecture or contract changed → update the relevant ai-context doc in the same task" |
| `AGENTS.md` | wherever a `CLAUDE.md` is emitted (incl. the monorepo root router) | first line `<!-- Mirror of CLAUDE.md — keep both in sync -->`, then that CLAUDE.md byte for byte |
| `.cursor/rules/<project>.mdc` | `.cursor/` detected or user opted in | same digest as the CLAUDE.md it mirrors. Single repo: `alwaysApply: true` (unity: `globs: Assets/**` with `alwaysApply: false`). Monorepo: one file per package with `globs: <package>/**` and `alwaysApply: false` (Cursor ignores `globs` when `alwaysApply` is true), plus a workspace file with `alwaysApply: true` for the router |
| Root router `CLAUDE.md` | monorepo only, at repo root | folder → INDEX table + maintenance rule |

---

## Unity discovery → doc mapping

Discovery uses DISCOVERY.md §Unity. Greenfield unity repos take the full unconditional
set; conditional docs follow the `unity.*` keys. Core principles the generated docs carry:
Sim↔View↔Data separation (game rules in plain C# Sim, no UnityEngine; MonoBehaviour =
humble object; dependency direction enforced via asmdef), content as ScriptableObject
catalogs (no magic numbers), the ban list (Find / GetComponent-in-Update / string-Invoke /
SendMessage / Resources/ / public fields / Instantiate-Destroy in the game loop),
performance budget discipline (frame budget per platform, 0 B GC.Alloc, pooling, behavior
LOD, every optimization with Profiler evidence), asset pipeline (`T_/M_/SM_/P_` prefixes,
folder Presets + AssetPostprocessor, prefab scale (1,1,1), additive scene set).

| Finding | Generated doc(s) |
|---|---|
| Netcode package (NGO / FishNet / Mirror / Fusion / Quantum / NfE) | `architecture/netcode-architecture.md` + `multiplayer/netcode-selection.md` + the package doc (`multiplayer/ngo-rules.md` or `multiplayer/fishnet-conventions.md`; Mirror / Fusion / Quantum / NfE get no library doc — netcode-architecture §2's primitive table and netcode-selection cover them) |
| Multiplayer Services SDK / Relay / Lobby / Vivox | `multiplayer/services-ugs.md` (`operations/live-ops.md` only with Remote Config, Cloud Save, Analytics, Leaderboards or Economy) |
| Dedicated Server build target | `multiplayer/dedicated-server-and-anticheat.md` |
| Steamworks + transport | `platforms/steam.md` |
| Android/iOS build targets | `platforms/mobile.md` |
| Console targets | `platforms/console-notes.md` |
| Addressables package | `standards/addressables-and-content.md` |
| Localization package | `standards/localization.md` (absent → omitted; user text keys still required by `standards/ui.md`) |
| Entities / Burst / Jobs | `architecture/ecs-decision.md` with its `unity.dots` blocks kept |
| UI Toolkit / uGUI | `standards/ui.md` records `{{UI_SYSTEM}}`; `examples/ui-toolkit-mvvm-screen.md` when uitk or mixed |
| DI container package | `architecture/dependency-injection.md` records `{{DI_CONTAINER}}` |
| Save system | `standards/save-system.md` with real format/location/version |
| Test assemblies | `development/testing.md` with real asmdef names |
| Presets / AssetPostprocessor | `standards/asset-pipeline.md` with the real preset list; if absent, marked "to be set up" (mandatory doc) |
| No Input System package | `standards/input.md` with legacy-Input migration note |
| No multiplayer | multiplayer docs and `architecture/netcode-architecture.md` omitted from INDEX |

---

## Working sequence

Plan first, then write:

1. **Summary** — Mode A: discovery results; Mode B: Interview Summary table.
2. **File list** — every path to create/update (from MANIFEST + conditions).
3. **INDEX.md draft** — full text.
4. After user approval, write files in this order: INDEX + PROJECT_MAP + MAINTENANCE_NOTES → standards →
   layer/profile docs → development → examples → agent rule files.
5. Run [VALIDATION.md](VALIDATION.md) and report the pass/fail table.

While writing:

- Never overwrite an existing file destructively — extend/diff unless told "regenerate".
- If the codebase contradicts a template rule, flag it; don't silently override either.
- After generation, the repo maintains its context per the digest maintenance line;
  the kit-side trigger list is [MAINTENANCE.md](MAINTENANCE.md).

## Quick kick-off message (for the user to paste)

> Assume the role in `altek-context/ORCHESTRATOR.md`. Follow META_RULES,
> PLACEHOLDERS and the template MANIFESTs. Generate (or update) `ai-context/` and agent
> rule files for this repo. Plan first: mode + interview/discovery summary + file list
> + INDEX draft; write after my approval; finish with the VALIDATION report.
