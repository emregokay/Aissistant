# Example: List Screen with Pagination

Reference implementation of a routed list screen for `{{RESOURCES}}`: one sliver scroll tree, `AppSkeleton` over the real rows,
cursor pagination with a request-id guard, `AppRefresh` outside the skeleton, and the `empty` / `error` / `offline` surfaces as
slivers. Rules are normative in [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md), [standards/repositories-and-caching.md](standards/repositories-and-caching.md)
and [architecture/state-management.md](architecture/state-management.md). Versions: skeletonizer 3.0.0 (date unverified) · freezed 4.0.2 (2026-09); the state library is pinned in [architecture/state-management.md](architecture/state-management.md).

## 1. List data (shared by both state libraries)

```dart
// lib/features/{{RESOURCES}}/presentation/models/{{RESOURCE}}_list_data.dart
// imports: freezed_annotation · package:{{PACKAGE_NAME}}/core/errors/failure.dart · …/domain/entities/{{RESOURCE}}.dart, {{RESOURCE}}_filter.dart
part '{{RESOURCE}}_list_data.freezed.dart';

@freezed
sealed class {{RESOURCE_CLASS}}ListData with _${{RESOURCE_CLASS}}ListData {
  const {{RESOURCE_CLASS}}ListData._();
  const factory {{RESOURCE_CLASS}}ListData({
    @Default(<{{RESOURCE_CLASS}}>[]) List<{{RESOURCE_CLASS}}> items,
    @Default({{RESOURCE_CLASS}}Filter()) {{RESOURCE_CLASS}}Filter filter,
    String? nextCursor,                 // opaque, from PagedResult; null == last page
    @Default(false) bool isPaginating,
    Failure? pageFailure,               // last loadMore failure; content stays on screen
  }) = _{{RESOURCE_CLASS}}ListData;

  bool get hasMore => nextCursor != null;
  bool get hasActiveFilters => filter != const {{RESOURCE_CLASS}}Filter();
}

// lib/features/{{RESOURCES}}/presentation/models/{{RESOURCE}}_placeholders.dart — fed to AppSkeleton, never shown
final k{{RESOURCE_CLASS}}Placeholders = List<{{RESOURCE_CLASS}}>.generate(
  6, (i) => {{RESOURCE_CLASS}}(id: {{RESOURCE_CLASS}}Id('skeleton-$i'), title: 'Placeholder title text', status: .draft, updatedAt: DateTime.utc(2026)));
```

<!-- IF:mobile.state=riverpod -->
## 2. View model — `AsyncNotifier`

```dart
// lib/features/{{RESOURCES}}/presentation/providers/{{RESOURCE}}_list_provider.dart
// imports: riverpod_annotation · package:{{PACKAGE_NAME}}/core/errors/result.dart · …/domain/repositories/{{RESOURCE}}_repository.dart · …/models/{{RESOURCE}}_list_data.dart
part '{{RESOURCE}}_list_provider.g.dart';

@riverpod
class {{RESOURCE_CLASS}}List extends _${{RESOURCE_CLASS}}List {
  int _requestId = 0;

  @override
  Future<{{RESOURCE_CLASS}}ListData> build() => _firstPage(const {{RESOURCE_CLASS}}Filter());

  Future<{{RESOURCE_CLASS}}ListData> _firstPage({{RESOURCE_CLASS}}Filter filter) async {
    final repo = ref.read({{RESOURCE}}RepositoryProvider);
    return switch (await repo.fetchPage(cursor: null, filter: filter)) {
      Ok(:final value) => {{RESOURCE_CLASS}}ListData(items: value.items, filter: filter, nextCursor: value.nextCursor),
      Err(:final failure) => throw failure, // → AsyncError(failure); the Failure is the error object
    };
  }

  /// User-driven reload with new params: request-id guard — the newest filter wins, skeleton shown.
  Future<void> setFilter({{RESOURCE_CLASS}}Filter filter) async {
    final id = ++_requestId;
    state = const AsyncLoading();                                   // drops data on purpose: a new list
    final next = await AsyncValue.guard(() => _firstPage(filter));
    if (!ref.mounted || id != _requestId) return;                   // stale success AND stale error dropped
    state = next;
  }

  /// Pull-to-refresh / resume: same params → keep data, isRefreshing == true, no skeleton.
  Future<void> refresh() async {
    final current = state.value;
    if (current == null) return setFilter(const {{RESOURCE_CLASS}}Filter());
    final id = ++_requestId;
    state = const AsyncLoading<{{RESOURCE_CLASS}}ListData>().copyWithPrevious(state);
    final next = await AsyncValue.guard(() => _firstPage(current.filter));
    if (!ref.mounted || id != _requestId) return;
    state = next.hasError ? next.copyWithPrevious(state) : next;    // hasError && hasValue → snackbar, content stays
  }

  /// Busy-return on isPaginating; the cursor equality check ties the page to the list it extends.
  Future<void> loadMore() async {
    final data = state.value;
    if (data == null || data.isPaginating || !data.hasMore) return;
    final cursor = data.nextCursor;
    state = AsyncData(data.copyWith(isPaginating: true, pageFailure: null));
    final result = await ref.read({{RESOURCE}}RepositoryProvider).fetchPage(cursor: cursor, filter: data.filter);
    if (!ref.mounted) return;
    final current = state.value;
    if (current == null || current.nextCursor != cursor) return;   // list was refreshed/refiltered meanwhile
    state = AsyncData(switch (result) {
      Ok(:final value) => current.copyWith(
          items: [...current.items, ...value.items.where((n) => !current.items.any((o) => o.id == n.id))],
          nextCursor: value.nextCursor, isPaginating: false),
      Err(:final failure) => current.copyWith(isPaginating: false, pageFailure: failure),
    });
  }
}
```
<!-- /IF -->

