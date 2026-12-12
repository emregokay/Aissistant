# Example: the `{{RESOURCES}}` feature end to end

One feature through every layer — DTO → entity → sources → repository → view model → screens → routes → tests — with the exact names of
[architecture/project-structure.md](architecture/project-structure.md); each fence names its file. Rules live with their owners (linked per section);
this file shows the shape to copy and rename. The list screen and its view model are [examples/list-screen-with-pagination.md](examples/list-screen-with-pagination.md);
this file adds the data layers, the detail screen and the wiring. Versions: freezed 4.0.2 (2026-09) · json_serializable 6.14.1 (2026-08) · go_router 18.0.2 (2026-09) · drift 2.35.1 (2026-10); the state library's version sits beside its wiring in §5.

| Call | Returns | Failures the UI distinguishes |
|---|---|---|
| `GET {{API_VERSION_PREFIX}}/{{RESOURCES}}?cursor&limit={{DEFAULT_PAGE_SIZE}}&q&status` | `data: [{{RESOURCE}}…]`, `meta.next_cursor` | `NetworkFailure`/`TimeoutFailure` → offline/retry · `ForbiddenFailure` → no-permission |
| `GET {{API_VERSION_PREFIX}}/{{RESOURCES}}/:id` with `If-None-Match` | `data: {{RESOURCE}}` or 304 | `NotFoundFailure` → in-place error view, never a redirect |
| `PATCH {{API_VERSION_PREFIX}}/{{RESOURCES}}/:id` `{"note"}` | `data: {{RESOURCE}}` (server truth) | `ValidationFailure(fields)` → field error · others → rollback + snack bar |

## 1. DTO and mapper (`data/dto/`)

```dart
// lib/features/{{RESOURCES}}/data/dto/{{RESOURCE}}_dto.dart — list and detail share one shape; split a {{RESOURCE_CLASS}}SummaryDto the day they diverge
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:{{PACKAGE_NAME}}/features/{{RESOURCES}}/domain/entities/{{RESOURCE}}.dart';
part '{{RESOURCE}}_dto.freezed.dart'; part '{{RESOURCE}}_dto.g.dart';
@freezed abstract class {{RESOURCE_CLASS}}Dto with _${{RESOURCE_CLASS}}Dto {
  const factory {{RESOURCE_CLASS}}Dto({
    required String id, required String title, required DateTime updatedAt,   // ISO-8601 with offset; snake_case via build.yaml
    @JsonKey(unknownEnumValue: {{RESOURCE_CLASS}}StatusDto.unknown) @Default({{RESOURCE_CLASS}}StatusDto.unknown) {{RESOURCE_CLASS}}StatusDto status,
    String? note,                                               // omitted by the list endpoint
  }) = _{{RESOURCE_CLASS}}Dto;
  factory {{RESOURCE_CLASS}}Dto.fromJson(Map<String, Object?> json) => _${{RESOURCE_CLASS}}DtoFromJson(json);
}
@JsonEnum(fieldRename: FieldRename.snake) enum {{RESOURCE_CLASS}}StatusDto { draft, active, archived, unknown }
extension {{RESOURCE_CLASS}}DtoMapper on {{RESOURCE_CLASS}}Dto {
  {{RESOURCE_CLASS}} toEntity() {
    if (title.trim().isEmpty) throw const FormatException('{{RESOURCE}}: empty title'); // invariant → Err via ErrorMapper
    return {{RESOURCE_CLASS}}(
      id: {{RESOURCE_CLASS}}Id(id), title: title.trim(), updatedAt: updatedAt.toUtc(), note: note ?? '',
      status: switch (status) { .draft => .draft, .active => .active, .archived => .archived, .unknown => .unknown },
    );
  }
}
```
The outgoing body is `Update{{RESOURCE_CLASS}}NoteDto({required String note})` in the same folder (`toJson` only). Conventions (`build.yaml`, `unknown` members, no hard casts): [standards/models-and-serialization.md](standards/models-and-serialization.md).

