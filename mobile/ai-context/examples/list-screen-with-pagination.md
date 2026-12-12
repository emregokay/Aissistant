# Example: List Screen with Pagination

Reference implementation of a routed list screen for `tasks`: one sliver scroll tree, `AppSkeleton` over the real rows,
cursor pagination with a request-id guard, `AppRefresh` outside the skeleton, and the `empty` / `error` / `offline` surfaces as
slivers. Rules are normative in [../standards/loading-empty-error-states.md](../standards/loading-empty-error-states.md), [../standards/repositories-and-caching.md](../standards/repositories-and-caching.md)
and [../architecture/state-management.md](../architecture/state-management.md). Versions: skeletonizer 3.0.0 (date unverified) · freezed 4.0.2 (2026-09); the state library is pinned in [../architecture/state-management.md](../architecture/state-management.md).

## 1. List data (shared by both state libraries)

```dart
// lib/features/tasks/presentation/models/task_list_data.dart
// imports: freezed_annotation · package:planlayici/core/errors/failure.dart · …/domain/entities/task.dart, task_filter.dart
part 'task_list_data.freezed.dart';

@freezed
sealed class TaskListData with _$TaskListData {
  const TaskListData._();
  const factory TaskListData({
    @Default(<Task>[]) List<Task> items,
    @Default(TaskFilter()) TaskFilter filter,
    String? nextCursor,                 // opaque, from PagedResult; null == last page
    @Default(false) bool isPaginating,
    Failure? pageFailure,               // last loadMore failure; content stays on screen
  }) = _TaskListData;

  bool get hasMore => nextCursor != null;
  bool get hasActiveFilters => filter != const TaskFilter();
}

// lib/features/tasks/presentation/models/task_placeholders.dart — fed to AppSkeleton, never shown
final kTaskPlaceholders = List<Task>.generate(
  6, (i) => Task(id: TaskId('skeleton-$i'), title: 'Placeholder title text', status: .draft, updatedAt: DateTime.utc(2026)));
```


## 2. View model — `Cubit`

```dart
// lib/features/tasks/presentation/bloc/task_list_cubit.dart
enum TaskListStatus { initial, loading, refreshing, loaded, error }

@freezed
sealed class TaskListState with _$TaskListState {
  const TaskListState._();
  const factory TaskListState({
    @Default(TaskListStatus.initial) TaskListStatus status,
    @Default(TaskListData()) TaskListData data,
    Failure? failure,
  }) = _TaskListState;
}

@injectable
class TaskListCubit extends Cubit<TaskListState> {
  TaskListCubit(this._repo) : super(const TaskListState());
  final TaskRepository _repo;
  int _requestId = 0;

  Future<void> load(TaskFilter filter, {bool keepData = false}) async {
    final id = ++_requestId;
    emit(state.copyWith(status: keepData ? .refreshing : .loading, failure: null,
        data: keepData ? state.data : TaskListData(filter: filter)));
    final result = await _repo.fetchPage(cursor: null, filter: filter);
    if (isClosed || id != _requestId) return;                       // emit-after-close + stale guard
    emit(switch (result) {
      Ok(:final value) => state.copyWith(status: .loaded,
          data: TaskListData(items: value.items, filter: filter, nextCursor: value.nextCursor)),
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

## 3. Screen

The screen reads the view model, derives ONE phase and renders a single `CustomScrollView`. `AppRefresh` wraps
`AppSkeleton`, which wraps the scroll view — never the other order.

```dart
// lib/features/tasks/presentation/screens/task_list_screen.dart
import 'package:material_ui/material_ui.dart';
// + package:planlayici/core/widgets/{app_empty_state,app_error_view,app_refresh,app_scaffold,app_skeleton}.dart
// + …/presentation/models/task_list_data.dart, task_placeholders.dart · …/widgets/task_list_tile.dart, pagination_footer.dart

enum ListPhase { loading, error, empty, content }

