# Repositories and Caching

Repositories are the single source of truth for a feature's data: they merge remote and local
sources, own caching, pagination and invalidation, and hand view models entities wrapped in
`Result<T>` or `Stream<T>`. Nothing above a repository touches `ApiClient`, Drift or a DTO.

## Contract

| Layer | File | Returns | Errors | May import |
|---|---|---|---|---|
| Interface | `domain/repositories/<entity>_repository.dart` (`abstract interface class`) | `Future<Result<T>>`, `Stream<T>` | never throws | `core/errors`, entities |
| Impl | `data/repositories/<entity>_repository_impl.dart` | same | catches local-source exceptions → `ErrorMapper.toFailure` | sources, DTOs, mappers |
| Remote source | `data/sources/<entity>_remote_source.dart` | `Future<Result<Fetched<XxxDto>?>>` / `Future<Result<PagedResult<XxxDto>?>>` straight from `ApiClient` (`decode: XxxDto.fromJson`; `null` = 304) | none left to throw | `ApiClient`, DTOs |
| Local source | `data/sources/<entity>_local_source.dart` | Drift rows, `cache_meta` rows | throws Drift / storage exceptions | `AppDatabase`, `PrefsStore` |

```dart
// lib/features/{{RESOURCES}}/domain/repositories/{{RESOURCE}}_repository.dart
import 'package:{{PACKAGE_NAME}}/core/errors/result.dart';
import 'package:{{PACKAGE_NAME}}/core/network/paged_result.dart';
import 'package:{{PACKAGE_NAME}}/features/{{RESOURCES}}/domain/entities/{{RESOURCE}}.dart';

abstract interface class {{RESOURCE_CLASS}}Repository {
  Stream<List<{{RESOURCE_CLASS}}>> watchAll();                       // cache-first, re-emits on upsert
  Future<Result<PagedResult<{{RESOURCE_CLASS}}>>> fetchPage({String? cursor, {{RESOURCE_CLASS}}Filter? filter});
  Future<Result<{{RESOURCE_CLASS}}>> fetchById({{RESOURCE_CLASS}}Id id, {bool forceRefresh = false});
  Future<Result<{{RESOURCE_CLASS}}>> updateNote({{RESOURCE_CLASS}}Id id, String note);
  Future<Result<void>> delete({{RESOURCE_CLASS}}Id id);
}
```

| Method prefix | Shape | Semantics |
|---|---|---|
| `watch*` | `Stream<T>` | emits the cached value first, then every upsert; never errors (failures travel as `Err` on the triggering `fetch*`) |
| `fetch*` | `Future<Result<T>>` | one-shot read through the cache policy table; `forceRefresh: true` skips the TTL, keeps the ETag |
| `create*` / `update*` / `delete*` | `Future<Result<T>>` | returns the server-confirmed entity and invalidates per the table below |
| `fetchPage` | `Future<Result<PagedResult<T>>>` | cursor pagination; `cursor == null` is the first page |

- "Not found" is `Err(NotFoundFailure())`, never `null`. `Result` and `Failure` are owned by
  [standards/error-handling.md](standards/error-handling.md).
- Sources are constructor-injected; a repository never references another repository (cross-feature reads go through a use case), `package:material_ui`, `BuildContext` or a view model.
- No DTO or Drift row in a repository signature; mapping rules: [standards/models-and-serialization.md](standards/models-and-serialization.md).

HARD RULE: a repository method never throws and never returns a DTO; every failure path is
`Err(Failure)` and every success path carries an entity.
HARD RULE: no `ApiClient`, Drift query (`select(`, `into(`, `.watch(`) or `SharedPreferences` call outside
`data/sources/`; repositories call sources, sources call `ApiClient` / `AppDatabase`.

## Cache policy

TTLs are `static const Duration` fields of `CachePolicy` in `lib/core/network/cache_policy.dart`, never literals in a feature.

| Data class | TTL | Tier | Revalidate | Example |
|---|---|---|---|---|
| Detail (one entity) | 0 → always SWR | Drift row + memory | on every `fetchById`, with ETag | one `{{RESOURCE}}` |
| List / feed first page | 5 min | Drift + `cache_meta` | SWR when stale; pull-to-refresh forces | `{{RESOURCES}}` list |
| Further pages | per cursor, 5 min | memory | never; refresh resets to the first page | page 2…n |
| Search / filtered results | 60 s | memory, keyed by normalized filter | network on miss | query results |
| Lookup / picker | 10 min | Drift + memory | on miss or after a related mutation | statuses, categories |
| Reference / config | 24 h | Drift | in background on app resume | countries, feature flags |
| Secrets, tokens, session | never cached here | secure storage | — | — |