## 2. Entity, filter and repository interface (`domain/`)

```dart
// lib/features/{{RESOURCES}}/domain/entities/{{RESOURCE}}.dart
extension type const {{RESOURCE_CLASS}}Id(String value) {}
enum {{RESOURCE_CLASS}}Status { draft, active, archived, unknown }
@freezed abstract class {{RESOURCE_CLASS}} with _${{RESOURCE_CLASS}} {
  const {{RESOURCE_CLASS}}._();
  const factory {{RESOURCE_CLASS}}({required {{RESOURCE_CLASS}}Id id, required String title, required {{RESOURCE_CLASS}}Status status,
      required DateTime updatedAt, @Default('') String note}) = _{{RESOURCE_CLASS}};
  bool get isEditable => status != .archived;                 // derived, never stored
}
// lib/features/{{RESOURCES}}/domain/entities/{{RESOURCE}}_filter.dart — a value type: valid family parameter and CacheKey variant
@freezed abstract class {{RESOURCE_CLASS}}Filter with _${{RESOURCE_CLASS}}Filter {
  const {{RESOURCE_CLASS}}Filter._();
  const factory {{RESOURCE_CLASS}}Filter({@Default('') String query, {{RESOURCE_CLASS}}Status? status}) = _{{RESOURCE_CLASS}}Filter;
  String get cacheVariant => '${query.trim().toLowerCase()}|${status?.name ?? ''}';
}
// lib/features/{{RESOURCES}}/domain/repositories/{{RESOURCE}}_repository.dart
abstract interface class {{RESOURCE_CLASS}}Repository {
  Stream<List<{{RESOURCE_CLASS}}>> watchAll();                                  // cache-first; never errors
  Future<Result<PagedResult<{{RESOURCE_CLASS}}>>> fetchPage({String? cursor, {{RESOURCE_CLASS}}Filter? filter});   // null filter == const {{RESOURCE_CLASS}}Filter()
  Future<Result<{{RESOURCE_CLASS}}>> fetchById({{RESOURCE_CLASS}}Id id, {bool forceRefresh = false});
  Future<Result<{{RESOURCE_CLASS}}>> updateNote({{RESOURCE_CLASS}}Id id, String note);
}
```
`watch*`/`fetch*`/`update*` semantics, TTLs and the invalidation table: [standards/repositories-and-caching.md](standards/repositories-and-caching.md).

## 3. Sources (`data/sources/`)

```dart
// lib/features/{{RESOURCES}}/data/sources/{{RESOURCE}}_remote_source.dart — the only file that knows the paths; Ok(null) == 304
final class {{RESOURCE_CLASS}}RemoteSource {
  const {{RESOURCE_CLASS}}RemoteSource(this._client);
  final ApiClient _client;
  static const _path = '/{{RESOURCES}}';
  Future<Result<PagedResult<{{RESOURCE_CLASS}}Dto>?>> fetchPage({String? cursor, required {{RESOURCE_CLASS}}Filter filter, String? etag, CancelToken? cancelToken}) =>
      _client.getPage(_path, etag: etag, cancelToken: cancelToken, decodeItem: {{RESOURCE_CLASS}}Dto.fromJson, query: {'limit': {{DEFAULT_PAGE_SIZE}},
        if (cursor != null) 'cursor': cursor, if (filter.query.trim().isNotEmpty) 'q': filter.query.trim(), if (filter.status != null) 'status': filter.status!.name});
  Future<Result<Fetched<{{RESOURCE_CLASS}}Dto>?>> fetchById(String id, {String? etag, CancelToken? cancelToken}) => _client.get(_segment(id), etag: etag, cancelToken: cancelToken, decode: _one);
  Future<Result<{{RESOURCE_CLASS}}Dto>> updateNote(String id, Update{{RESOURCE_CLASS}}NoteDto body) => _client.patch(_segment(id), body: body.toJson(), decode: _one);
  static {{RESOURCE_CLASS}}Dto _one(Object? json) => {{RESOURCE_CLASS}}Dto.fromJson(json! as Map<String, Object?>); // ApiEnvelope.parse proved `data` is a map
  static String _segment(String id) => '$_path/${Uri.encodeComponent(id)}';
}
```
`getPage` decodes `data` as a list plus `meta.next_cursor` / `meta.request_id` / the `ETag` header into `PagedResult`; `get` wraps one DTO in `Fetched` (value, etag, requestId) — the ETag never lives on a DTO ([examples/api-client.md](examples/api-client.md), [standards/networking.md](standards/networking.md)).