<!-- IF:mobile.state=bloc -->
## 2. View model — `Cubit`

```dart
// lib/features/{{RESOURCES}}/presentation/bloc/{{RESOURCE}}_list_cubit.dart
enum {{RESOURCE_CLASS}}ListStatus { initial, loading, refreshing, loaded, error }

@freezed
sealed class {{RESOURCE_CLASS}}ListState with _${{RESOURCE_CLASS}}ListState {
  const {{RESOURCE_CLASS}}ListState._();
  const factory {{RESOURCE_CLASS}}ListState({
    @Default({{RESOURCE_CLASS}}ListStatus.initial) {{RESOURCE_CLASS}}ListStatus status,
    @Default({{RESOURCE_CLASS}}ListData()) {{RESOURCE_CLASS}}ListData data,
    Failure? failure,
  }) = _{{RESOURCE_CLASS}}ListState;
}

@injectable
class {{RESOURCE_CLASS}}ListCubit extends Cubit<{{RESOURCE_CLASS}}ListState> {
  {{RESOURCE_CLASS}}ListCubit(this._repo) : super(const {{RESOURCE_CLASS}}ListState());
  final {{RESOURCE_CLASS}}Repository _repo;
  int _requestId = 0;

  Future<void> load({{RESOURCE_CLASS}}Filter filter, {bool keepData = false}) async {
    final id = ++_requestId;
    emit(state.copyWith(status: keepData ? .refreshing : .loading, failure: null,
        data: keepData ? state.data : {{RESOURCE_CLASS}}ListData(filter: filter)));
    final result = await _repo.fetchPage(cursor: null, filter: filter);
    if (isClosed || id != _requestId) return;                       // emit-after-close + stale guard
    emit(switch (result) {
      Ok(:final value) => state.copyWith(status: .loaded,
          data: {{RESOURCE_CLASS}}ListData(items: value.items, filter: filter, nextCursor: value.nextCursor)),
      Err(:final failure) => state.copyWith(status: .error, failure: failure), // data untouched
    });
  }

  Future<void> refresh() => load(state.data.filter, keepData: state.data.items.isNotEmpty);

  Future<void> loadMore() async {
    final data = state.data;
    if (data.isPaginating || !data.hasMore || state.status == .loading) return;
    final cursor = data.nextCursor;
    emit(state.copyWith(data: data.copyWith(isPaginating: true, pageFailure: null)));
    final result = await _repo.fetchPage(cursor: cursor, filter: data.filter);
    if (isClosed || state.data.nextCursor != cursor) return;
    emit(state.copyWith(data: switch (result) {
      Ok(:final value) => state.data.copyWith(isPaginating: false, nextCursor: value.nextCursor,
          items: [...state.data.items, ...value.items.where((n) => !state.data.items.any((o) => o.id == n.id))]),
      Err(:final failure) => state.data.copyWith(isPaginating: false, pageFailure: failure),
    }));
  }
}
```
<!-- /IF -->

## 3. Screen

The screen reads the view model, derives ONE phase and renders a single `CustomScrollView`. `AppRefresh` wraps
`AppSkeleton`, which wraps the scroll view — never the other order.

