# Example: the `tasks` feature end to end

One feature through every layer — DTO → entity → sources → repository → view model → screens → routes → tests — with the exact names of
[../architecture/project-structure.md](../architecture/project-structure.md); each fence names its file. Rules live with their owners (linked per section);
this file shows the shape to copy and rename. The list screen and its view model are [list-screen-with-pagination.md](list-screen-with-pagination.md);
this file adds the data layers, the detail screen and the wiring. Versions: freezed 4.0.2 (2026-09) · json_serializable 6.14.1 (2026-08) · go_router 18.0.2 (2026-09) · drift 2.35.1 (2026-10); the state library's version sits beside its wiring in §5.

| Call | Returns | Failures the UI distinguishes |
|---|---|---|
| `GET /v1/tasks?cursor&limit=20&q&status` | `data: [task…]`, `meta.next_cursor` | `NetworkFailure`/`TimeoutFailure` → offline/retry · `ForbiddenFailure` → no-permission |
| `GET /v1/tasks/:id` with `If-None-Match` | `data: task` or 304 | `NotFoundFailure` → in-place error view, never a redirect |
| `PATCH /v1/tasks/:id` `{"note"}` | `data: task` (server truth) | `ValidationFailure(fields)` → field error · others → rollback + snack bar |

## 1. DTO and mapper (`data/dto/`)

```dart
// lib/features/tasks/data/dto/task_dto.dart — list and detail share one shape; split a TaskSummaryDto the day they diverge
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:planlayici/features/tasks/domain/entities/task.dart';
part 'task_dto.freezed.dart'; part 'task_dto.g.dart';
@freezed abstract class TaskDto with _$TaskDto {
  const factory TaskDto({
    required String id, required String title, required DateTime updatedAt,   // ISO-8601 with offset; snake_case via build.yaml
    @JsonKey(unknownEnumValue: TaskStatusDto.unknown) @Default(TaskStatusDto.unknown) TaskStatusDto status,
    String? note,                                               // omitted by the list endpoint
  }) = _TaskDto;
  factory TaskDto.fromJson(Map<String, Object?> json) => _$TaskDtoFromJson(json);
}
@JsonEnum(fieldRename: FieldRename.snake) enum TaskStatusDto { draft, active, archived, unknown }
extension TaskDtoMapper on TaskDto {
  Task toEntity() {
    if (title.trim().isEmpty) throw const FormatException('task: empty title'); // invariant → Err via ErrorMapper
    return Task(
      id: TaskId(id), title: title.trim(), updatedAt: updatedAt.toUtc(), note: note ?? '',
      status: switch (status) { .draft => .draft, .active => .active, .archived => .archived, .unknown => .unknown },
    );
  }
}
```
The outgoing body is `UpdateTaskNoteDto({required String note})` in the same folder (`toJson` only). Conventions (`build.yaml`, `unknown` members, no hard casts): [../standards/models-and-serialization.md](../standards/models-and-serialization.md).

## 2. Entity, filter and repository interface (`domain/`)

```dart
// lib/features/tasks/domain/entities/task.dart
extension type const TaskId(String value) {}
enum TaskStatus { draft, active, archived, unknown }
@freezed abstract class Task with _$Task {
  const Task._();
  const factory Task({required TaskId id, required String title, required TaskStatus status,
      required DateTime updatedAt, @Default('') String note}) = _Task;
  bool get isEditable => status != .archived;                 // derived, never stored
}
// lib/features/tasks/domain/entities/task_filter.dart — a value type: valid family parameter and CacheKey variant
@freezed abstract class TaskFilter with _$TaskFilter {
  const TaskFilter._();
  const factory TaskFilter({@Default('') String query, TaskStatus? status}) = _TaskFilter;
  String get cacheVariant => '${query.trim().toLowerCase()}|${status?.name ?? ''}';
}
// lib/features/tasks/domain/repositories/task_repository.dart
abstract interface class TaskRepository {
  Stream<List<Task>> watchAll();                                  // cache-first; never errors
  Future<Result<PagedResult<Task>>> fetchPage({String? cursor, TaskFilter? filter});   // null filter == const TaskFilter()
  Future<Result<Task>> fetchById(TaskId id, {bool forceRefresh = false});
  Future<Result<Task>> updateNote(TaskId id, String note);
}
```
`watch*`/`fetch*`/`update*` semantics, TTLs and the invalidation table: [../standards/repositories-and-caching.md](../standards/repositories-and-caching.md).