<!-- IF:mobile.local_db=drift -->
```dart
// lib/features/{{RESOURCES}}/data/sources/{{RESOURCE}}_local_source.dart — DAO over core/storage/tables/{{RESOURCES}}.dart
@DriftAccessor(tables: [{{RESOURCE_CLASS}}Rows, CacheMeta])
final class {{RESOURCE_CLASS}}LocalSource extends DatabaseAccessor<AppDatabase> with _${{RESOURCE_CLASS}}LocalSourceMixin {
  {{RESOURCE_CLASS}}LocalSource(super.db);
  Stream<List<{{RESOURCE_CLASS}}Row>> watchAll() => (select({{RESOURCE}}Rows)..orderBy([(r) => OrderingTerm.desc(r.updatedAt)])).watch();
  Future<{{RESOURCE_CLASS}}Row?> byId(String id) => (select({{RESOURCE}}Rows)..where((r) => r.id.equals(id))).getSingleOrNull();
  Future<void> upsertAll(Iterable<{{RESOURCE_CLASS}}Row> rows) => batch((b) => b.insertAllOnConflictUpdate({{RESOURCE}}Rows, rows));
  // meta(CacheKey) / setMeta(CacheKey, {etag}) / invalidate(CacheKey): select / insertOnConflictUpdate / delete on cacheMeta keyed by key.join('|')
}
```
Tables, `CacheMeta` and `AppDatabase` registration: [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md).
<!-- /IF -->
<!-- IF:mobile.local_db=none -->
Without a local database `{{RESOURCE_CLASS}}LocalSource` keeps the same method names over an in-memory map and a `StreamController.broadcast`; a cold start is always a network fetch ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)).
<!-- /IF -->

## 4. Repository implementation (`data/repositories/`)

