# PLACEHOLDERS — token registry

Single source of truth for every template token. Two mechanisms exist — nothing else:

1. **`{{UPPER_SNAKE}}` tokens** — value substitution. Grammar: `{{[A-Z0-9_]+}}` only.
2. **`<!-- IF:… --> … <!-- /IF -->` blocks** — block-level conditionality inside a
   file. The generating agent keeps or deletes the block, then removes the markers.
   File-level conditionality lives in each template's `MANIFEST.md`, never here.

   Condition-expression grammar (both IF-blocks and MANIFEST `Condition` columns; keys
   come from the [DISCOVERY.md](DISCOVERY.md) vocabulary):
   - `condition.key` — truthy test (`IF:modules.jobs`): true when the key is set to anything other than
     `false`, `none` or empty (`dotnet.messaging=none` is false)
   - `condition.key=value` — equality test (`IF:frontend.rendering=next`)
   - `condition.key in (a, b)` — set membership (IF-blocks and MANIFEST columns)
   - `a or b` — disjunction of the two forms above (IF-blocks and MANIFEST columns)
   - `not a` — negation of a truthy or equality test (`not frontend.ui_kit`, `not ops.ci=gitlab`). An unset key is false, so its negation holds
   - `any prefix.*` — any-key-present (MANIFEST columns only)
   - A note in parentheses after a MANIFEST condition (`always (delete when …)`) is for the generating agent, not part of the expression

HARD RULE: generation is not done until `grep -rnE '\{\{[A-Z0-9_]+\}\}'` and
`grep -rn '<!-- IF:'` over the generated output both return zero (see
[VALIDATION.md](VALIDATION.md)). The pattern matches the token grammar only — JSX
`{{ ... }}` expressions inside code blocks are not tokens. If a required token cannot
be resolved, ask the user — never emit a raw token.

Every token appearing anywhere under `templates/` MUST have a row here. Kit-side check:
`grep -rhoE '\{\{[A-Z0-9_]+\}\}' templates/ | sort -u` diffed against this registry.

## Registry

Source values: `interview:Q<n>` (greenfield answer) · `discovery` (Mode-A scan) ·
`derived` (computed from other answers) · `default:<value>`.

### Identity & versioning

| Token | Required | Templates | Source | Example |
|---|---|---|---|---|
| `{{PROJECT_NAME}}` | yes | all | interview:Q0 / discovery | `Acme CRM` |
| `{{ONE_LINE_DESCRIPTION}}` | yes | all | interview:Q0 / discovery | `B2B invoicing API` |
| `{{KIT_VERSION}}` | yes | all | derived (CHANGELOG top entry) | `3.3.0` |
| `{{GENERATED_DATE}}` | yes | all | derived (today, ISO) | `2026-08-16` |
| `{{REPO_ROOT}}` | yes | all | discovery / default:`.` | `apps/api` |
| `{{PROJECT_SLUG}}` | BE | backend | derived: the repo's package name, kebab-case | `acme-crm` |

`{{PROJECT_NAME}}` is a display name and may hold a space: `/etc/{{PROJECT_NAME}}/prod.env` becomes a broken
path. A command, path, process, service or host name takes `{{PROJECT_SLUG}}`; `tool/selfcheck.sh` fails on
`{{PROJECT_NAME}}` written against `-`, `/`, `_`, `@` or a `.` inside a name.

### Project shape

