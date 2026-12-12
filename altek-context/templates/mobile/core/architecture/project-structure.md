# Project structure

Feature-first layout of the `{{PACKAGE_NAME}}` Dart package. This tree is the ONLY layout — do not
invent parallel folders. Layer responsibilities and the import direction are owned by
[architecture/architecture.md](architecture/architecture.md); this doc owns naming, placement and
the import, barrel and `part` policy.

## Canonical tree

```
lib/
├── main.dart                      # runApp(await bootstrap()) — flavor + config via --dart-define-from-file=config/<flavor>.json
├── app/
│   ├── app.dart                   # App widget: MaterialApp.router, theme, locale, builder (banners/gates)
│   ├── bootstrap.dart             # bootstrap(): bindings, env, logging, crash, composeRoot() (DI graph), runZonedGuarded
│   ├── router/                    # app_router.dart (GoRouter), routes.dart (typed routes), guards.dart, observers.dart, external_routes.dart (ExternalRouteResolver), app_shell.dart
│   ├── di/                        # (mobile.state=bloc) injection.dart (container config), <area>_module.dart — absent in the other variant, whose wiring sits beside its owners
│   ├── env/                       # app_env.dart (AppEnv.fromEnvironment()), flavor.dart
│   └── retry_policy.dart          # (mobile.state=riverpod) appRetryPolicy — architecture/state-management.md §7
├── core/                          # shared infrastructure, no feature knowledge
│   ├── network/                   # api_client.dart, interceptors/*.dart, api_envelope.dart, paged_result.dart, cache_policy.dart, retry_after.dart, pinning_policy.dart, realtime/ (modules.realtime: realtime_client, realtime_service, realtime_event)
│   ├── errors/                    # failure.dart (sealed Failure), result.dart (Result<T>), error_mapper.dart
│   ├── storage/                   # secure_store.dart, prefs_store.dart, storage_keys.dart, storage_exception.dart, app_database.dart (drift), storage_wiper.dart, tables/<entities>.dart, tables/outbox.dart (mobile.offline=offline-first)
│   ├── auth/                      # session_manager.dart, token_store.dart, auth_state.dart, permission.dart (auth.rbac: Permission enum + can())
│   ├── theme/                     # app_theme.dart, app_tokens.dart (ThemeExtension), app_style.dart (slot class), style_pack.dart (the ONLY file a design style edits), theme_context.dart (context.colors/.text/.tokens/.style), app_typography.dart, app_motion.dart, app_assets.dart
│   ├── widgets/                   # App* catalog: app_scaffold, app_button, app_text_field, app_card, app_list_tile, app_sheet, app_dialog, app_snack_bar, app_empty_state, app_error_view, app_skeleton, app_refresh, app_image, app_badge, app_chip, app_segmented_control, app_progress (.dart), offline_banner.dart, force_update_gate.dart, widgets.dart (barrel)
│   ├── l10n/                      # arb/ (app_en.arb, app_{{PRIMARY_LOCALE}}.arb), generated/ (gen-l10n output → AppLocalizations), l10n.dart (context.l10n)
│   ├── analytics/                 # analytics_service.dart (always; Noop sink when analytics is off), analytics_event.dart, consent_service.dart, collection_gate.dart, sinks/ (mobile.analytics)
│   ├── logging/                   # app_logger.dart, redaction.dart, crash_reporter.dart (CrashReporter facade)
│   ├── platform/                  # connectivity_service.dart, permission_service.dart, haptics.dart, app_lifecycle.dart, device_identity.dart, pending_navigation.dart, push_router.dart + push_service.dart (mobile.push), deep_link_service.dart (mobile.deep_links), pigeon/*.g.dart (mobile.native_code)
│   └── utils/                     # formatters.dart, validators.dart, money.dart, window_class.dart, request_guards.dart, extensions/
└── features/
    └── <feature>/                 # snake_case, e.g. orders
        ├── data/
        │   ├── dto/<name>_dto.dart            # freezed + json_serializable; fromJson/toJson only
        │   ├── sources/<feature>_remote_source.dart, <feature>_local_source.dart
        │   └── repositories/<feature>_repository_impl.dart   # ONLY place dto → entity mapping happens
        ├── domain/
        │   ├── entities/<name>.dart           # immutable (freezed), no JSON
        │   ├── repositories/<feature>_repository.dart        # abstract interface, returns Result<T>/Stream
        │   └── usecases/<verb>_<noun>.dart    # optional; one class, one call()
        └── presentation/
            ├── providers/<feature>_providers.dart            # (mobile.state=riverpod) view models + repository wiring
            ├── bloc/<feature>_cubit.dart + <feature>_state.dart   # (mobile.state=bloc) view models
            ├── screens/<name>_screen.dart     # routed screens, suffix Screen
            ├── widgets/<name>.dart            # feature-local widgets (e.g. pagination_footer.dart)
            └── models/<name>_ui_model.dart    # UI-only view models / route args; <name>_placeholders.dart (const entities for AppSkeleton)
test/   mirrors lib/ (unit, widget), test/fakes/, test/helpers/ (pump_screen.dart, a11y.dart), test/goldens/, integration_test/ (Patrol)
tool/   check_imports.dart, coverage_gate.sh, l10n_check.sh, ci.sh, run.sh <flavor>, release.sh
```