<!-- IF:auth.enabled -->
- Token storage and refresh live in [standards/session-and-auth.md](standards/session-and-auth.md); a repository never reads `TokenStore`.
<!-- /IF -->
- Keys are records: `typedef CacheKey = (String domain, String kind, String variant)`, e.g. `('{{RESOURCES}}', 'list', filterHash)`;
  `variant` hashes EVERY input of the source call (filter, parent ids, page size, locale when the server localizes), or
  one parent's rows are served for another; records have value equality and allow prefix invalidation by `domain` or `(domain, kind)`.
- `cache_meta` (Drift) stores `key TEXT PRIMARY KEY, fetched_at INTEGER, etag TEXT`; a 304 updates
  `fetched_at` only. Table conventions: [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md).
- Freshness is `fetchedAt.add(ttl).isAfter(DateTime.now().toUtc())`; a server `Cache-Control: max-age`
  lowers a TTL, never raises it.
- A failed revalidation never evicts: the cached value stays visible and the `Err` surfaces as a
  non-blocking banner ([standards/loading-empty-error-states.md](standards/loading-empty-error-states.md)).
<!-- IF:mobile.local_db=none -->
- Without a local database the Drift tier collapses to memory; TTLs are unchanged and a cold start is always a network fetch.
<!-- /IF -->

HARD RULE: an `Err` is never written to any cache tier; only `Ok` values are stored.

## Stale-while-revalidate and dedupe

```dart
// data/repositories/{{RESOURCE}}_repository_impl.dart — SWR + in-flight dedupe
final _inFlight = <CacheKey, Future<Result<void>>>{};

@override
Stream<List<{{RESOURCE_CLASS}}>> watchAll() {
  unawaited(_revalidate(('{{RESOURCES}}', 'list', 'all')));
  return _local.watchAll().map((rows) => rows.map((r) => r.toEntity()).toList(growable: false));
}

Future<Result<void>> _revalidate(CacheKey key) =>
    _inFlight.putIfAbsent(key, () async {
      try {
        final meta = await _local.cacheMeta(key);
        if (meta != null && meta.fetchedAt.add(CachePolicy.list).isAfter(DateTime.now().toUtc())) {
          return const Ok(null);
        }
        return switch (await _remote.fetchPage(etag: meta?.etag)) {      // 304 → Ok(null)
          Ok(value: null) => Ok(await _local.touchCacheMeta(key)),
          Ok(:final value?) => Ok(await _local.transaction(() async {
              await _local.upsertAll(value.items.map((d) => d.toEntity().toRow()));
              await _local.setCacheMeta(key, etag: value.etag);
            })),
          Err(:final failure) => Err(failure),
        };
      } on Exception catch (e, s) {
        return Err(ErrorMapper.toFailure(e, s));                          // Drift, storage, mapper invariants
      }
    }).whenComplete(() => _inFlight.remove(key));
```

- The UI reads only the Drift stream; network results flow into the database and the stream re-emits.
- Read dedupe: concurrent identical reads (same `CacheKey`) share one `Future`; the slot is freed in `whenComplete` so a user-initiated
  retry after a failure goes out. Write coalescing of identical in-flight POST/PUT/PATCH/DELETE is `ApiClient`'s job ([standards/networking.md](standards/networking.md)).
- `forceRefresh` bypasses the TTL check but still sends the ETag; pull-to-refresh and the resume-after-5-min hook ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) call it.

## Invalidation on mutation

| Mutation | Local write | Invalidate | Notes |
|---|---|---|---|
| `create*` | insert the server-confirmed row | `(domain, 'list')`, `(domain, 'search')` | optimistic insert only when the UI can roll back ([architecture/state-management.md](architecture/state-management.md)) |
| `update*` | upsert the row; list and detail share the table | `(domain, 'search')` | the response body is the new truth, never the request body |
| `delete*` | delete the row (or set `deleted_at` when the server soft-deletes) | `(domain, 'list')`, `(domain, 'search')`, drop `(domain, 'detail', id)` | |
| Mutation touching another domain | — | that domain's `lookup` keys, named in the mutation | changing a category invalidates `('categories', 'lookup', *)` |
| Logout | wipe user-scoped tables + memory maps | everything | wipe list owned by [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) |

- `invalidate(CacheKey prefix)` deletes `cache_meta` rows and memory entries whose key starts with the prefix, never entity rows.
  A mutation returns only after the local write committed, so the stream re-emits before the view model receives `Ok`.

