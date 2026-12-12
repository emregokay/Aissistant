# altek-context — AI context generation kit

**v3.12.0** · Drop this folder into any repo, point an AI coding agent at
[ORCHESTRATOR.md](ORCHESTRATOR.md), and it generates a project-specific `ai-context/`
rulebook (plus `CLAUDE.md` / `AGENTS.md` / optional Cursor rules) that governs all
future code generation in that repo.

## When to use

- **New project (greenfield):** the agent interviews you (project type, stack, design
  style, architecture style, auth, optional modules — or the language/profile questions
  of the low-level, .NET, Unity, Flutter mobile and host agent templates) and generates an enterprise-grade context
  tree from the templates.
- **Existing repo:** the agent scans the code ([DISCOVERY.md](DISCOVERY.md)) and
  generates context that documents *reality* — real folders, real patterns, real
  defaults — and records where the code deviates from its own rules.

## Usage (3 steps)

1. Put the kit into the target repo with `git archive` (or open this repo):
   `git -C <kit> archive --prefix=altek-context/ HEAD | tar -x -C <target-repo>`. A plain copy also carries `fleet/` and
   `knowledge/`, which never leave the kit: delete both from a copied kit.
2. Paste the kick-off message from the bottom of [ORCHESTRATOR.md](ORCHESTRATOR.md)
   into your agent. It plans first: interview/discovery summary + file list + INDEX
   draft.
3. Approve; the agent writes the files and finishes with the
   [VALIDATION.md](VALIDATION.md) pass/fail report. With Python 3 the agent can use [tool/assemble.py](tool/assemble.py) for the mechanical part ([tool/README.md](tool/README.md)).

## Templates

| Template | For | Highlights |
|---|---|---|
| [templates/backend/](templates/backend/README.md) | TypeScript APIs & services | TypeScript strict, NestJS 12 on Fastify 5 with its own core modules (Express 5 only as a frozen variant for an existing repo), Prisma, Zod v4, layered/modular/hexagonal/CQRS-lite styles, session variants and dual-transport auth, scoped dated roles, step-up by risk level, tamper-evident audit chain, per-process database roles proven by probes, fence tests, approval chain, state machines, status vocabulary, outbound client, read-only GitLab and Hetzner clients, dead-man pings, webhooks, payments, lead intake, inbox, attachments, internal controls, list-query contract, generic CRUD pattern, OpenAPI, GitLab or GitHub CI, backups and security operations, observability, maintenance notes |
| [templates/frontend/](templates/frontend/README.md) | Admin panels & client UIs | Shared core + `admin`/`ui` profiles, 17 selectable design styles, state vocabulary, measured skeleton frame, write safety, versioned writes, personal data on screen, anchored layers, browser proof, external UI-kit consumption contract; admin profile adds honest data, critical actions, table and chart behaviours, one Home of gated blocks, access on screen, keyboard and palette, trash and restore, approval inbox, content editor, boards, field screens, contract fences, sample-data mode, scenario matrix; ui profile adds public rendering, reveal and motion, lead forms, multilingual, CMS-driven pages; maintenance notes |
| [templates/dotnet/](templates/dotnet/README.md) | C# / .NET 10 engines and services | `core` + `engine` (hot path, channels, GC/runtime, latency measurement, state machines; optional trading domain) / `service` (minimal APIs, ProblemDetails, OpenAPI, EF Core/Dapper, traffic controls) profiles; analyzers, xUnit v3 on MTP, OpenTelemetry, containers |
| [templates/lowlevel/](templates/lowlevel/README.md) | C / C++ (Rust variant) systems | `core` (language pins, MISRA/CERT/Core Guidelines map, error values, UB and buffer safety, lock-free concurrency, cache layout, modular C/C++, functional style, CMake, hardening flags, sanitizers, fuzzing, CI) + `embedded` (RTOS/ISR, memory, timing budgets, watchdog, OTA, secure boot, IoT security, protocols, HIL) / `trading` (sequencer architecture, order lifecycle, pre-trade risk, market data, protocols, fixed-point numerics, hot path, latency budgets, Linux tuning, regulation) profiles |
| [templates/mobile/](templates/mobile/README.md) | Flutter 3.47 iOS/Android apps | `core` + `consumer`/`enterprise` profiles + 12 design styles; MVVM per the official Flutter architecture guide, flutter_bloc (Riverpod 3 variant), go_router typed routes and deep links, one `ApiClient`, freezed DTOs, Drift/offline-first, `ThemeData` + `AppStyle` tokens, `App*` widget catalog, skeleton/empty/error discipline, OWASP MASVS security, performance budgets, gen-l10n, flavors, CI/CD and store compliance, push/analytics/IAP as conditional docs |
| [templates/unity-game/](templates/unity-game/README.md) | Unity 6.3 LTS games | Sim↔View↔Data layering, DI decision, UI Toolkit/uGUI decision, ECS decision, SO content, performance (URP fast path, GC, pooling), asset pipeline, save/localization/accessibility, conditional multiplayer (NGO/FishNet/services), platform docs (Steam, mobile, console), CI and live-ops |
| [templates/agent/](templates/agent/README.md) | Host-side pull agents, in Bash | The read path only: outbound-only pull model, no package manager, read-only probes with a measured trap catalog, `NA` and never 0, a scanner that also scans comments, stub-command tests, a signed manifest, the exit file measured on systemd, a client of a gateway's JSON Schemas (not yet run on a host), hardened timers. The write path, installing on a host and Go stay out, and it says so |