Beside `lib/` at the repo root: `android/` and `ios/` ([operations/platform-config.md](operations/platform-config.md)),
`config/<flavor>.json` with `config/example.json` committed and `config/prod.json` gitignored
([operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md)), `assets/`
([standards/images-and-assets.md](standards/images-and-assets.md)), `pigeons/` (Pigeon definitions, mobile.native_code), `drift_schemas/`
(committed schema snapshots), `docs/data-inventory.md`, `test/`, `integration_test/`, `tool/`.
gen-l10n writes to `lib/core/l10n/generated/` ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)).

HARD RULE: `lib/` has exactly four entries — `main.dart`, `app/`, `core/`, `features/`; `lib/utils/`,
`lib/services/`, `lib/models/`, `lib/widgets/`, `lib/screens/`, `lib/common/` and `lib/shared/` are forbidden.

## Folder ownership

| Folder | Owns | Must not contain |
|---|---|---|
| `app/` | `bootstrap()`, `App`, router, env, DI config | business logic, HTTP calls, feature-private widgets |
| `core/network/` | the ONLY HTTP layer ([standards/networking.md](standards/networking.md)) | endpoint DTOs, feature paths |
| `core/widgets/` | the `App*` catalog ([standards/component-system.md](standards/component-system.md)) | feature knowledge, data fetching |
| `core/theme/` | `ThemeData`, `AppTokens`, `AppStyle` ([standards/design-tokens.md](standards/design-tokens.md)) | widgets |
| `core/l10n/` | ARB files + generated `AppLocalizations` | hand-edited generated files |
| `features/<f>/data/` | DTOs, sources, repository impl | widgets, state, `BuildContext` |
| `features/<f>/domain/` | entities, repository interfaces, use cases | JSON, Flutter imports, DTOs |
| `features/<f>/presentation/` | view models, screens, widgets, UI models | `dio`, `drift`, JSON decoding |
| `test/` | mirrors `lib/` 1:1; `test/fakes/` for hand-written fakes; `test/goldens/` | tests whose path differs from the file under test |

## Naming

| Thing | File | Class | Example |
|---|---|---|---|
| Feature folder | plural domain noun, snake_case | — | `orders/`, `{{DOMAIN_A}}/` |
| DTO | `<name>_dto.dart` | `XxxDto` | `order_dto.dart` → `OrderDto` |
| Entity | `<name>.dart` | plain noun, no `Entity` suffix | `order.dart` → `Order` |
| Repository interface / impl | `<entity>_repository.dart` / `<entity>_repository_impl.dart` | `XxxRepository` / `XxxRepositoryImpl` | `order_repository.dart` → `OrderRepository`, `OrderRepositoryImpl` |
| Sources | `<entity>_remote_source.dart` / `<entity>_local_source.dart` | `XxxRemoteSource` / `XxxLocalSource` | `order_remote_source.dart` → `OrderRemoteSource` |
| Use case | `<verb>_<noun>.dart` | `VerbNoun` exposing `call()` | `cancel_order.dart` → `CancelOrder` |
<!-- IF:mobile.state=riverpod -->
| View model | `<feature>_providers.dart` | `@riverpod class XxxList extends _$XxxList` → `xxxListProvider` | `orderListProvider` |
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
| View model | `<feature>_cubit.dart` + `<feature>_state.dart` | `XxxCubit`, `XxxState` | `OrderListCubit`, `OrderListState` |
<!-- /IF -->
| Screen | `<name>_screen.dart` | `XxxScreen` | `order_detail_screen.dart` → `OrderDetailScreen` |
| Feature widget | `<name>.dart` | descriptive noun, no `Widget` suffix | `order_status_chip.dart` → `OrderStatusChip` |
| UI model / route args | `<name>_ui_model.dart` | `XxxUiModel` | `order_filter_ui_model.dart` |
| Catalog widget | `app_<role>.dart` | `AppXxx` | `app_button.dart` → `AppButton` |
| Typed route | `app/router/routes.dart` | `const XxxRoute`, path kebab-case | `OrderDetailRoute(id)` ↔ `/orders/:id` |
| Core service | `<name>_service.dart` / `<name>_manager.dart` | `XxxService` / `XxxManager` | `SessionManager`, `ConnectivityService` |
| Failure leaf | `core/errors/failure.dart` | `XxxFailure` | `NotFoundFailure`, `ValidationFailure(fields)` |
| Storage key | `core/storage/storage_keys.dart` | `StorageKeys.camelCase` | `StorageKeys.accessToken` |
| Analytics event | `core/analytics/analytics_event.dart` | snake_case ≤ 40 chars on sealed `AnalyticsEvent` | `order_cancelled` |
| Test | `test/<same path>/<file>_test.dart` | `main()` with `group('<Class>')` | `test/features/orders/data/repositories/order_repository_impl_test.dart` |
| Generated | `<file>.g.dart`, `<file>.freezed.dart` | never edited; committed | `order_dto.g.dart` |