```dart
// lib/features/{{RESOURCES}}/data/repositories/{{RESOURCE}}_repository_impl.dart — mapping and caching happen here only
final class {{RESOURCE_CLASS}}RepositoryImpl implements {{RESOURCE_CLASS}}Repository {
  {{RESOURCE_CLASS}}RepositoryImpl({required {{RESOURCE_CLASS}}RemoteSource remote, required {{RESOURCE_CLASS}}LocalSource local}) : _remote = remote, _local = local;
  final {{RESOURCE_CLASS}}RemoteSource _remote;
  final {{RESOURCE_CLASS}}LocalSource _local;
  @override Stream<List<{{RESOURCE_CLASS}}>> watchAll() {       // SWR + ETag + in-flight dedupe: the block in repositories-and-caching.md
    unawaited(_revalidateList()); return _local.watchAll().map((rows) => rows.map((r) => r.toEntity()).toList(growable: false));
  }
  @override Future<Result<PagedResult<{{RESOURCE_CLASS}}>>> fetchPage({String? cursor, {{RESOURCE_CLASS}}Filter? filter}) =>
      _guard(() async => switch (await _remote.fetchPage(cursor: cursor, filter: filter ?? const {{RESOURCE_CLASS}}Filter())) {
        Ok(value: null) => const Err(UnknownFailure()),           // 304 to a request that sent no ETag: contract violation
        Ok(:final value?) => Ok(await _storePage(value)),
        Err(:final failure) => Err(failure),
      });
  @override Future<Result<{{RESOURCE_CLASS}}>> fetchById({{RESOURCE_CLASS}}Id id, {bool forceRefresh = false}) => _guard(() async {
    final key = ('{{RESOURCES}}', 'detail', id.value);
    final cached = await _local.byId(id.value); final meta = await _local.meta(key);
    return switch (await _remote.fetchById(id.value, etag: meta?.etag)) {
      Ok(value: null) when cached != null => Ok(cached.toEntity()),            // 304: the row is the truth
      Ok(value: null) => const Err(CacheFailure()),               // 304 but no row: the ETag outlived the row
      Ok(value: Fetched(:final value, :final etag)) => Ok(await _store(key, value, etag: etag)),   // ETag from the response, never the DTO
      Err(failure: NetworkFailure() || TimeoutFailure()) when cached != null => Ok(cached.toEntity()), // offline: last known
      Err(:final failure) => Err(failure),
    };
  });
  @override Future<Result<{{RESOURCE_CLASS}}>> updateNote({{RESOURCE_CLASS}}Id id, String note) => _guard(() async {
    final result = await _remote.updateNote(id.value, Update{{RESOURCE_CLASS}}NoteDto(note: note));
    await _local.invalidate(('{{RESOURCES}}', 'search'));        // cache_meta rows only; the list tier shares the table and re-emits
    return switch (result) {
      Ok(:final value) => Ok(await _store(('{{RESOURCES}}', 'detail', id.value), value)), // server body, never the request body
      Err(:final failure) => Err(failure),
    };
  });
  /// Every throw from Drift or a mapper ends here; nothing above this file sees an exception or a DTO.
  Future<Result<T>> _guard<T>(Future<Result<T>> Function() body) async {
    try { return await body(); } on Exception catch (e, s) { return Err(ErrorMapper.toFailure(e, s)); }
  }
  Future<{{RESOURCE_CLASS}}> _store(CacheKey key, {{RESOURCE_CLASS}}Dto dto, {String? etag}) async {
    final entity = dto.toEntity();                              // may throw FormatException → _guard
    await _local.transaction(() async { await _local.upsertAll([entity.toRow()]); await _local.setMeta(key, etag: etag); });
    return entity;
  }
  Future<PagedResult<{{RESOURCE_CLASS}}>> _storePage(PagedResult<{{RESOURCE_CLASS}}Dto> page) async {
    final items = page.items.map((d) => d.toEntity()).toList(growable: false); await _local.upsertAll(items.map((e) => e.toRow()));
    return PagedResult(items: items, nextCursor: page.nextCursor, requestId: page.requestId);
  }
}
```

## 5. View model (`presentation/`)

The list view model (first page, request-id guard, `loadMore`) is in [examples/list-screen-with-pagination.md](examples/list-screen-with-pagination.md); the detail view model adds an optimistic mutation with rollback ([architecture/state-management.md](architecture/state-management.md) §5).