/// Library-agnostic body: receives the phase, the data and callbacks. No view-model import here.
class TaskListBody extends StatelessWidget {
  const TaskListBody({super.key, required this.phase, required this.data, required this.failure,
      required this.isOnline, required this.onRefresh, required this.onRetry, required this.onLoadMore,
      required this.onClearFilters});
  final ListPhase phase; final TaskListData data; final Failure? failure; final bool isOnline;
  final Future<void> Function() onRefresh; final VoidCallback onRetry, onLoadMore, onClearFilters;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = phase == .loading ? kTaskPlaceholders : data.items;
    return AppRefresh(
      onRefresh: onRefresh,                         // OUTSIDE AppSkeleton: a skeletonized indicator never spins
      child: AppSkeleton(
        enabled: phase == .loading,                 // 200 ms guard lives inside AppSkeleton
        child: CustomScrollView(slivers: [
          SliverSafeArea(bottom: false, sliver: SliverToBoxAdapter(child: TaskFilterBar(filter: data.filter))),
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
                    : AppEmptyAction(label: l10n.createTask, onPressed: () => const CreateTaskRoute().push<void>(context)))),
            .loading || .content => SliverList.builder(
                itemCount: items.length + (data.hasMore && phase == .content ? 1 : 0),
                itemBuilder: (context, i) {
                  if (i == items.length) {
                    return PaginationFooter(isLoading: data.isPaginating, failure: data.pageFailure, onRetry: onRetry);
                  }
                  if (phase == .content && i >= items.length - 5 && data.hasMore && !data.isPaginating) {
                    WidgetsBinding.instance.addPostFrameCallback((_) => onLoadMore()); // trigger 5 items before the end (screen-anatomy contract)
                  }
                  return TaskListTile(item: items[i]);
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
`AppErrorView.compact(failure:, onRetry:)` on `pageFailure`, else `SizedBox.shrink()` — contract in [../standards/screen-anatomy-and-patterns.md](../standards/screen-anatomy-and-patterns.md).

```dart
class TaskListScreen extends StatelessWidget {
  const TaskListScreen({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) => getIt<TaskListCubit>()..load(const TaskFilter()),
        child: BlocConsumer<TaskListCubit, TaskListState>(
          listenWhen: (p, n) => p.failure == null && n.failure != null && n.data.items.isNotEmpty,
          listener: (context, s) => showAppSnackBar(context, s.failure!.message(context.l10n), variant: .error),
          builder: (context, s) {
            final cubit = context.read<TaskListCubit>();
            final isOnline = context.select((ConnectivityCubit c) => c.state.isOnline);
            final phase = switch (s.status) {
              .initial || .loading => ListPhase.loading,
              .error when s.data.items.isEmpty => ListPhase.error,
              _ when s.data.items.isEmpty => ListPhase.empty,
              _ => ListPhase.content,
            };
            return AppScaffold(
              appBar: AppBar(title: Text(context.l10n.tasksTitle)),
              body: TaskListBody(phase: phase, data: s.data, failure: s.failure, isOnline: isOnline,
                  onRefresh: cubit.refresh, onRetry: cubit.refresh, onLoadMore: cubit.loadMore,
                  onClearFilters: () => cubit.load(const TaskFilter())),
            );
          },
        ),
      );
}
```

## 4. Tests

```dart
// test/features/tasks/presentation/task_list_test.dart — pins the guards; no wall-clock waits (development/testing.md)
test('stale filter response is dropped', () => fakeAsync((async) {
  final repo = FakeTaskRepository()..latency = {'a': 50, 'b': 10}; // ms per filter.query — a answers AFTER b (fake from examples/testing-recipes.md)
  final cubit = TaskListCubit(repo);
  unawaited(cubit.load(const TaskFilter(query: 'a'))); unawaited(cubit.load(const TaskFilter(query: 'b')));
  async.elapse(const Duration(milliseconds: 60));                  // b lands at 10 ms, a at 50 ms — a is dropped by request id
  expect(cubit.state.data.filter.query, 'b');
}));

testWidgets('skeleton appears after the 200 ms guard, then empty state with the noData variant', (tester) async {
  await pumpScreen(tester, const TaskListScreen(), scope: scopeWith(FakeTaskRepository.empty()), body: (tester) async {
    await tester.pump(const Duration(milliseconds: 100)); expect(find.byType(Skeletonizer), findsNothing); // guard window: nothing flashes
    await tester.pump(const Duration(milliseconds: 150)); expect(find.byType(AppSkeleton), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));                 // never pumpAndSettle with a shimmer
    expect(tester.widget<AppEmptyState>(find.byType(AppEmptyState)).variant, AppEmptyVariant.noData);
  }); // pumpScreen + scopeWith: examples/testing-recipes.md; runs light + dark
}); // also pinned: a page-2 failure keeps every TaskListTile on screen and shows one compact AppErrorView in the footer
```

See also: [../standards/loading-empty-error-states.md](../standards/loading-empty-error-states.md) · [../standards/repositories-and-caching.md](../standards/repositories-and-caching.md) · [../standards/screen-anatomy-and-patterns.md](../standards/screen-anatomy-and-patterns.md) · [../architecture/state-management.md](../architecture/state-management.md) · [../development/testing.md](../development/testing.md) · [feature-example.md](feature-example.md)