```dart
// lib/features/{{RESOURCES}}/presentation/screens/{{RESOURCE}}_list_screen.dart
import 'package:material_ui/material_ui.dart';
// + package:{{PACKAGE_NAME}}/core/widgets/{app_empty_state,app_error_view,app_refresh,app_scaffold,app_skeleton}.dart
// + …/presentation/models/{{RESOURCE}}_list_data.dart, {{RESOURCE}}_placeholders.dart · …/widgets/{{RESOURCE}}_list_tile.dart, pagination_footer.dart

enum ListPhase { loading, error, empty, content }

/// Library-agnostic body: receives the phase, the data and callbacks. No view-model import here.
class {{RESOURCE_CLASS}}ListBody extends StatelessWidget {
  const {{RESOURCE_CLASS}}ListBody({super.key, required this.phase, required this.data, required this.failure,
      required this.isOnline, required this.onRefresh, required this.onRetry, required this.onLoadMore,
      required this.onClearFilters});
  final ListPhase phase; final {{RESOURCE_CLASS}}ListData data; final Failure? failure; final bool isOnline;
  final Future<void> Function() onRefresh; final VoidCallback onRetry, onLoadMore, onClearFilters;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = phase == .loading ? k{{RESOURCE_CLASS}}Placeholders : data.items;
    return AppRefresh(
      onRefresh: onRefresh,                         // OUTSIDE AppSkeleton: a skeletonized indicator never spins
      child: AppSkeleton(
        enabled: phase == .loading,                 // 200 ms guard lives inside AppSkeleton
        child: CustomScrollView(slivers: [
          SliverSafeArea(bottom: false, sliver: SliverToBoxAdapter(child: {{RESOURCE_CLASS}}FilterBar(filter: data.filter))),
          switch (phase) {
            .error when failure case NetworkFailure() || TimeoutFailure() when !isOnline =>
              SliverFillRemaining(hasScrollBody: false,
                  child: AppEmptyState(variant: .offline, action: AppEmptyAction(label: l10n.retry, onPressed: onRetry))),
            .error when failure case ForbiddenFailure() =>
              SliverFillRemaining(hasScrollBody: false, child: const AppEmptyState(variant: .noPermission)),
            .error => SliverFillRemaining(hasScrollBody: false, child: AppErrorView(failure: failure!, onRetry: onRetry)),
            .empty => SliverFillRemaining(hasScrollBody: false, child: AppEmptyState(
                variant: data.hasActiveFilters ? .noResults : .noData,
                action: data.hasActiveFilters
                    ? AppEmptyAction(label: l10n.clearFilters, onPressed: onClearFilters)
                    : AppEmptyAction(label: l10n.create{{RESOURCE_CLASS}}, onPressed: () => const Create{{RESOURCE_CLASS}}Route().push<void>(context)))),
            .loading || .content => SliverList.builder(
                itemCount: items.length + (data.hasMore && phase == .content ? 1 : 0),
                itemBuilder: (context, i) {
                  if (i == items.length) {
                    return PaginationFooter(isLoading: data.isPaginating, failure: data.pageFailure, onRetry: onRetry);
                  }
                  if (phase == .content && i >= items.length - 5 && data.hasMore && !data.isPaginating) {
                    WidgetsBinding.instance.addPostFrameCallback((_) => onLoadMore()); // trigger 5 items before the end (screen-anatomy contract)
                  }
                  return {{RESOURCE_CLASS}}ListTile(item: items[i]);
                }),
          },
          SliverPadding(padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
        ]),
      ),
    );
  }
}
```

`PaginationFooter` (`presentation/widgets/pagination_footer.dart`) renders a 56 dp row with `AppProgress.circular(size: 24)` while loading,
`AppErrorView.compact(failure:, onRetry:)` on `pageFailure`, else `SizedBox.shrink()` — contract in [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md).