## 3. Sources (`data/sources/`)

```dart
// lib/features/tasks/data/sources/task_remote_source.dart — the only file that knows the paths; Ok(null) == 304
final class TaskRemoteSource {
  const TaskRemoteSource(this._client);
  final ApiClient _client;
  static const _path = '/tasks';
  Future<Result<PagedResult<TaskDto>?>> fetchPage({String? cursor, required TaskFilter filter, String? etag, CancelToken? cancelToken}) =>
      _client.getPage(_path, etag: etag, cancelToken: cancelToken, decodeItem: TaskDto.fromJson, query: {'limit': 20,
        if (cursor != null) 'cursor': cursor, if (filter.query.trim().isNotEmpty) 'q': filter.query.trim(), if (filter.status != null) 'status': filter.status!.name});
  Future<Result<Fetched<TaskDto>?>> fetchById(String id, {String? etag, CancelToken? cancelToken}) => _client.get(_segment(id), etag: etag, cancelToken: cancelToken, decode: _one);
  Future<Result<TaskDto>> updateNote(String id, UpdateTaskNoteDto body) => _client.patch(_segment(id), body: body.toJson(), decode: _one);
  static TaskDto _one(Object? json) => TaskDto.fromJson(json! as Map<String, Object?>); // ApiEnvelope.parse proved `data` is a map
  static String _segment(String id) => '$_path/${Uri.encodeComponent(id)}';
}
```
`getPage` decodes `data` as a list plus `meta.next_cursor` / `meta.request_id` / the `ETag` header into `PagedResult`; `get` wraps one DTO in `Fetched` (value, etag, requestId) — the ETag never lives on a DTO ([api-client.md](api-client.md), [../standards/networking.md](../standards/networking.md)).

```dart
// lib/features/tasks/data/sources/task_local_source.dart — DAO over core/storage/tables/tasks.dart
@DriftAccessor(tables: [TaskRows, CacheMeta])
final class TaskLocalSource extends DatabaseAccessor<AppDatabase> with _$TaskLocalSourceMixin {
  TaskLocalSource(super.db);
  Stream<List<TaskRow>> watchAll() => (select(taskRows)..orderBy([(r) => OrderingTerm.desc(r.updatedAt)])).watch();
  Future<TaskRow?> byId(String id) => (select(taskRows)..where((r) => r.id.equals(id))).getSingleOrNull();
  Future<void> upsertAll(Iterable<TaskRow> rows) => batch((b) => b.insertAllOnConflictUpdate(taskRows, rows));
  // meta(CacheKey) / setMeta(CacheKey, {etag}) / invalidate(CacheKey): select / insertOnConflictUpdate / delete on cacheMeta keyed by key.join('|')
}
```
Tables, `CacheMeta` and `AppDatabase` registration: [../standards/local-storage-and-offline.md](../standards/local-storage-and-offline.md).

## 4. Repository implementation (`data/repositories/`)

