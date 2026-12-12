# Architecture

Planlayıcı — Single-user personal weekly planner: time blocks (plan vs done), tasks and projects, a university course, a gym log with progression, nutrition and notes.. Flutter 3.47 (2026-08) app for iOS 15+, Android 8+ (API 26), built
feature-first on the official Flutter architecture guide (MVVM: View + ViewModel over Repository +
Source) with bloc as both state container and dependency wiring. Every feature follows the
same layer flow; only feature content and the style pack change.

## Layer flow (unidirectional data flow)

```
user event ──► View  (presentation/screens, presentation/widgets)   renders state, forwards events
                 │ method call                                    ▲ immutable state
                 ▼                                                │
             ViewModel  (presentation/ — one view-model class per screen) ─┘
                 │ method call
                 ▼
          [UseCase]  (domain/usecases — optional, see below)
                 │
                 ▼
           Repository  (domain/repositories interface · data/repositories impl) → Result<T> / Stream<T>
                 │
                 ▼
             Sources  (data/sources: remote → core/network ApiClient · local → core/storage)
```

Events travel down as method calls; state travels up as immutable values. No layer reads a layer
above it, and the only permitted skip is a view model calling a repository when no use case exists.

## Layer table

| Layer | Lives in | Responsibility | Never does |
|---|---|---|---|
| View (`XxxScreen`, widgets) | `presentation/screens/`, `presentation/widgets/` | render state; forward events; show/hide `if`; layout from `MediaQuery`/`LayoutBuilder`; animation; `XxxRoute(...).go(context)` | import `dio`, a source or a repository; `try`/`catch` around data calls; business branching; string-matching errors |
| ViewModel (library shape: [state-management.md](state-management.md) §7) | `presentation/` view-model file (folder per [project-structure.md](project-structure.md)) | one per screen or composite widget; loading/error status; optimistic update + rollback; calls repositories or use cases | import `package:material_ui` or take a `BuildContext`; hold a `Dio`; decode JSON; navigate; show a snackbar |
| UseCase (optional) | `domain/usecases/<verb>_<noun>.dart` | one `call()`; exists only when logic merges ≥ 2 repositories or is reused by ≥ 2 view models | hold state; forward a single repository call unchanged; know DTOs or widgets |
| Repository | interface `domain/repositories/`, impl `data/repositories/` | source of truth for its entity: cache policy, remote + local merge, DTO → entity mapping, `Result<T>` for one-shot reads/writes, `Stream<T>` for live data | throw to callers; call another repository; import `presentation/` |
| Source (`XxxRemoteSource`, `XxxLocalSource`) | `data/sources/` | one transport each; remote returns `Result<XxxDto>` straight from `ApiClient`, local (Drift, prefs, secure store) returns rows and throws typed exceptions | cache; map to entities; retry (the interceptor chain does); hold state |
| Core service | `core/<topic>/` | cross-feature infrastructure: `ApiClient`, `SessionManager`, `ConnectivityService`, `AppLogger`, theme, `App*` catalog | import anything under `features/` or `app/` |
| App | `app/` | composition root: `bootstrap()`, `App`, router, env, DI overrides | business logic; HTTP; feature-private widgets |

Contracts owned elsewhere: `Result<T>`/`Failure` shape → [../standards/error-handling.md](../standards/error-handling.md);
DTO vs entity → [../standards/models-and-serialization.md](../standards/models-and-serialization.md); cache and
pagination → [../standards/repositories-and-caching.md](../standards/repositories-and-caching.md); view-model
rules (request-id guard, liveness check after `await`) → [state-management.md](state-management.md).

HARD RULE: a widget never imports `package:dio`, `package:drift`, a `*Source` or a `*Repository`; the only
data entry point from a view is its view model.

HARD RULE: a view model is Flutter-free: no `BuildContext` parameter, no import of `package:material_ui` or
`package:flutter/widgets.dart`; navigation and snackbars are side effects the view performs through a state
listener (§6 of [state-management.md](state-management.md)).

HARD RULE: repositories return `Result<T>` or `Stream<T>` and never throw to a caller; remote sources return
`Result` from `ApiClient`, local sources throw typed exceptions and never catch to swallow.

## Official-guide mapping

| docs.flutter.dev/app-architecture term | In this project |
|---|---|
| UI layer · View | `XxxScreen` + feature widgets |
| UI layer · ViewModel | `XxxCubit` + `XxxState` |
| UI layer · Command | a mutation method on the view model that sets pending → success/failure state |
| Data layer · Repository | `XxxRepository` (abstract) / `XxxRepositoryImpl` |
| Data layer · Service | `XxxRemoteSource` / `XxxLocalSource` |
| Domain layer (optional) | `domain/entities/`, `domain/usecases/` |
| Result pattern | sealed `Result<T>` = `Ok<T>` / `Err<T>` in `core/errors/result.dart` |
| Three `main_<env>.dart` entry points | one `main.dart` + `--dart-define-from-file=config/<flavor>.json` ([app-startup.md](app-startup.md)) |

