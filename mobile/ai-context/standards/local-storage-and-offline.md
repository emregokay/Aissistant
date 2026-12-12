# Local Storage & Offline

Everything the app persists on-device: which tier holds which data, the single key registry,
database conventions and migrations, what is wiped on logout, and how the app behaves offline.
Caching policy (TTL, stale-while-revalidate) is owned by [repositories-and-caching.md](repositories-and-caching.md).

## Storage tiers

| Tier | Wrapper (`lib/core/storage/`) | Package | Store here | Never here |
|---|---|---|---|---|
| Secure | `SecureStore` (`secure_store.dart`) | flutter_secure_storage 11.2.0 (2026-09): `IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device)`, `AndroidOptions()` defaults (Keystore RSA-OAEP + AES-GCM) | access/refresh tokens, DB encryption key, device id, biometric-wrapped secrets | values > 4 KB, lists, PII bulk data |
| Prefs (UI) | `PrefsStore` (`prefs_store.dart`) | shared_preferences 2.5.6 (2026-10) `SharedPreferencesWithCache` with `allowList: StorageKeys.prefs` | flags, theme mode, locale override, onboarding/consent state, small counters | secrets, JSON blobs > 1 KB, anything queried or synced |
| Prefs (background) | `PrefsStore.background` | `SharedPreferencesAsync` (same keys) | values written from a background isolate (sync job, push handler) | UI reads on the hot path |
| Structured | `AppDatabase` (`app_database.dart`) | drift 2.36.0 via `drift_flutter` 0.3.1 | entities, SWR caches + `cache_meta`, audit rows | tokens, files > 1 MB (BLOBs) |
| Files | `path_provider` 2.1.6 (2026) | documents = user-visible data (exports) · support = app data (DB file, user media under `user/`) · temporary = caches the OS may purge | photos/attachments as files referenced by path + hash from a DB row | secrets in plain files |
| Memory | repository fields | — | request dedupe, short-lived lookups ([repositories-and-caching.md](repositories-and-caching.md)) | anything that must survive a restart |

HARD RULE: tokens, keys and any credential live only in `SecureStore`; `grep -rn "accessToken\|refreshToken" lib/ --include=*.dart` must hit no file outside `lib/core/auth/` and `lib/core/storage/`.
HARD RULE: `FlutterSecureStorage(`, `SharedPreferencesWithCache.create(`, `SharedPreferencesAsync(` and `driftDatabase(` appear only inside `lib/core/storage/`; features depend on the wrappers.

- Wrappers throw `StorageException` (`lib/core/storage/storage_exception.dart`, typed, wraps the plugin `PlatformException`) and nothing else; `ErrorMapper` maps it to `CacheFailure` ([error-handling.md](error-handling.md)).
- `PrefsStore` is typed: `getBool/getInt/getString/getDateTime(key)` + matching `set*`, and `getJson<T>/setJson<T>(key, …)` for ≤ 1 KB records (drafts, consent).

- The legacy `SharedPreferences` API is slated for deprecation and prefixes keys with `flutter.`; the new APIs do not. An existing app migrates once with `migrateLegacySharedPreferencesToSharedPreferencesAsyncIfNecessary` before the first `PrefsStore` read.
- Fresh-install guard: iOS Keychain survives uninstall. When `StorageKeys.installed` is absent, `bootstrap()` calls `SecureStore.deleteAll()` and then sets the flag — before session resolution ([../architecture/app-startup.md](../architecture/app-startup.md)).
- Backups: the DB file and secure prefs are excluded from OS backups (`android:allowBackup="false"` or `dataExtractionRules`) — config owned by [../operations/platform-config.md](../operations/platform-config.md).

## `StorageKeys` registry

One file, every key, grouped by tier and by lifetime. Key format `domain.snake_name`.

```dart
// lib/core/storage/storage_keys.dart
abstract final class StorageKeys {
  // SecureStore
  static const accessToken = 'auth.access_token';
  static const refreshToken = 'auth.refresh_token';
  static const accessExpiresAt = 'auth.access_expires_at';
  static const deviceId = 'device.id';          // survives logout
  static const dbKey = 'db.key';                // survives logout; rotated on wipe
  // PrefsStore — every key below is in `prefs` (the allowList)
  static const installed = 'app.installed', installedAt = 'app.installed_at', sessionCount = 'app.session_count';
  static const onboardingCompleted = 'app.onboarding_completed';
  static const themeMode = 'ui.theme_mode', locale = 'ui.locale', hapticsEnabled = 'ui.haptics_enabled';
  static const consentRecord = 'privacy.consent'; // {policyVersion, timestamp, choices} ≤ 1 KB
  static const guestMode = 'auth.guest_mode', lastAuthMethod = 'auth.last_method';
  static const pushRegistration = 'push.registration', lastReviewAskAt = 'growth.last_review_ask_at';
  static String permissionPrimed(AppPermission p) => 'perm.primed.${p.name}';   // parametrised keys are functions
  static String draft(String form) => 'draft.$form';                              // typed JSON via PrefsStore.getJson
  static const prefs = {installed, installedAt, sessionCount, onboardingCompleted, themeMode, locale, hapticsEnabled,
      consentRecord, guestMode, lastAuthMethod, pushRegistration, lastReviewAskAt};
  /// Deleted by `wipeUserData()` together with every `draft.*` and `perm.primed.*` key; everything else survives logout.
  static const userScoped = {accessToken, refreshToken, accessExpiresAt, guestMode, lastAuthMethod, pushRegistration};
}
```