| Token | Required | Templates | Source | Example |
|---|---|---|---|---|
| `{{FRONTEND_PROFILE}}` | FE only | frontend | interview:Q1 | `admin` \| `ui` |
| `{{DESIGN_STYLE}}` | FE, mobile | frontend, mobile | interview:Q3 / M3; lane `altek-ui`: the kit's package name, no pack | `glassmorphism` |
| `{{BRAND_COLOR}}` | FE, mobile | frontend, mobile | interview:Q3 / M3 / default: agent picks + states why | `#6D28D9` |
| `{{THEME_MODE}}` | FE, mobile | frontend, mobile | interview:Q3 / M3 / default:`both` | `both` |
| `{{ARCH_STYLE}}` | BE only | backend | interview:Q4 / default:`layered-monolith` | `modular-monolith` |
| `{{AUTH_TRANSPORT}}` | no | backend, frontend | interview:Q5 / default:`cookie` | `dual` |
| `{{I18N_MODE}}` | no | backend, frontend, mobile | interview:Q6 / M6 / default:`single-language` | `multi-language` |
| `{{PRIMARY_LOCALE}}` | no | backend, frontend, mobile | interview:Q6 / M6 / default: user's language | `tr-TR` |
| `{{ZOD_LOCALE}}` | BE | backend | derived: the language part of `{{PRIMARY_LOCALE}}` | `tr` |
| `{{LOWLEVEL_PROFILE}}` | lowlevel only | lowlevel | interview:L0 | `embedded` \| `trading` |
| `{{DOTNET_PROFILE}}` | dotnet only | dotnet | interview:N0 | `engine` \| `service` |
| `{{MOBILE_PROFILE}}` | mobile only | mobile | interview:M0 | `consumer` \| `enterprise` |
| `{{STATE_MGMT}}` | mobile only | mobile | interview:M2 / discovery / default:`bloc` | `bloc` \| `riverpod` |
| `{{BACKEND_KIND}}` | mobile only | mobile | interview:M4 / discovery / default:`rest` | `rest` |
| `{{TEST_FRAMEWORK}}` | lowlevel, dotnet | lowlevel, dotnet | interview:L8/N6 / discovery | `GoogleTest 1.18` \| `xunit.v3 4.0` |
| `{{UI_KIT_PACKAGE}}` | if `frontend.ui_kit` | frontend | interview:Q2 / discovery | `@acme/ui` |
| `{{UI_KIT_VERSION}}` | if `frontend.ui_kit` | frontend | discovery (`package.json`) | `v3.20.0` |

### Backend — API surface

| Token | Required | Source | Example |
|---|---|---|---|
| `{{API_BASE}}` | yes | discovery / default:`/api` | `/api` |
| `{{API_VERSION_PREFIX}}` | yes | discovery / default:`/v1` | `/v1` |
| `{{ADMIN_PREFIX}}` | if admin surface | discovery / default:`/admin` | `/admin` |
| `{{HTTP_PORT}}` | yes | discovery / default:`3000` | `3000` |
| `{{WS_PORT}}` / `{{WS_PATH}}` | if realtime | discovery | `3001` / `/ws` |
| `{{ENTRY_FILE}}` | yes | discovery / default:`src/main.ts` (Express variant: `src/server.ts`) | `src/main.ts` |
| `{{BACKEND_DIR}}` | monorepo only | discovery | `apps/api` |
| `{{PROCESS_TOPOLOGY}}` | if multi-process | discovery | `api + worker` |
| `{{NODE_VERSION}}` | yes | discovery / default:`26` | `26` |
| `{{AGENT_NAME}}` | if `modules.ops.scripts`, or template `agent` | interview:Q7 / A0 / default: project slug + `-agent` | `acme-agent` |

### Backend — data layer

| Token | Required | Source | Example |
|---|---|---|---|
| `{{DB_ENGINE}}` | yes | interview:Q2 / discovery / default:`PostgreSQL` | `PostgreSQL` |
| `{{ORM_NAME}}` | yes | interview:Q2 / discovery / default:`Prisma` | `Prisma` |
| `{{DB_CLIENT}}` | yes | derived from ORM / default:`prisma` | `prisma` |
| `{{DATABASE}}` | yes | discovery / default: project slug | `acme_crm` |
| `{{SCHEMA_FILE}}` / `{{SCHEMA_DIR}}` | yes | discovery / default:`prisma/schema.prisma` | — |
| `{{MIGRATIONS_DIR}}` | yes | discovery / default:`prisma/migrations` | — |
| `{{MODEL_COUNT}}` / `{{MIGRATION_COUNT}}` | Mode A only | discovery (counted, never guessed) | `154` |
| `{{PUBLIC_ID_FIELD}}` | yes | discovery / default:`publicId` | `publicId` |