Repository and source classes are named after the feature's primary entity in the singular (`<feature>` in the
tree reads as that entity: `features/orders/` → `order_repository.dart`). Never name a class after an SDK type
(`State`, `Theme`, `Navigator`, `Route`, `Image`) — it forces `hide` clauses everywhere. Files are snake_case; classes PascalCase; private helpers `_leadingUnderscore`.

HARD RULE: one public class per file and file name = snake_case of the class; the only exceptions are a
DTO with its ≤ 10-line request model, a sealed state/event family in one `*_state.dart`, and generated files.

## Import rules

Order inside a file: `dart:` → `package:flutter/…` and `package:material_ui/…` → third-party packages →
`package:{{PACKAGE_NAME}}/core/…` → `package:{{PACKAGE_NAME}}/features/<own>/…` → relative `./` (same
directory only). Enforced by `directives_ordering` ([standards/coding-style.md](standards/coding-style.md)).

```dart
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'package:{{PACKAGE_NAME}}/core/widgets/app_scaffold.dart';
import 'package:{{PACKAGE_NAME}}/features/orders/domain/entities/order.dart';

import 'order_status_chip.dart';
```

HARD RULE: every import that crosses a directory uses `package:{{PACKAGE_NAME}}/…`; `../` never appears
in an import; a relative import names a file in the same directory only.

HARD RULE: `part` / `part of` are used only for generated companions (`.g.dart`, `.freezed.dart`); a
hand-written `part` file is a defect — extract widgets or classes into their own files instead.

### Barrels

- `features/<f>/<f>.dart` is the only barrel kind and exports only `presentation/screens/*` and
  `presentation/models/*` (route args) — never `data/`, `domain/` or the view models.
- `app/` is the only importer of a feature barrel; inside a feature, files import each other directly.
- `core/widgets/widgets.dart` is the only `core/` barrel (the catalog, [standards/component-system.md](standards/component-system.md));
  every other `core/` file is imported by file. Barrels elsewhere create import cycles, defeat tree shaking and hide the feature → feature ban.

## Where shared code lives

| Kind | Location | Rule |
|---|---|---|
| Widget used by ≥ 2 features | `core/widgets/` (as `AppXxx` when it fills a catalog role) | promote at the second consumer, never speculatively |
| Pure logic / formatter / validator | `core/utils/` | no Flutter imports; unit-tested |
| Type shared by ≥ 2 features (session user, `Money`) | `core/<topic>/` (`core/auth/`, `core/utils/`) | a feature never exports a type for another feature |
| Extension on SDK types | `core/utils/extensions/<type>_x.dart` | `extension XxxX on Xxx` |
| Feature-family code | not allowed: no `features/<f>/core/`, no nested sub-features | a feature with > 5 screens or > 40 Dart files splits into sibling features |
| Debug-only tooling | `features/debug/` behind `kDebugMode`, gitignored builds exclude it | never imported from `app/` in release |

## When a feature gets a `domain/` layer

| Situation | Shape |
|---|---|
| DTO fields equal what the UI needs, one source, no cross-feature reuse | `data/dto/` doubles as entity; repository returns the DTO type; the repository file carries `/// DTO == entity` |
| any mapping, computed field, ≥ 2 sources, or offline merge | `domain/entities/` + mapping in `*_repository_impl.dart` |
| logic merges ≥ 2 repositories or is reused by ≥ 2 view models | add `domain/usecases/<verb>_<noun>.dart` |
| writes with validation rules | `domain/entities/` + `ValidationFailure(fields)` from the repository |

Model and mapping rules: [standards/models-and-serialization.md](standards/models-and-serialization.md).

## Anti-patterns

- `lib/utils/`, `lib/services/`, `lib/models/`, `lib/screens/`, `lib/widgets/` at the package root.
- `import '../../core/…'` — package imports only.
- `index.dart` / `exports.dart` in `core/` or inside `data/`; a barrel re-exporting `domain/`.
- `part 'home_screen_header.dart';` — hand-written part files.
- `OrderEntity`, `OrderModel`, `OrderWidget`, `OrdersRepoImpl`, `cancel_order_usecase.dart` — wrong suffixes.
- `features/orders/core/` or `features/orders/detail/data/` — nested core or sub-feature triplets.
- `test/unit/orders_test.dart` — a test whose path does not mirror `lib/`.
- Editing `*.g.dart` or `*.freezed.dart` by hand.

See also: [architecture/architecture.md](architecture/architecture.md) · [standards/component-system.md](standards/component-system.md) · [standards/models-and-serialization.md](standards/models-and-serialization.md) · [standards/coding-style.md](standards/coding-style.md) · [development/dev-workflow.md](development/dev-workflow.md) · [PROJECT_MAP.md](PROJECT_MAP.md)