<!-- IF:mobile.state=riverpod -->
```dart
class {{RESOURCE_CLASS}}ListScreen extends ConsumerWidget {
  const {{RESOURCE_CLASS}}ListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch({{RESOURCE}}ListProvider);
    final notifier = ref.read({{RESOURCE}}ListProvider.notifier);
    final isOnline = ref.watch(connectivityProvider.select((c) => c.isOnline));
    ref.listen({{RESOURCE}}ListProvider, (prev, next) {              // refresh failed with data on screen → snackbar
      if (next.hasError && next.hasValue && !(prev?.hasError ?? false)) {
        showAppSnackBar(context, (next.error! as Failure).message(context.l10n), variant: .error);
      }
    });
    final phase = switch (async) {
      AsyncValue(isLoading: true, hasValue: false) => ListPhase.loading,
      AsyncValue(hasError: true, hasValue: false) => ListPhase.error,
      AsyncValue(:final value?) when value.items.isEmpty => ListPhase.empty,
      _ => ListPhase.content,
    };
    return AppScaffold(
      appBar: AppBar(title: Text(context.l10n.{{RESOURCES}}Title)),
      body: {{RESOURCE_CLASS}}ListBody(
        phase: phase, data: async.value ?? const {{RESOURCE_CLASS}}ListData(), failure: async.error as Failure?,
        isOnline: isOnline, onRefresh: notifier.refresh, onRetry: notifier.refresh, onLoadMore: notifier.loadMore,
        onClearFilters: () => notifier.setFilter(const {{RESOURCE_CLASS}}Filter()),
      ),
    );
  }
}
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
class {{RESOURCE_CLASS}}ListScreen extends StatelessWidget {
  const {{RESOURCE_CLASS}}ListScreen({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) => getIt<{{RESOURCE_CLASS}}ListCubit>()..load(const {{RESOURCE_CLASS}}Filter()),
        child: BlocConsumer<{{RESOURCE_CLASS}}ListCubit, {{RESOURCE_CLASS}}ListState>(
          listenWhen: (p, n) => p.failure == null && n.failure != null && n.data.items.isNotEmpty,
          listener: (context, s) => showAppSnackBar(context, s.failure!.message(context.l10n), variant: .error),
          builder: (context, s) {
            final cubit = context.read<{{RESOURCE_CLASS}}ListCubit>();
            final isOnline = context.select((ConnectivityCubit c) => c.state.isOnline);
            final phase = switch (s.status) {
              .initial || .loading => ListPhase.loading,
              .error when s.data.items.isEmpty => ListPhase.error,
              _ when s.data.items.isEmpty => ListPhase.empty,
              _ => ListPhase.content,
            };
            return AppScaffold(
              appBar: AppBar(title: Text(context.l10n.{{RESOURCES}}Title)),
              body: {{RESOURCE_CLASS}}ListBody(phase: phase, data: s.data, failure: s.failure, isOnline: isOnline,
                  onRefresh: cubit.refresh, onRetry: cubit.refresh, onLoadMore: cubit.loadMore,
                  onClearFilters: () => cubit.load(const {{RESOURCE_CLASS}}Filter())),
            );
          },
        ),
      );
}
```
<!-- /IF -->

## 4. Tests

```dart
// test/features/{{RESOURCES}}/presentation/{{RESOURCE}}_list_test.dart — pins the guards; no wall-clock waits (development/testing.md)
test('stale filter response is dropped', () => fakeAsync((async) {
  final repo = Fake{{RESOURCE_CLASS}}Repository()..latency = {'a': 50, 'b': 10}; // ms per filter.query — a answers AFTER b (fake from examples/testing-recipes.md)
<!-- IF:mobile.state=riverpod -->
  final container = ProviderContainer.test(overrides: [{{RESOURCE}}RepositoryProvider.overrideWithValue(repo)]);
  final n = container.read({{RESOURCE}}ListProvider.notifier);
  async.elapse(const Duration(milliseconds: 100));                 // first page settles
  unawaited(n.setFilter(const {{RESOURCE_CLASS}}Filter(query: 'a'))); unawaited(n.setFilter(const {{RESOURCE_CLASS}}Filter(query: 'b')));
  async.elapse(const Duration(milliseconds: 60));                  // b lands at 10 ms, a at 50 ms — a is dropped by request id
  expect(container.read({{RESOURCE}}ListProvider).requireValue.filter.query, 'b');
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
  final cubit = {{RESOURCE_CLASS}}ListCubit(repo);
  unawaited(cubit.load(const {{RESOURCE_CLASS}}Filter(query: 'a'))); unawaited(cubit.load(const {{RESOURCE_CLASS}}Filter(query: 'b')));
  async.elapse(const Duration(milliseconds: 60));                  // b lands at 10 ms, a at 50 ms — a is dropped by request id
  expect(cubit.state.data.filter.query, 'b');
<!-- /IF -->
}));

testWidgets('skeleton appears after the 200 ms guard, then empty state with the noData variant', (tester) async {
  await pumpScreen(tester, const {{RESOURCE_CLASS}}ListScreen(), scope: scopeWith(Fake{{RESOURCE_CLASS}}Repository.empty()), body: (tester) async {
    await tester.pump(const Duration(milliseconds: 100)); expect(find.byType(Skeletonizer), findsNothing); // guard window: nothing flashes
    await tester.pump(const Duration(milliseconds: 150)); expect(find.byType(AppSkeleton), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));                 // never pumpAndSettle with a shimmer
    expect(tester.widget<AppEmptyState>(find.byType(AppEmptyState)).variant, AppEmptyVariant.noData);
  }); // pumpScreen + scopeWith: examples/testing-recipes.md; runs light + dark
}); // also pinned: a page-2 failure keeps every {{RESOURCE_CLASS}}ListTile on screen and shows one compact AppErrorView in the footer
```

See also: [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) · [standards/repositories-and-caching.md](standards/repositories-and-caching.md) · [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) · [architecture/state-management.md](architecture/state-management.md) · [development/testing.md](development/testing.md) · [examples/feature-example.md](examples/feature-example.md)