- Adding a key = adding a constant (or key function) AND placing it in `prefs` and/or `userScoped`; a raw string key (`read(key: 'x')`, `getBool('x')`) outside this file is a review blocker.
- Prefs hold primitives (`bool`, `int`, `double`, `String`, `List<String>`) plus ≤ 1 KB JSON via `getJson`/`setJson`; anything larger, queried or synced belongs in `AppDatabase`. Values are never logged — key and value length only ([logging-and-monitoring.md](logging-and-monitoring.md)).

## Drift conventions

| Concern | Rule |
|---|---|
| Database | ONE `AppDatabase` in `lib/core/storage/app_database.dart`, opened with `driftDatabase(name: 'app', native: DriftNativeOptions(databaseDirectory: getApplicationSupportDirectory, shareAcrossIsolates: true))` → queries run on a background isolate |
| Tables | one class per file in `lib/core/storage/tables/<entities>.dart`; registered in `@DriftDatabase(tables: [...])`; DAOs live in the feature's `<feature>_local_source.dart` (feature → core direction only) |
| Columns | `id` `text()` primary key (server id, or UUID v7 for client-created rows); `updatedAt` `integer()` UTC epoch ms; sync tables use the `SyncColumns` mixin (`version`, `createdAt`, `updatedAt`, `deletedAt`, `syncStatus`); local enums via `textEnum<T>()` (never `intEnum` — reordering corrupts data), wire enums of contracts.md §Enums as their plain wire strings; instants stored as UTC ms; calendar dates `YYYY-MM-DD` and times `HH:MM` as text, exactly as on the wire |
| Reads | repositories expose `Stream` from `.watch()`; UI never reads a network response directly — the response is upserted and the stream re-emits ([repositories-and-caching.md](repositories-and-caching.md)) |
| Writes | multi-table writes inside `transaction()`; bulk inserts via `batch((b) => b.insertAllOnConflictUpdate(...))`; row → entity mapping only in the repository ([models-and-serialization.md](models-and-serialization.md)) |
| Cache tables | carry a `cache_meta(key, fetched_at, etag)` row; rows older than the TTL are deleted on open; a cache table never exceeds 5 000 rows |
| Encryption | when policy requires encryption at rest for personal data: `sqlcipher_flutter_libs` with a 32-byte random key generated once and kept under `StorageKeys.dbKey` — never derived from a constant ([security-and-privacy.md](security-and-privacy.md)) |

```dart
// lib/core/storage/app_database.dart (excerpt)
@DriftDatabase(tables: [Orders, CacheMeta])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'app', native: const DriftNativeOptions(shareAcrossIsolates: true)));
  @override int get schemaVersion => 2;
  @override MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: stepByStep(from1To2: (m, s) async => m.addColumn(s.orders, s.orders.deletedAt)),
  );
  /// Every user-scoped table; `wipeUserData()` iterates this list.
  List<TableInfo> get userTables => [orders];
}
```
Offline-first registers the outbox too: `tables: [Orders, Outbox, CacheMeta]`, `schemaVersion => 3` with `from2To3: (m, s) async => m.createTable(s.outbox)`, and `userTables => [orders, outbox]` (table below).

### Migrations

- Every table or column change increments `schemaVersion` and adds one `fromNToN+1` step generated with `dart run drift_dev make-migrations`; schema snapshots are committed under `drift_schemas/`.
- `test/core/storage/migration_test.dart` upgrades from every historical version to the current one using the generated schema helper; CI fails without a step for the new version.
- Destructive steps (drop + recreate) are allowed only for pure cache tables and carry a `// destructive: cache only` comment; user data is migrated, never dropped. Migrations run on the background isolate before `AppDatabase` resolves; the database opens lazily on the first repository query, never before `runApp` and never on the splash path ([../architecture/app-startup.md](../architecture/app-startup.md)).

HARD RULE: a table change without a matching `schemaVersion` bump and migration step never merges — drift throws at open and the app is unusable after update.

## Wipe on logout

`StorageWiper.wipeUserData()` (`lib/core/storage/storage_wiper.dart`) is the ONLY place that deletes user data.
`SessionManager.logout()` calls it; the logout sequence is owned by [session-and-auth.md](session-and-auth.md).

