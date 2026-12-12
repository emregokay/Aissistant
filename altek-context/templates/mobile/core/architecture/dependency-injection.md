# Dependency Injection

How infrastructure (`ApiClient`, stores, `SessionManager`), repositories and view models are constructed,
scoped and swapped per environment and per test. WHERE layers sit: [architecture/architecture.md](architecture/architecture.md);
WHEN the graph is built: [architecture/app-startup.md](architecture/app-startup.md). This doc owns what a registration looks like.

## 1. Composition root

| Rule | Value |
|---|---|
| Root | exactly ONE composition root, called once from `bootstrap()` before `runApp` |
| Injection | constructor injection or the container's injection handle (§2); a class declares every collaborator it uses |
| Abstractions | bind the interface: `OrderRepository` → `OrderRepositoryImpl`; features import the interface only |
| Environment | `dev`/`staging`/`prod`/`test` select implementations in the root; features never branch on `AppEnv.flavor` |
| Async setup | values that need `await` (`SharedPreferencesWithCache.create`, DB open) are created in `bootstrap()` and handed to the root as instances |
| Construction | `Dio(`, `FlutterSecureStorage(`, `AppDatabase(` are constructed only in the root or `core/` factories, never in a feature |
| Singletons | no `static X instance` / `X.instance` in `lib/`; a shared object is shared because the root registered it once |

| Lifetime | Objects | Why |
|---|---|---|
| App | `ApiClient`, `SecureStore`, `PrefsStore`, `AppDatabase`, `SessionManager`, `ConnectivityService` (widgets read `isOnline` through a view model, never the service), `AppLogger`, repositories, use cases | stateless or must own exactly one queue/socket/mutex |
| Session | user-bound caches and realtime clients | disposed on logout |
| Screen | view models | fresh state per screen instance (§2 of [architecture/state-management.md](architecture/state-management.md)) |

<!-- IF:auth.enabled -->
The logout wipe list (what a Session-lifetime disposal must clear) is owned by [standards/session-and-auth.md](standards/session-and-auth.md).
<!-- /IF -->

HARD RULE: no container or service-locator call inside widgets — a widget `build()` never resolves a repository, source or service from the container (§2 names the forbidden calls); widgets talk to view models only.
HARD RULE: a view model receives its repositories/use cases through its constructor or the container handle (§2); it never calls a global `instance` or the locator.

<!-- IF:mobile.state=riverpod -->
## 2. Riverpod providers as the container

flutter_riverpod 3.4.3 (2026-09) with riverpod_generator 4.0.9 (2026-09). There is no second DI package: a provider IS a registration, `ProviderScope.overrides` IS the environment switch.

| Dependency | Declaration | Lives in |
|---|---|---|
| `AppEnv` | `@Riverpod(keepAlive: true) AppEnv appEnv(Ref ref) => throw UnimplementedError('override in bootstrap');` | `app/env/app_env.dart` |
| `ApiClient`, stores, `AppDatabase`, `SessionManager` | `@Riverpod(keepAlive: true)` beside the class it creates | `core/<area>/<x>.dart` |
| Repository | `@Riverpod(keepAlive: true) OrderRepository orderRepository(Ref ref) => OrderRepositoryImpl(ref.watch(apiClientProvider));` | `features/<f>/presentation/providers/<f>_providers.dart` |
| View model | `@riverpod class OrderList extends _$OrderList` (autoDispose default) | same providers file |

```dart
// lib/app/bootstrap.dart — the composition root
final prefs = await SharedPreferencesWithCache.create(cacheOptions: const SharedPreferencesWithCacheOptions());
runApp(
  ProviderScope(
    overrides: [
      appEnvProvider.overrideWithValue(AppEnv.fromEnvironment()),
      prefsStoreProvider.overrideWithValue(PrefsStore(prefs)),
    ],
    retry: appRetryPolicy, // lib/app/retry_policy.dart; policy owner: architecture/state-management.md §7
    child: const App(),
  ),
);
```

| Inside a provider | Rule |
|---|---|
| `build()` | `ref.watch(dep)` — the provider rebuilds when its dependency changes (new `ApiClient` after env override, new session) |
| methods | `ref.read(dep)` — a one-shot call; `ref.watch` in a method is a defect |
| disposal | `ref.onDispose(() => cancelToken.cancel())`, `ref.onDispose(subscription.cancel)` |
| scoped override | a route-local `ProviderScope(overrides: [...])` requires `@Riverpod(dependencies: [...])` on every provider that reads the overridden one (`riverpod_lint` enforces it) |
<!-- IF:auth.enabled -->
| logout | `ref.invalidate(sessionManagerProvider)` cascades to every provider that `watch`es it; nothing is re-read manually (sequence: [standards/session-and-auth.md](standards/session-and-auth.md)) |
<!-- /IF -->

Tests: one `ProviderContainer.test(overrides: [orderRepositoryProvider.overrideWithValue(FakeOrderRepository())])` per test, never shared; widget tests wrap in `ProviderScope(overrides: ...)`; mock a notifier by subclassing (`class MockOrderList extends _$OrderList with Mock implements OrderList`) and `orderListProvider.overrideWith(MockOrderList.new)`. Recipes: [examples/testing-recipes.md](examples/testing-recipes.md).

HARD RULE: `appEnvProvider` and every async-created store provider throw `UnimplementedError` in their body and are satisfied only by `ProviderScope.overrides` in `bootstrap()` or a test.
<!-- /IF -->

<!-- IF:mobile.state=bloc -->
## 2. get_it + injectable