### Backend — auth & pagination

| Token | Required | Source | Example |
|---|---|---|---|
| `{{JWT_ACCESS_TTL}}` | if auth | discovery / default:`15m` | `15m` |
| `{{JWT_REFRESH_TTL}}` | if auth | discovery / default:`30d` | `30d` |
| `{{STAFF_ROLE_A}}` / `{{STAFF_ROLE_B}}` | if RBAC | discovery / default:`ADMIN`/`EDITOR` | — |
| `{{DEFAULT_PAGE_SIZE}}` | yes | discovery / default:`20` | `20` |
| `{{MAX_PAGE_SIZE}}` | yes | discovery / default:`100` | `100` |

### Generic example fillers

| Token | Required | Source | Example |
|---|---|---|---|
| `{{RESOURCE}}` / `{{RESOURCES}}` / `{{RESOURCE_UPPER}}` | yes | derived: first real domain noun | `item` / `items` / `ITEM` |
| `{{RESOURCE_CLASS}}` | BE | derived: the same noun, PascalCase, inside identifiers | `Item` (`ItemsService`) |
| `{{DOMAIN_A}}` / `{{DOMAIN_B}}` | yes | derived: two real domain names | `orders` / `customers` |
| `{{PROVIDER}}` | if integrations | discovery | `stripe` |

### Low-level (C/C++)

| Token | Required | Source | Example |
|---|---|---|---|
| `{{LOWLEVEL_LANGUAGE}}` | yes | interview:L1 / discovery | `cpp` |
| `{{C_STD}}` / `{{CPP_STD}}` | yes (per language) | interview:L1 / discovery (`CMAKE_C_STANDARD`, `CMAKE_CXX_STANDARD`) / default:`17` / `20` | `17` / `20` |
| `{{TOOLCHAIN}}` | yes | discovery / interview:L2 | `arm-none-eabi-gcc 14.2` \| `clang 23` |
| `{{BUILD_SYSTEM}}` | yes | discovery / default:`CMake` | `CMake 4.4` |
| `{{PACKAGE_MANAGER}}` | yes | interview:L8 / discovery / default:`FetchContent` | `Conan 2` |
| `{{TARGET_MCU}}` | embedded | interview:L2 / discovery | `STM32H743` |
| `{{RTOS_NAME}}` | embedded | interview:L3 / discovery | `Zephyr 4.4` |
| `{{FLASH_KB}}` / `{{RAM_KB}}` | embedded | discovery (linker script) / interview | `2048` / `1024` |
| `{{CONTROL_LOOP_HZ}}` / `{{TICK_BUDGET_MS}}` | embedded | interview:L5 / default:`1000` / `1` | `1000` / `1` |
| `{{LATENCY_BUDGET_US}}` | trading, dotnet-engine | interview:L5/N7 / default:`50` | `50` |
| `{{EXCHANGE}}` | trading, dotnet-engine (trading) | interview:L5/N7 | `BIST` |
| `{{PRICE_SCALE}}` | trading | interview:L5 / default:`8` (decimal exponent) | `8` |
| `{{FEED_PROTOCOL}}` / `{{ORDER_PROTOCOL}}` | trading | discovery / interview:L5 | `SBE` / `FIX 4.4` |

### .NET (C#)

| Token | Required | Source | Example |
|---|---|---|---|
| `{{DOTNET_TFM}}` | yes | discovery (csproj) / interview:N1 / default:`net10.0` | `net10.0` |
| `{{CSHARP_VERSION}}` | yes | derived from TFM (`net10.0` → `14`, `net8.0` → `12`) | `14` |
| `{{SOLUTION_NAME}}` / `{{ROOT_NAMESPACE}}` | yes | discovery / interview:N1 | `Acme.Engine` |
| `{{DOTNET_LAYOUT}}` | yes | interview:N2 / discovery / default:`clean` (engine) `vertical-slice` (service) | `clean` |
| `{{LOGGING_STACK}}` | yes | interview:N5 / discovery / default:`mel` | `serilog` |

### Unity