## Dependency direction

| From | May import | Never imports |
|---|---|---|
| `app/` | `features/<f>/<f>.dart` barrels, `core/` | `features/<f>/data/…`, `features/<f>/presentation/widgets/…` |
| `features/<f>/presentation/` | own `domain/`, `core/`; own `data/` only from the feature's DI wiring file ([dependency-injection.md](dependency-injection.md)) | any other feature; `dio`; `drift` |
| `features/<f>/domain/` | `core/errors/`, Dart SDK, `freezed_annotation` | `presentation/`, `data/`, `package:material_ui`, any other feature |
| `features/<f>/data/` | own `domain/`, `core/network/`, `core/storage/`, `core/errors/` | `presentation/`, any other feature |
| `core/` | `core/`, pub packages | `features/`, `app/` |

HARD RULE: feature → feature imports are forbidden: no `package:planlayici/features/<a>/…` import from
any file under `features/<b>/`. Shared code moves to `core/<topic>/` at its second consumer
([project-structure.md](project-structure.md)); `tool/check_imports.dart`
fails CI on the first violation ([../development/dev-workflow.md](../development/dev-workflow.md)).

HARD RULE: `core/` never imports `features/` or `app/`; a `core/` file that needs a feature type is a defect —
move the type to `core/` or invert the dependency with an interface.

## Layer contract in code

```dart
// lib/features/orders/domain/repositories/order_repository.dart
import 'package:planlayici/core/errors/result.dart';
import 'package:planlayici/features/orders/domain/entities/order.dart';

abstract interface class OrderRepository {
  Stream<List<Order>> watchList();                 // live: cache emits first, then network
  Future<Result<Order>> byId(String id);           // one-shot; never throws
  Future<Result<void>> cancel(String id);          // write; invalidates watchList()
}
```

```dart
// lib/features/orders/presentation/bloc/order_detail_cubit.dart
class OrderDetailCubit extends Cubit<OrderDetailState> {
  OrderDetailCubit(this._repo) : super(const OrderDetailState());
  final OrderRepository _repo;                    // constructor-injected via get_it + injectable

  Future<void> load(String id) async {
    emit(state.copyWith(status: .loading));
    final result = await _repo.byId(id);
    if (isClosed) return;                          // closed while in flight → no emit
    emit(switch (result) {
      Ok(:final value) => state.copyWith(status: .success, order: value),
      Err(:final failure) => state.copyWith(status: .failure, failure: failure),
    });
  }
}
```
flutter_bloc 9.1.1 (~2025-05) + get_it 9.3.0 (~2026-09) / injectable 3.0.0 (~2026-05); `GetIt.I` is called
only in the composition root ([dependency-injection.md](dependency-injection.md)).

## Composition root overview

```
runZonedGuarded (bootstrap)
└─ composeRoot(): the DI graph, built once (shape per architecture/dependency-injection.md)
   └─ App — MaterialApp.router(routerConfig: appRouter, theme/darkTheme, themeMode: both,
            localizationsDelegates, restorationScopeId: 'app',
            builder: (_, child) => ForceUpdateGate → OfflineBanner → child)
```

Startup order, splash gate and the navigation-ready contract: [app-startup.md](app-startup.md).
Routes, shells and guards: [navigation-and-deep-links.md](navigation-and-deep-links.md).
`AnalyticsService` (`lib/core/analytics/analytics_service.dart`) always exists — with a `NoopAnalyticsSink` when analytics is
off — so `AnalyticsRouteObserver` and view models call it unconditionally.

## Module map

| Feature (`lib/features/`) | Entry route | Repositories | Domain layer |
|---|---|---|---|
| `tasks` | `/tasks` | `tasks_repository.dart` | yes / DTO == entity |
| `workouts` | `/workouts` | `workouts_repository.dart` | yes / DTO == entity |

Rows are counted from `lib/features/` at generation and on every new feature, never guessed; the full
inventory lives in [../PROJECT_MAP.md](../PROJECT_MAP.md).

## Anti-patterns

- `import 'package:dio/dio.dart'` or `import 'package:drift/drift.dart'` under `presentation/` or `domain/`.
- `import 'package:planlayici/features/<a>/…'` inside `features/<b>/`.
- `BuildContext context` as a view-model method parameter; `Theme.of`, `GoRouter.of`, `ScaffoldMessenger` inside a view model.
- `try { await repo.` inside a widget; `catch (e) { if (e.toString().contains(` anywhere above `data/`.
- A `domain/usecases/` class whose `call()` forwards one repository method unchanged.
- `static final instance =` singletons in features.
- `GetIt.I<…>()` inside a widget or cubit.
- A repository constructing or calling another repository.

See also: [project-structure.md](project-structure.md) · [app-startup.md](app-startup.md) · [state-management.md](state-management.md) · [dependency-injection.md](dependency-injection.md) · [../standards/error-handling.md](../standards/error-handling.md) · [../standards/repositories-and-caching.md](../standards/repositories-and-caching.md)