<!-- IF:mobile.state=riverpod -->
```dart
// lib/features/{{RESOURCES}}/presentation/providers/{{RESOURCES}}_providers.dart — the feature's wiring file (flutter_riverpod 3.4.3, 2026-09)
part '{{RESOURCES}}_providers.g.dart';
@Riverpod(keepAlive: true) {{RESOURCE_CLASS}}Repository {{RESOURCE}}Repository(Ref ref) => {{RESOURCE_CLASS}}RepositoryImpl(
    remote: {{RESOURCE_CLASS}}RemoteSource(ref.watch(apiClientProvider)), local: {{RESOURCE_CLASS}}LocalSource(ref.watch(appDatabaseProvider)));
@riverpod class {{RESOURCE_CLASS}}Detail extends _${{RESOURCE_CLASS}}Detail {
  @override Future<{{RESOURCE_CLASS}}> build({required String id}) async =>
      switch (await ref.watch({{RESOURCE}}RepositoryProvider).fetchById({{RESOURCE_CLASS}}Id(id))) {
        Ok(:final value) => value, Err(:final failure) => throw failure,   // AsyncError(failure); NotFoundFailure renders in place
      };
  Future<Failure?> updateNote(String note) async {              // returns the failure for the caller's feedback; null == committed
    final previous = state; final current = state.value;
    if (current == null || !current.isEditable) return null;
    state = AsyncData(current.copyWith(note: note));            // optimistic: no spinner
    final result = await ref.read({{RESOURCE}}RepositoryProvider).updateNote(current.id, note); if (!ref.mounted) return null;
    switch (result) {
      case Ok(:final value): state = AsyncData(value); return null;        // reconcile from the server record
      case Err(:final failure): state = previous; return failure;          // rollback
    }
  }
}
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
// lib/features/{{RESOURCES}}/presentation/bloc/{{RESOURCE}}_detail_cubit.dart (+ {{RESOURCE}}_detail_state.dart) — same optimistic contract (flutter_bloc 9.1.1, 2025-05)
enum {{RESOURCE_CLASS}}DetailStatus { loading, loaded, error }
@freezed sealed class {{RESOURCE_CLASS}}DetailState with _${{RESOURCE_CLASS}}DetailState {
  const factory {{RESOURCE_CLASS}}DetailState({@Default({{RESOURCE_CLASS}}DetailStatus.loading) {{RESOURCE_CLASS}}DetailStatus status,
      {{RESOURCE_CLASS}}? item, Failure? failure}) = _{{RESOURCE_CLASS}}DetailState;
}
@injectable class {{RESOURCE_CLASS}}DetailCubit extends Cubit<{{RESOURCE_CLASS}}DetailState> {
  {{RESOURCE_CLASS}}DetailCubit(this._repo, @factoryParam this.id) : super(const {{RESOURCE_CLASS}}DetailState());
  final {{RESOURCE_CLASS}}Repository _repo; final String id;
  Future<void> load() async {
    emit(state.copyWith(status: .loading, failure: null));     // item kept: keep-last-data
    final result = await _repo.fetchById({{RESOURCE_CLASS}}Id(id)); if (isClosed) return;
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
`{{RESOURCE_CLASS}}RepositoryImpl` carries `@LazySingleton(as: {{RESOURCE_CLASS}}Repository)`; both sources are `@lazySingleton` ([architecture/dependency-injection.md](architecture/dependency-injection.md)).
<!-- /IF -->

## 6. Routes and screens

```dart
// lib/app/router/routes.dart — the feature's two routes inside the {{RESOURCES}} shell branch (examples/app-bootstrap-and-router.md §3)
@TypedGoRoute<{{RESOURCE_CLASS}}ListRoute>(path: '/{{RESOURCES}}', name: '{{RESOURCES}}_list', routes: [TypedGoRoute<{{RESOURCE_CLASS}}DetailRoute>(path: ':id', name: '{{RESOURCE}}_detail')])
class {{RESOURCE_CLASS}}ListRoute extends GoRouteData with ${{RESOURCE_CLASS}}ListRoute {
  const {{RESOURCE_CLASS}}ListRoute();
  @override Widget build(BuildContext context, GoRouterState state) => const {{RESOURCE_CLASS}}ListScreen();
}
class {{RESOURCE_CLASS}}DetailRoute extends GoRouteData with ${{RESOURCE_CLASS}}DetailRoute {
  const {{RESOURCE_CLASS}}DetailRoute({required this.id}); final String id;
  static final $parentNavigatorKey = rootNavigatorKey;        // covers the NavigationBar
  @override Page<void> buildPage(BuildContext context, GoRouterState state) =>
      AppPage(key: state.pageKey, restorationId: '{{RESOURCE}}_$id', child: {{RESOURCE_CLASS}}DetailScreen(id: id));
}
```

```dart
// lib/features/{{RESOURCES}}/presentation/screens/{{RESOURCE}}_detail_screen.dart — Detail anatomy; the body knows no state library
import 'package:material_ui/material_ui.dart';
// + core/widgets/{app_scaffold,app_card,app_badge,app_button,app_error_view,app_skeleton,app_sheet,app_snack_bar}.dart · core/l10n · core/utils/formatters.dart
class {{RESOURCE_CLASS}}DetailBody extends StatelessWidget {
  const {{RESOURCE_CLASS}}DetailBody({super.key, required this.item, required this.isLoading, required this.failure, required this.onRetry});
  final {{RESOURCE_CLASS}}? item; final bool isLoading; final Failure? failure; final VoidCallback onRetry;
  @override Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (item == null && failure != null) return AppErrorView(failure: failure!, onRetry: onRetry); // NotFound renders here, no redirect
    final it = item ?? k{{RESOURCE_CLASS}}Placeholder;        // skeleton over the REAL layout
    return AppSkeleton(enabled: isLoading && item == null, child: CustomScrollView(slivers: [
      SliverAppBar.medium(title: Text(it.title)),
      SliverPadding(padding: EdgeInsets.all(context.tokens.space.lg), sliver: SliverList.list(children: [
        AppCard(tone: .raised, child: Column(crossAxisAlignment: .start, children: [
          AppBadge(label: l10n.{{RESOURCE}}Status(it.status.name),
              tone: switch (it.status) { .active => .success, .draft => .info, .archived || .unknown => .neutral }),
          SizedBox(height: context.tokens.space.sm), Text(l10n.updatedAt(Formatters.relative(context, it.updatedAt)), style: context.text.bodySmall),
        ])),
        SizedBox(height: context.tokens.space.lg), Text(it.note.isEmpty ? l10n.noteEmpty : it.note, style: context.text.bodyLarge),
      ])),
    ]));
  }
}
```

<!-- IF:mobile.state=riverpod -->
```dart
class {{RESOURCE_CLASS}}DetailScreen extends ConsumerWidget {
  const {{RESOURCE_CLASS}}DetailScreen({super.key, required this.id}); final String id;
  @override Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch({{RESOURCE}}DetailProvider(id: id)); final item = async.value;
    return AppScaffold(
      body: {{RESOURCE_CLASS}}DetailBody(item: item, isLoading: async.isLoading, failure: async.error as Failure?,
          onRetry: () => ref.invalidate({{RESOURCE}}DetailProvider(id: id))),
      bottomBar: (item?.isEditable ?? false) ? AppButton(label: context.l10n.editNote, expand: true, onPressed: () async {
        final note = await showAppSheet<String>(context, EditNoteSheet(initial: item!.note));   // form: examples/form-screen.md
        if (note == null || !context.mounted) return;
        final failure = await ref.read({{RESOURCE}}DetailProvider(id: id).notifier).updateNote(note);
        if (failure != null && context.mounted) showAppSnackBar(context, failure.message(context.l10n), variant: .error);
      }) : null,
    );
  }
}
```
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
// routes.dart (bloc): {{RESOURCE_CLASS}}DetailRoute.buildPage wraps the screen — the ONLY getIt< outside app/di/ (dependency-injection.md)
//   BlocProvider(create: (_) => getIt<{{RESOURCE_CLASS}}DetailCubit>(param1: id)..load(), child: {{RESOURCE_CLASS}}DetailScreen(id: id))
// {{RESOURCE_CLASS}}DetailScreen (bloc): a StatelessWidget whose build() returns this; body, button and sheet are the same widgets
BlocConsumer<{{RESOURCE_CLASS}}DetailCubit, {{RESOURCE_CLASS}}DetailState>(
    listenWhen: (p, n) => p.failure == null && n.failure != null && n.item != null,   // rollback → snack bar, outside build
    listener: (context, s) => showAppSnackBar(context, s.failure!.message(context.l10n), variant: .error),
    builder: (context, s) => /* AppScaffold as above with item: s.item, isLoading: s.status == .loading, failure: s.item == null ? s.failure : null,
        onRetry: cubit.load (cubit = context.read<…>() captured before the sheet's async gap); after the sheet: if (note != null) await cubit.updateNote(note) */);
```
<!-- /IF -->
ARB keys added in the same PR: `{{RESOURCES}}Title`, `{{RESOURCE}}Status`, `updatedAt`, `noteEmpty`, `editNote` ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)). A `ValidationFailure` from `updateNote` maps `fields['note']` onto the sheet's field.