| Token | Required | Source | Example |
|---|---|---|---|
| `{{ROOT_NAMESPACE}}` | yes | interview:U0 / discovery (asmdef `rootNamespace`) | `Acme` |
| `{{UNITY_VERSION}}` | yes | discovery (`ProjectSettings/ProjectVersion.txt`) / default: current LTS | `6000.3.5f1` |
| `{{RENDER_PIPELINE}}` | yes | discovery / default:`URP` | `URP` |
| `{{PLATFORMS}}` | yes | interview:U2 / discovery (Build Profiles) | `PC (Steam), Android` |
| `{{TARGET_FPS}}` | yes | interview:U2 / default:`60` | `60` |
| `{{NETCODE}}` | if multiplayer | discovery / interview:U3 | `FishNet 4.7` |
| `{{UI_SYSTEM}}` | yes | interview:U4 / discovery / default:`UI Toolkit` | `UI Toolkit` |
| `{{DI_CONTAINER}}` | yes | interview:U5 / discovery / default:`none` | `VContainer 1.19` |

### Mobile (Flutter)

Reused from the tables above: `{{PLATFORMS}}` (Unity table; mobile value e.g. `iOS 15+, Android 7+`),
`{{API_VERSION_PREFIX}}`, `{{JWT_ACCESS_TTL}}` / `{{JWT_REFRESH_TTL}}`, `{{DEFAULT_PAGE_SIZE}}`,
`{{RESOURCE}}` / `{{RESOURCES}}` / `{{RESOURCE_UPPER}}`, `{{DOMAIN_A}}` / `{{DOMAIN_B}}`.

| Token | Required | Source | Example |
|---|---|---|---|
| `{{PACKAGE_NAME}}` | yes | discovery (`pubspec.yaml` name) / derived: project slug, snake_case | `acme_app` |
| `{{APP_ID}}` | yes | discovery (`applicationId` / bundle id) / interview:M1 | `com.acme.app` |
| `{{APP_DISPLAY_NAME}}` | yes | discovery / interview:M0 | `Acme` |
| `{{FLUTTER_VERSION}}` / `{{DART_VERSION}}` | yes | discovery (`.fvmrc`, `pubspec.yaml`) / default: current stable | `3.47.6` / `3.13.5` |
| `{{MIN_IOS}}` / `{{MIN_ANDROID_SDK}}` / `{{TARGET_ANDROID_SDK}}` | yes | discovery (Xcode project, Gradle) / default:`15.0` / `24` / `36` | `15.0` / `24` / `36` |
| `{{API_BASE_URL}}` | if backend=rest/graphql | discovery / interview:M4 | `https://api.example.com` |
| `{{DEEP_LINK_HOST}}` / `{{URL_SCHEME}}` | if deep links | discovery (`assetlinks`, associated domains) / interview:M7 | `app.example.com` / `acme` |
| `{{LOCAL_DB}}` | yes | interview:M5 / discovery / default:`drift` | `drift` |
| `{{CRASH_REPORTER}}` | yes | interview:M8 / discovery / default:`sentry` | `sentry` |
| `{{CI_PROVIDER}}` | yes | interview:M9 / discovery / default:`github-actions` | `github-actions` |
| `{{FLAVORS}}` | yes | discovery (product flavors / schemes) / default:`dev,staging,prod` | `dev,staging,prod` |

### Host agent

Reused from the tables above: `{{AGENT_NAME}}`, `{{PROJECT_NAME}}`, `{{ONE_LINE_DESCRIPTION}}`, `{{REPO_ROOT}}`.

| Token | Required | Source | Example |
|---|---|---|---|
| `{{AGENT_USER}}` | yes | interview:A0 / discovery / default: the agent name | `acme-agent` |
| `{{CONTRACTS_SOURCE}}` | if `agent.gateway` | interview:A1 / discovery (`contracts/SOURCE`) | `acme-backend/contracts` |

## Retired

- `{{IF_DEVICE_IDENTITY}}` — was a conditional masquerading as a token. Use
  `<!-- IF:backend.device_identity -->` blocks instead.