get_it 9.3.0 (2026-09) + injectable 3.0.0 (2026-05). The container lives in `lib/app/di/injection.dart`; `@module` classes sit in `lib/app/di/<area>_module.dart` (`NetworkModule`, `RouterModule`, `PlatformModule`); `injection.config.dart` is generated by `build_runner` and committed.

```dart
// lib/app/di/injection.dart
import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';
import 'package:{{PACKAGE_NAME}}/app/di/injection.config.dart';

final getIt = GetIt.instance;
const staging = Environment('staging');

@InjectableInit(preferRelativeImports: false)
Future<void> configureDependencies(String env) => getIt.init(environment: env);
```

| Registration | Annotation | Use for |
|---|---|---|
| `registerLazySingleton` | `@LazySingleton(as: OrderRepository)` | `ApiClient`, stores, `SessionManager`, repositories, use cases — created on first resolve |
| `registerFactory` | `@injectable` | every Cubit/Bloc — a new instance per resolve, closed by its `BlocProvider` |
| `registerSingleton` (eager) | `@Singleton()` | only objects that must exist before the first frame (`AppLogger`, crash reporter hook) |
| async-created instance | `@module` class with `@preResolve Future<SharedPreferencesWithCache> get prefs` | prefs, DB, package info |
| environment variant | `@Environment(Environment.dev)` / `@Environment(staging)` / `@Environment(Environment.test)` on the impl | `FakeOrderRepository` in `test`, `MockApiClient` in `dev` |

```dart
@LazySingleton(as: OrderRepository)
class OrderRepositoryImpl implements OrderRepository {
  OrderRepositoryImpl(this._client);
  final ApiClient _client;
}

@injectable
class OrderListCubit extends Cubit<OrderListState> {
  OrderListCubit(this._repository) : super(const OrderListState());
  final OrderRepository _repository;
}
```

| Rule | Value |
|---|---|
| Where `getIt<` may appear | `app/di/`, `app/router/` route builders (`BlocProvider(create: (_) => getIt<OrderListCubit>()..load())`), `bootstrap()`, tests |
| Session scope | `getIt.pushNewScope(scopeName: 'session', init: (g) { ... })` after login; `await getIt.popScope()` on logout disposes every session object |
| Readiness | `await getIt.allReady()` in `bootstrap()` before `runApp` when any `@preResolve`/async singleton exists |
| Disposal | `@LazySingleton(dispose: closeClient)` or `registerLazySingleton(..., dispose: (x) => x.close())` for sockets, streams, DB |
| Provider shadowing | a `BlocProvider<T>` below another `BlocProvider<T>` hides it for that subtree: one provider per type per widget path |
| Throwaway instances | `getIt<XxxCubit>().method()` without a `BlocProvider` creates an unclosed cubit whose state nobody reads — forbidden |

Tests: `setUp(() => configureDependencies(Environment.test))`, `tearDown(() => getIt.reset())`; override a single binding with `getIt.pushNewScope()` + `registerLazySingleton<OrderRepository>(() => FakeOrderRepository())` and `popScope()` in `tearDown`; `getIt.allowReassignment = true` is test-only. Recipes: [examples/testing-recipes.md](examples/testing-recipes.md).

HARD RULE: Cubits and Blocs are `registerFactory`; repositories, sources, stores and `ApiClient` are `registerLazySingleton` bound to their abstract type.
<!-- /IF -->

## 3. Verification

| Check | Where |
|---|---|
| Graph builds | a test constructs the real root with the `test` environment and resolves every app-lifetime object; it runs in CI ([development/testing.md](development/testing.md)) |
| Codegen current | `dart run build_runner build --delete-conflicting-outputs` then `--only-check` in CI ([development/dev-workflow.md](development/dev-workflow.md)) |
| Startup order | DI is built after env + logging + crash reporter and before auth resolution and the router ([architecture/app-startup.md](architecture/app-startup.md)) |
| Flavor values | `AppEnv` comes from `--dart-define-from-file`; the root reads `AppEnv`, never `String.fromEnvironment` elsewhere ([operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md)) |

## Anti-patterns

- `static final instance =` / `X.instance` in `lib/` outside generated code.
- `Dio(`, `FlutterSecureStorage(`, `AppDatabase(` constructed inside `features/`.
- `if (env.flavor == Flavor.dev)` selecting an implementation inside a feature.
- `String.fromEnvironment(` outside `app/env/`.
<!-- IF:mobile.state=riverpod -->
- `ref.watch(orderRepositoryProvider)` inside a widget `build()` — watch the view model.
- `ref.watch(` inside a notifier method — `ref.read`.
- `@Riverpod(keepAlive: true)` on a provider that `ref.watch`es an autoDispose one.
- A route-local `ProviderScope(overrides:` without `dependencies:` on the readers.
- A provider body that constructs a real network client as the "default" instead of `throw UnimplementedError`.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
- `getIt<` or `GetIt.I` inside a widget `build()`, a Cubit or a repository.
- `@injectable` on a repository, `@LazySingleton` on a Cubit.
- `configureDependencies(` called twice without `reset()`; `allowReassignment = true` outside tests.
- `getIt<OrderListCubit>()..load()` with no `BlocProvider` (throwaway instance).
- `registerSingleton(` for an object nobody needs before the first frame.
<!-- /IF -->

See also: [architecture/state-management.md](architecture/state-management.md) · [architecture/app-startup.md](architecture/app-startup.md) · [architecture/architecture.md](architecture/architecture.md) · [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) · [development/testing.md](development/testing.md) · [examples/app-bootstrap-and-router.md](examples/app-bootstrap-and-router.md)