## Catalog

`templates/` knows how to build a panel or a backend. [catalog/](catalog/README.md) knows what an ERP needs that a store does not. Choose independently:

| Axis | Values |
|---|---|
| [Family](catalog/families/_catalog.md): what kind of product | `erp`, `ops-platform`, `ecommerce`, `health-tourism`, `crm`, `travel-agency`, `recruiting`, `corporate-site`, `session-studio`, `brand-showcase`, `none` |
| [Lane](catalog/lanes/_catalog.md): which component kit | `altek-ui`, `hand-built` |
| [Look](catalog/looks.md): a proven visual direction | `control-room`, `quiet-enterprise`, `warm-console`, `near-mono-retail`, `editorial-precision`, `magazine-hospitality`, `civic-dense`, `dark-gallery` |

Every generated repo records its choices in `ai-context/context.stamp.json`; [catalog/registry.json](catalog/registry.json) lists the estate; [catalog/PLATFORM_LINK.md](catalog/PLATFORM_LINK.md) is what altekcs-platform will read, read-only.

## Kit-side folders

Neither is a template and neither reaches a generated repo ([META_RULES.md](META_RULES.md) §7).

| Folder | What | Language |
|---|---|---|
| [knowledge/](knowledge/README.md) | Sourced research behind design decisions: cryptography and vaults, authorization, database access, delivery pipelines, host hardening, data-protection law | English, anonymous |
| [fleet/](fleet/README.md) | Our own hosts: the measured structure of each, the server record, how to measure again | Turkish, private |

## Keeping the kit fed

A project writes rules the kit lacks; [SYNC.md](SYNC.md) moves them up so the next project starts with them. `tool/harvest.sh` shows what changed since each project's last harvest.

## Root files

| File | Job |
|---|---|
| [ORCHESTRATOR.md](ORCHESTRATOR.md) | The master instruction: modes, interviews, assembly, outputs |
| [DISCOVERY.md](DISCOVERY.md) | Existing-repo scan → condition keys + placeholder values |
| [META_RULES.md](META_RULES.md) | Authoring contract: language, length caps, tone, INDEX contract |
| [PLACEHOLDERS.md](PLACEHOLDERS.md) | Token registry (`{{…}}`) + block-conditional syntax |
| [VALIDATION.md](VALIDATION.md) | Acceptance checklist the agent must pass before "done" |
| [MAINTENANCE.md](MAINTENANCE.md) | Post-generation sync triggers + kit upgrade path |
| [SYNC.md](SYNC.md) | Project → kit: what moves up, the porting gate, the candidate format |
| [CHANGELOG.md](CHANGELOG.md) | Kit versions (stamped into every generated INDEX) |
| [tool/selfcheck.sh](tool/selfcheck.sh) | Kit self-check: tokens, condition keys, MANIFEST ↔ INDEX, links, length caps, IF balance, catalog agreement — run before every kit commit; CI runs it on push |
| [tool/harvest.sh](tool/harvest.sh) | Registry projects with the docs changed since their last harvest |
| [tool/assemble.py](tool/assemble.py) | Answers file → generated tree: the mechanical half of the Assembly section; `--self-test` generates every template |
| [tool/validate-generated.py](tool/validate-generated.py) | The mechanical checks of VALIDATION over one generated package |
| [tool/measure-contrast.py](tool/measure-contrast.py) | The `## Measured contrast` table from a tokens file |