## 7. Tests (`test/` mirrors `lib/`)

| File | Pins |
|---|---|
| `test/features/{{RESOURCES}}/data/dto/{{RESOURCE}}_dto_test.dart` | unknown `status` string → `.unknown`; missing `note` → `''`; empty `title` → `FormatException` |
| `test/features/{{RESOURCES}}/data/repositories/{{RESOURCE}}_repository_impl_test.dart` | fake sources: 304 + row → `Ok(row)`; `NetworkFailure` + row → `Ok(row)`; `NetworkFailure` + no row → `Err`; `updateNote` stores the server body; a mapper throw → `Err(ServerFailure)`, never an exception |
| `test/features/{{RESOURCES}}/presentation/{{RESOURCE}}_detail_test.dart` | optimistic note visible before the repository answers; `Err` restores `previous`; no state write after dispose/close |
| `test/features/{{RESOURCES}}/presentation/screens/{{RESOURCE}}_detail_screen_test.dart` | phases loading/error/content via overrides; `NotFoundFailure` → `AppErrorView` in place; `expectMeetsA11y`; golden light/dark × 1.0/2.0 |
| `test/app/router/routes_test.dart` | `{{RESOURCE_CLASS}}DetailRoute(id: '42').location == '/{{RESOURCES}}/42'`; anonymous → `LoginRoute(from:)` |