```dart
// lib/features/tasks/data/repositories/task_repository_impl.dart — mapping and caching happen here only
final class TaskRepositoryImpl implements TaskRepository {
  TaskRepositoryImpl({required TaskRemoteSource remote, required TaskLocalSource local}) : _remote = remote, _local = local;
  final TaskRemoteSource _remote;
  final TaskLocalSource _local;
  @override Stream<List<Task>> watchAll() {       // SWR + ETag + in-flight dedupe: the block in repositories-and-caching.md
    unawaited(_revalidateList()); return _local.watchAll().map((rows) => rows.map((r) => r.toEntity()).toList(growable: false));
  }
  @override Future<Result<PagedResult<Task>>> fetchPage({String? cursor, TaskFilter? filter}) =>
      _guard(() async => switch (await _remote.fetchPage(cursor: cursor, filter: filter ?? const TaskFilter())) {
        Ok(value: null) => const Err(UnknownFailure()),           // 304 to a request that sent no ETag: contract violation
        Ok(:final value?) => Ok(await _storePage(value)),
        Err(:final failure) => Err(failure),
      });
  @override Future<Result<Task>> fetchById(TaskId id, {bool forceRefresh = false}) => _guard(() async {
    final key = ('tasks', 'detail', id.value);
    final cached = await _local.byId(id.value); final meta = await _local.meta(key);
    return switch (await _remote.fetchById(id.value, etag: meta?.etag)) {
      Ok(value: null) when cached != null => Ok(cached.toEntity()),            // 304: the row is the truth
      Ok(value: null) => const Err(CacheFailure()),               // 304 but no row: the ETag outlived the row
      Ok(value: Fetched(:final value, :final etag)) => Ok(await _store(key, value, etag: etag)),   // ETag from the response, never the DTO
      Err(failure: NetworkFailure() || TimeoutFailure()) when cached != null => Ok(cached.toEntity()), // offline: last known
      Err(:final failure) => Err(failure),
    };
  });
  @override Future<Result<Task>> updateNote(TaskId id, String note) => _guard(() async {
    final result = await _remote.updateNote(id.value, UpdateTaskNoteDto(note: note));
    await _local.invalidate(('tasks', 'search'));        // cache_meta rows only; the list tier shares the table and re-emits
    return switch (result) {
      Ok(:final value) => Ok(await _store(('tasks', 'detail', id.value), value)), // server body, never the request body
      Err(:final failure) => Err(failure),
    };
  });
  /// Every throw from Drift or a mapper ends here; nothing above this file sees an exception or a DTO.
  Future<Result<T>> _guard<T>(Future<Result<T>> Function() body) async {
    try { return await body(); } on Exception catch (e, s) { return Err(ErrorMapper.toFailure(e, s)); }
  }
  Future<Task> _store(CacheKey key, TaskDto dto, {String? etag}) async {
    final entity = dto.toEntity();                              // may throw FormatException → _guard
    await _local.transaction(() async { await _local.upsertAll([entity.toRow()]); await _local.setMeta(key, etag: etag); });
    return entity;
  }
  Future<PagedResult<Task>> _storePage(PagedResult<TaskDto> page) async {
    final items = page.items.map((d) => d.toEntity()).toList(growable: false); await _local.upsertAll(items.map((e) => e.toRow()));
    return PagedResult(items: items, nextCursor: page.nextCursor, requestId: page.requestId);
  }
}
```

## 5. View model (`presentation/`)

The list view model (first page, request-id guard, `loadMore`) is in [list-screen-with-pagination.md](list-screen-with-pagination.md); the detail view model adds an optimistic mutation with rollback ([../architecture/state-management.md](../architecture/state-management.md) §5).