| Tier | Wiped | Kept |
|---|---|---|
| SecureStore | every key in `StorageKeys.userScoped` | `deviceId`, `dbKey` |
| PrefsStore | every key in `StorageKeys.userScoped`, every `draft.*` and `perm.primed.*` key | `installed`, `installedAt`, `sessionCount`, `onboardingCompleted`, `themeMode`, `locale`, `hapticsEnabled`, `consentRecord`, `lastReviewAskAt` |
| AppDatabase | `deleteAll` on every `userTables` entry plus every `cache_meta` row, in one transaction | reference/lookup tables that are not tenant- or user-specific |
| Memory | every repository's in-flight map and lookup cache via `invalidate` of the root prefix ([repositories-and-caching.md](repositories-and-caching.md)) | — |
| Files | `<support>/user/` recursively; user media in the image cache (`AppImageCache.manager.emptyCache()`, [images-and-assets.md](images-and-assets.md)) | temporary dir (OS-managed) |

- Account switch = wipe + sign-in; no "merge" of two users' rows. Settings → "Clear cache" deletes cache tables and the temporary dir only — never auth, consent or onboarding state.

HARD RULE: user-scoped data is registered in `StorageKeys.userScoped` or `AppDatabase.userTables`; a `delete`/`deleteAll` targeting user data outside `StorageWiper` is forbidden.

## Offline modes (this app: offline-first)

| Mode | Reads | Writes | Connectivity source |
|---|---|---|---|
| `cache` (default) | stale-while-revalidate from `AppDatabase` | require `NetworkStatus.online`; otherwise fail fast with `NetworkFailure` and show the offline banner ([notification-and-feedback.md](notification-and-feedback.md)) | `ConnectivityService` ([background-and-lifecycle.md](background-and-lifecycle.md)) |
| `offline-first` | same | local write + outbox row in ONE transaction; a sync worker drains the outbox | same + sync triggers (resume, online, background job) |

### Outbox contract (minimal)

```dart
class OutboxEntries extends Table {                      // lib/core/storage/tables/outbox_entries.dart
  IntColumn get seq => integer().autoIncrement()();      // row id = FIFO order
  TextColumn get entity => text()();                      // wire name, e.g. 'task'
  TextColumn get entityId => text()();
  TextColumn get op => textEnum<OutboxOp>()();            // upsert | delete (contracts.md §Sync)
  TextColumn get payload => text()();                     // changed fields (full record on create), {} for delete
  IntColumn get createdAt => integer()();                 // UTC ms
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  IntColumn get nextAttemptAt => integer().nullable()();
  TextColumn get lastError => text().nullable()();
  TextColumn get state => textEnum<OutboxState>()();      // pending | failed
  TextColumn get batchKey => text().nullable()();         // Idempotency-Key of the in-flight batch
  TextColumn get sentJson => text().nullable()();         // exact item sent, re-sent on retry
}
```

- Write path: `transaction { upsert entity (syncStatus: pending); OutboxQueue.enqueueUpsert }` — the UI sees the change from the Drift stream immediately with a visible "pending" marker.
- Drain: FIFO in batches of ≤ 100; transport errors back off `2^attempts` s capped at 300 s and keep the batch; only a `VALIDATION_ERROR` marks a row `failed`, which stays visible — never dropped silently.
- This app drains in batches through `POST /sync/push` and reads through `GET /sync/pull`: entity names, record fields, per-item results and the cursor are normative in the root `ai-context/contracts.md` §Sync. One `Idempotency-Key` (UUID v4) per batch, persisted with the batch and reused on every retry of that same batch, so server-side dedupe makes retries safe ([networking.md](networking.md)).
Sync engine states, conflict policy (server wins via `STALE_VERSION`), sync status UI and retention are owned by [offline-first-sync.md](offline-first-sync.md); a full implementation is in [../examples/offline-sync-queue.md](../examples/offline-sync-queue.md).

## Anti-patterns

- `FlutterSecureStorage(` or `SharedPreferences.getInstance(` outside `lib/core/storage/`.
- `encryptedSharedPreferences: true` — removed upstream recommendation; the default cipher is the only option.
- `read(key: 'access_token')` / `getBool('onboarded')` — raw keys outside `StorageKeys`.
- `setString(StorageKeys.x, jsonEncode(list))` — a JSON database in prefs.
- `intEnum<` in a drift table · `getApplicationDocumentsDirectory()` for the DB file.
- `import 'package:isar` / `package:realm` (EOL) / original `package:hive` in new code.
- `Hive.openBox(` without `encryptionCipher` for user data.
- `deleteAll()` or `delete(table)` on user data outside `StorageWiper`.
- A token, key or password in `AppDatabase`, `PrefsStore`, a file, a log line or an analytics parameter.

See also: [repositories-and-caching.md](repositories-and-caching.md) · [security-and-privacy.md](security-and-privacy.md) · [background-and-lifecycle.md](background-and-lifecycle.md) · [../architecture/app-startup.md](../architecture/app-startup.md)
· [session-and-auth.md](session-and-auth.md)