Fakes live in `test/fakes/`; recipes in [examples/testing-recipes.md](examples/testing-recipes.md); gates in [development/testing.md](development/testing.md).

## Extending it: add `archive {{RESOURCE}}`

1. Contract row (table above) · 2. `archive(String id)` in the remote source · 3. `archive({{RESOURCE_CLASS}}Id id)` on the interface and impl with its invalidation line (`list`, `search`, drop `detail`) ·
4. view-model method: optimistic `status: .archived` + rollback · 5. `AppDialog.confirm` with the destructive verb in the screen · 6. ARB keys · 7. one new case in each of the five test files · 8. [development/feature-checklist.md](development/feature-checklist.md) ticked in the PR.

## Anti-patterns

- `{{RESOURCE_CLASS}}Dto` imported under `presentation/`; `toEntity()` called in a source or a screen.
- `'/{{RESOURCES}}/$id'` string literal outside `app/router/`; `context.push('/…')`.
- `fetchById` returning `null` for "not found"; `throw` in `{{RESOURCE}}_repository_impl.dart`; a redirect to `/not-found` on `NotFoundFailure` — the error view renders at the bad URL.
- An optimistic `copyWith(note:)` without the `previous` snapshot and the `Err` rollback.
- `Scaffold(`, `Card(`, `FilledButton(`, `SnackBar(` in `{{RESOURCE}}_detail_screen.dart` — the `App*` catalog.
- A second DTO shape parsed with `json['x'] as String` because "it is only two fields".

See also: [architecture/architecture.md](architecture/architecture.md) · [standards/repositories-and-caching.md](standards/repositories-and-caching.md) · [standards/models-and-serialization.md](standards/models-and-serialization.md) · [architecture/state-management.md](architecture/state-management.md) · [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [examples/list-screen-with-pagination.md](examples/list-screen-with-pagination.md) · [development/feature-checklist.md](development/feature-checklist.md)