```dart
// lib/features/tasks/presentation/bloc/task_detail_cubit.dart (+ task_detail_state.dart) — same optimistic contract (flutter_bloc 9.1.1, 2025-05)
enum TaskDetailStatus { loading, loaded, error }
@freezed sealed class TaskDetailState with _$TaskDetailState {
  const factory TaskDetailState({@Default(TaskDetailStatus.loading) TaskDetailStatus status,
      Task? item, Failure? failure}) = _TaskDetailState;
}
@injectable class TaskDetailCubit extends Cubit<TaskDetailState> {
  TaskDetailCubit(this._repo, @factoryParam this.id) : super(const TaskDetailState());
  final TaskRepository _repo; final String id;
  Future<void> load() async {
    emit(state.copyWith(status: .loading, failure: null));     // item kept: keep-last-data
    final result = await _repo.fetchById(TaskId(id)); if (isClosed) return;
    emit(switch (result) { Ok(:final value) => state.copyWith(status: .loaded, item: value), Err(:final failure) => state.copyWith(status: .error, failure: failure) });
  }
  Future<void> updateNote(String note) async {
    final previous = state; final current = state.item;
    if (current == null || !current.isEditable) return;
    emit(state.copyWith(item: current.copyWith(note: note), failure: null));   // optimistic
    final result = await _repo.updateNote(current.id, note); if (isClosed) return;
    emit(switch (result) { Ok(:final value) => state.copyWith(item: value), Err(:final failure) => previous.copyWith(failure: failure) });   // rollback
  }
}
```
`TaskRepositoryImpl` carries `@LazySingleton(as: TaskRepository)`; both sources are `@lazySingleton` ([../architecture/dependency-injection.md](../architecture/dependency-injection.md)).

## 6. Routes and screens

```dart
// lib/app/router/routes.dart — the feature's two routes inside the tasks shell branch (examples/app-bootstrap-and-router.md §3)
@TypedGoRoute<TaskListRoute>(path: '/tasks', name: 'tasks_list', routes: [TypedGoRoute<TaskDetailRoute>(path: ':id', name: 'task_detail')])
class TaskListRoute extends GoRouteData with $TaskListRoute {
  const TaskListRoute();
  @override Widget build(BuildContext context, GoRouterState state) => const TaskListScreen();
}
class TaskDetailRoute extends GoRouteData with $TaskDetailRoute {
  const TaskDetailRoute({required this.id}); final String id;
  static final $parentNavigatorKey = rootNavigatorKey;        // covers the NavigationBar
  @override Page<void> buildPage(BuildContext context, GoRouterState state) =>
      AppPage(key: state.pageKey, restorationId: 'task_$id', child: TaskDetailScreen(id: id));
}
```

```dart
// lib/features/tasks/presentation/screens/task_detail_screen.dart — Detail anatomy; the body knows no state library
import 'package:material_ui/material_ui.dart';
// + core/widgets/{app_scaffold,app_card,app_badge,app_button,app_error_view,app_skeleton,app_sheet,app_snack_bar}.dart · core/l10n · core/utils/formatters.dart
class TaskDetailBody extends StatelessWidget {
  const TaskDetailBody({super.key, required this.item, required this.isLoading, required this.failure, required this.onRetry});
  final Task? item; final bool isLoading; final Failure? failure; final VoidCallback onRetry;
  @override Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (item == null && failure != null) return AppErrorView(failure: failure!, onRetry: onRetry); // NotFound renders here, no redirect
    final it = item ?? kTaskPlaceholder;        // skeleton over the REAL layout
    return AppSkeleton(enabled: isLoading && item == null, child: CustomScrollView(slivers: [
      SliverAppBar.medium(title: Text(it.title)),
      SliverPadding(padding: EdgeInsets.all(context.tokens.space.lg), sliver: SliverList.list(children: [
        AppCard(tone: .raised, child: Column(crossAxisAlignment: .start, children: [
          AppBadge(label: l10n.taskStatus(it.status.name),
              tone: switch (it.status) { .active => .success, .draft => .info, .archived || .unknown => .neutral }),
          SizedBox(height: context.tokens.space.sm), Text(l10n.updatedAt(Formatters.relative(context, it.updatedAt)), style: context.text.bodySmall),
        ])),
        SizedBox(height: context.tokens.space.lg), Text(it.note.isEmpty ? l10n.noteEmpty : it.note, style: context.text.bodyLarge),
      ])),
    ]));
  }
}
```