HARD RULE: every `create*` / `update*` / `delete*` implementation invalidates the keys in the table
above inside the same method; a mutation without an invalidation line is a defect.

## Pagination

```dart
// lib/core/network/paged_result.dart — the only page wrapper
final class PagedResult<T> {
  const PagedResult({required this.items, required this.nextCursor, this.requestId, this.etag});
  final List<T> items;
  final String? nextCursor;     // opaque; null == last page
  final String? requestId;      // correlation id of the response that produced this page (meta.request_id)
  final String? etag;           // ETag response header; stored in cache_meta by the repository
  bool get hasMore => nextCursor != null;
}
```

| Rule | Value |
|---|---|
| Strategy | cursor-first: opaque `next_cursor` from `meta`; offset only for admin tables with a stable sort |
| Page size | `{{DEFAULT_PAGE_SIZE}}` (band 20–50), sent as `limit`; never raised to emulate "load all" |
| First page | `cursor == null`; cached under the list key; refresh resets to it |
| Appending | dedupe by entity id; a page whose items are all already present is dropped |
| Stale page | a response for a filter that is no longer current is discarded (request-id guard in [architecture/state-management.md](architecture/state-management.md)) |
| Prefetch | when the user is within 3 items of the end; UI contract in [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) |

HARD RULE: cursors are opaque strings copied from the server; the client never derives a cursor
from an offset, a page number or an item id.

## Request-id correlation

- `ApiClient` sends a fresh UUID v4 `X-Request-Id` per logical request, reused on retries ([standards/networking.md](standards/networking.md));
  the server echoes it in `meta.request_id` on success and `error.request_id` on failure.
- `ApiClient.getPage` copies `meta.request_id` into `PagedResult.requestId` (`Fetched.requestId` for single reads); repositories
  never log HTTP themselves — the interceptor does ([standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)).
<!-- IF:mobile.analytics -->
- Feed analytics (impressions, clicks) carry the page's `requestId`; an event without one is dropped ([standards/analytics-and-consent.md](standards/analytics-and-consent.md)).
<!-- /IF -->

## Wiring

<!-- IF:mobile.state=riverpod -->
Repositories are `@Riverpod(keepAlive: true)` providers beside their impl (flutter_riverpod 3.4.3, 2026-09); view models `ref.watch` the interface type ([architecture/dependency-injection.md](architecture/dependency-injection.md)).
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
Impls are `@LazySingleton(as: {{RESOURCE_CLASS}}Repository)` (get_it 9.3.0, 2026-09; injectable 3.0.0, 2026-05), constructor-injected into cubits ([architecture/dependency-injection.md](architecture/dependency-injection.md)).
<!-- /IF -->
<!-- IF:mobile.backend=graphql -->
GraphQL: the graphql_flutter 5.3 (2026-04) normalized cache with `FetchPolicy.cacheAndNetwork` replaces the Drift SWR tier for lists; the repository still wraps the client, maps to entities and returns `Result`.
<!-- /IF -->
<!-- IF:mobile.backend=firebase or mobile.backend=supabase -->
Firestore / Supabase realtime streams are the `watch*` source (persistence on); writes still go through `create*` / `update*` / `delete*` with the invalidation table; SDK types never leave `data/`.
<!-- /IF -->
<!-- IF:mobile.offline=offline-first -->
Offline-first adds an outbox and a sync worker on top of this contract (minimal outbox table: [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)).
<!-- IF:mobile.profile=enterprise -->
Sync engine, conflict policy and status UI: [standards/offline-first-sync.md](standards/offline-first-sync.md).
<!-- /IF -->
<!-- /IF -->

## Anti-patterns

- `ApiClient` or `AppDatabase` referenced in a repository impl, view model or widget instead of a source.
- `throw` in `*_repository_impl.dart`; `catch (e)` returning `Err(UnknownFailure())` instead of `ErrorMapper.toFailure`.
- `Duration(minutes:` literal in a feature; `isAfter(DateTime.now())` without `.toUtc()`.
- `page: 2` / `offset:` parameters on a feed; `nextCursor: '${page + 1}'`.
- `invalidateAll()` after a single mutation; a mutation method with no invalidation line.
- Caching an `Err`; evicting the cache when revalidation fails; `watch*` completing with an error.

See also: [standards/models-and-serialization.md](standards/models-and-serialization.md) · [standards/networking.md](standards/networking.md) · [standards/error-handling.md](standards/error-handling.md) · [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) · [architecture/state-management.md](architecture/state-management.md) · [architecture/architecture.md](architecture/architecture.md)