```dart
// routes.dart (bloc): TaskDetailRoute.buildPage wraps the screen — the ONLY getIt< outside app/di/ (dependency-injection.md)
//   BlocProvider(create: (_) => getIt<TaskDetailCubit>(param1: id)..load(), child: TaskDetailScreen(id: id))
// TaskDetailScreen (bloc): a StatelessWidget whose build() returns this; body, button and sheet are the same widgets
BlocConsumer<TaskDetailCubit, TaskDetailState>(
    listenWhen: (p, n) => p.failure == null && n.failure != null && n.item != null,   // rollback → snack bar, outside build
    listener: (context, s) => showAppSnackBar(context, s.failure!.message(context.l10n), variant: .error),
    builder: (context, s) => /* AppScaffold as above with item: s.item, isLoading: s.status == .loading, failure: s.item == null ? s.failure : null,
        onRetry: cubit.load (cubit = context.read<…>() captured before the sheet's async gap); after the sheet: if (note != null) await cubit.updateNote(note) */);
```
ARB keys added in the same PR: `tasksTitle`, `taskStatus`, `updatedAt`, `noteEmpty`, `editNote` ([../standards/i18n-and-formatting.md](../standards/i18n-and-formatting.md)). A `ValidationFailure` from `updateNote` maps `fields['note']` onto the sheet's field.

## 7. Tests (`test/` mirrors `lib/`)

| File | Pins |
|---|---|
| `test/features/tasks/data/dto/task_dto_test.dart` | unknown `status` string → `.unknown`; missing `note` → `''`; empty `title` → `FormatException` |
| `test/features/tasks/data/repositories/task_repository_impl_test.dart` | fake sources: 304 + row → `Ok(row)`; `NetworkFailure` + row → `Ok(row)`; `NetworkFailure` + no row → `Err`; `updateNote` stores the server body; a mapper throw → `Err(ServerFailure)`, never an exception |
| `test/features/tasks/presentation/task_detail_test.dart` | optimistic note visible before the repository answers; `Err` restores `previous`; no state write after dispose/close |
| `test/features/tasks/presentation/screens/task_detail_screen_test.dart` | phases loading/error/content via overrides; `NotFoundFailure` → `AppErrorView` in place; `expectMeetsA11y`; golden light/dark × 1.0/2.0 |
| `test/app/router/routes_test.dart` | `TaskDetailRoute(id: '42').location == '/tasks/42'`; anonymous → `LoginRoute(from:)` |

Fakes live in `test/fakes/`; recipes in [testing-recipes.md](testing-recipes.md); gates in [../development/testing.md](../development/testing.md).

## Extending it: add `archive task`

1. Contract row (table above) · 2. `archive(String id)` in the remote source · 3. `archive(TaskId id)` on the interface and impl with its invalidation line (`list`, `search`, drop `detail`) ·
4. view-model method: optimistic `status: .archived` + rollback · 5. `AppDialog.confirm` with the destructive verb in the screen · 6. ARB keys · 7. one new case in each of the five test files · 8. [../development/feature-checklist.md](../development/feature-checklist.md) ticked in the PR.

## Anti-patterns

- `TaskDto` imported under `presentation/`; `toEntity()` called in a source or a screen.
- `'/tasks/$id'` string literal outside `app/router/`; `context.push('/…')`.
- `fetchById` returning `null` for "not found"; `throw` in `task_repository_impl.dart`; a redirect to `/not-found` on `NotFoundFailure` — the error view renders at the bad URL.
- An optimistic `copyWith(note:)` without the `previous` snapshot and the `Err` rollback.
- `Scaffold(`, `Card(`, `FilledButton(`, `SnackBar(` in `task_detail_screen.dart` — the `App*` catalog.
- A second DTO shape parsed with `json['x'] as String` because "it is only two fields".

See also: [../architecture/architecture.md](../architecture/architecture.md) · [../standards/repositories-and-caching.md](../standards/repositories-and-caching.md) · [../standards/models-and-serialization.md](../standards/models-and-serialization.md) · [../architecture/state-management.md](../architecture/state-management.md) · [../architecture/navigation-and-deep-links.md](../architecture/navigation-and-deep-links.md) · [list-screen-with-pagination.md](list-screen-with-pagination.md) · [../development/feature-checklist.md](../development/feature-checklist.md)
