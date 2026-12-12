# Background and Lifecycle

The app reacts to foreground/background transitions, network changes, memory pressure and power state
through two app-level services in `lib/core/platform/`: `AppLifecycle` (one `AppLifecycleListener`) and
`ConnectivityService` (transport events + reachability probe). This doc owns the lifecycle policy table, the
connectivity contract and the reconnect signal, background execution and battery/thermal degradation; the
offline banner's look is [standards/notification-and-feedback.md](standards/notification-and-feedback.md),
the retry UI is [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md).

## Lifecycle policy

Mobile order: `detached → resumed → inactive → hidden → paused → detached`. One listener, one policy:

| Callback | Action | Owner of the rule |
|---|---|---|
| `onResume` | `ConnectivityService.probe()`; emit `resumed(after: Duration)` | this doc |
| `onResume`, away ≥ 5 min | repositories refresh stale data (`forceRefresh`, SWR) | [standards/repositories-and-caching.md](standards/repositories-and-caching.md) |
<!-- IF:auth.enabled -->
| `onResume` | `SessionManager.accessToken()` once — proactive refresh when the token is inside the 30 s leeway | [standards/session-and-auth.md](standards/session-and-auth.md) |
<!-- /IF -->
<!-- IF:auth.biometric -->
| `onResume`, away ≥ 5 min | biometric re-lock before any screen content | [standards/session-and-auth.md](standards/session-and-auth.md) |
<!-- /IF -->
| `onInactive` / `onHide` | privacy mask on sensitive routes (`FLAG_SECURE` / overlay) | [standards/security-and-privacy.md](standards/security-and-privacy.md) |
| `onPause` | persist form drafts; stop polling; cancel a screen-scoped GET `CancelToken` only when its owner re-issues the request on `onResume` (cancel contract) | [standards/forms-and-validation.md](standards/forms-and-validation.md) · [standards/networking.md](standards/networking.md) |
<!-- IF:mobile.analytics -->
| `onPause` | `AnalyticsService.flush()` within 2 s | [standards/analytics-and-consent.md](standards/analytics-and-consent.md) |
<!-- /IF -->
<!-- IF:modules.realtime -->
| `onPause` ≥ 30 s / `onResume` | realtime disconnect / reconnect | [standards/realtime.md](standards/realtime.md) |
<!-- /IF -->
| `didHaveMemoryPressure` (via `WidgetsBindingObserver`) | `imageCache.clear()` + `clearLiveImages()`; drop in-memory caches | [standards/images-and-assets.md](standards/images-and-assets.md) |
| `onDetach` | nothing — no I/O is guaranteed to finish | this doc |

```dart
// lib/core/platform/app_lifecycle.dart — the ONLY lifecycle observer in the app
sealed class LifecycleEvent { const LifecycleEvent(); }
final class Resumed extends LifecycleEvent { const Resumed({required this.after}); final Duration after; }
final class Paused extends LifecycleEvent { const Paused(); }
final class Hidden extends LifecycleEvent { const Hidden(); }

class AppLifecycle with WidgetsBindingObserver {
  AppLifecycle() {
    _listener = AppLifecycleListener(onResume: _onResume, onPause: _onPause, onHide: _onHide);
    WidgetsBinding.instance.addObserver(this); // memory pressure only
  }
  late final AppLifecycleListener _listener;
  final _events = StreamController<LifecycleEvent>.broadcast();
  DateTime? _pausedAt;

  Stream<LifecycleEvent> get events => _events.stream;
  Stream<Resumed> resumedAfter(Duration d) =>
      events.whereType<Resumed>().where((e) => e.after >= d);

  void _onPause() { _pausedAt = DateTime.now(); _events.add(const Paused()); }
  void _onResume() =>
      _events.add(Resumed(after: _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!)));
  void _onHide() => _events.add(const Hidden());
  @override void didHaveMemoryPressure() => PaintingBinding.instance.imageCache..clear()..clearLiveImages();
  void dispose() { _listener.dispose(); WidgetsBinding.instance.removeObserver(this); _events.close(); }
}
```

<!-- IF:mobile.state=riverpod -->
- Exposed as `appLifecycleProvider` (keep-alive, created post-frame per [architecture/app-startup.md](architecture/app-startup.md));
  view models consume it with `ref.listen(appLifecycleProvider.select(...))` or by watching a
  `StreamProvider` derived from `resumedAfter(const Duration(minutes: 5))`. `ConnectivityService` is
  `connectivityProvider` (keep-alive); screens read `ref.watch(connectivityProvider).isOnline`.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
- Registered as a `registerLazySingleton<AppLifecycle>` in `app/di/injection.dart`; cubits subscribe to
  `events` in their constructor and cancel the subscription in `close()`; `if (isClosed) return;` guards
  every emit after an await. `ConnectivityService` is a lazy singleton wrapped by one app-level
  `ConnectivityCubit` (`state.isOnline`) that screens read with `context.select`.
<!-- /IF -->

HARD RULE: exactly one `AppLifecycleListener` and one lifecycle `WidgetsBindingObserver` exist, both inside
`AppLifecycle`; a feature that needs a lifecycle signal subscribes to `AppLifecycle.events`, never adds
its own observer.

## Connectivity

`ConnectivityService` (`lib/core/platform/connectivity_service.dart`) turns transport events from
connectivity_plus 7.3.2 (2026) plus an active reachability probe into one `Stream<NetworkStatus>`.

| Input | Rule |
|---|---|
| Transport (`List<ConnectivityResult>`) | `none` → `offline` immediately; anything else → `probing`, never `online` on its own (captive portals, Wi-Fi without internet) |
| Reachability probe | `HEAD {{API_BASE_URL}}/health` through `ApiClient`, 3 s timeout, no auth header, no retry interceptor; 2xx–4xx = reachable, timeout/socket error = unreachable |
| Probe triggers | start, every transport change, `onResume`, every `NetworkFailure`/`TimeoutFailure` from `ApiClient`, and every 30 s while `offline` (stops when `online`) |
| Debounce | `offline` is published after 2 s of consecutive failure; `online` is published on the first successful probe |
| Transitions | `onlineRestored` fires exactly once per `offline → online` edge; nothing fires on `online → online` |
| Last known | `status.value` is synchronous for guards and the banner; it starts as `probing`, never as `offline` |

```dart
// lib/core/platform/connectivity_service.dart — contract
enum NetworkStatus { probing, online, offline }

abstract interface class ConnectivityService {
  ValueListenable<NetworkStatus> get status;   // synchronous read for banner/guards
  bool get isOnline;                           // status.value == NetworkStatus.online
  Stream<NetworkStatus> get changes;           // distinct transitions only
  Stream<void> get onlineRestored;             // one event per offline → online edge
  Future<NetworkStatus> probe();               // forced reachability check (≤ 3 s)
  Future<void> start();                        // called post-frame from deferredInit()
}
```

HARD RULE: `online` means transport ≠ `none` AND the reachability probe succeeded within 3 000 ms; a
transport event alone never sets `NetworkStatus.online`.

### Offline banner and auto-retry

- `OfflineBanner` reads `status` and shows after 2 s of `offline`; it is the only app-wide offline surface
  ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)).
- On `onlineRestored`: every visible `AppErrorView` whose failure is `NetworkFailure`/`TimeoutFailure`
  retries exactly once; repositories re-run SWR for watched streams; request dedupe prevents a stampede
  ([standards/repositories-and-caching.md](standards/repositories-and-caching.md)). Screens with data on
  screen do nothing visible beyond the "Back online" snack bar.
- A mutation submitted while `offline` fails fast with `NetworkFailure` (no 30 s wait): `ApiClient` checks
  `status.value` before sending non-idempotent requests.
<!-- IF:mobile.offline=offline-first -->
<!-- IF:mobile.profile=enterprise -->
- Offline-first apps instead queue the mutation in the outbox and sync on `onlineRestored`:
  [standards/offline-first-sync.md](standards/offline-first-sync.md).
<!-- /IF -->
<!-- /IF -->

<!-- IF:mobile.background -->
## Background work

Background execution is opportunistic on both platforms; the product never promises "syncs every N
minutes". workmanager 0.10.10 (2026) is the one scheduler.

| Constraint | Android (WorkManager) | iOS (BGTaskScheduler) |
|---|---|---|
| Periodic minimum | 15 min (`registerPeriodicTask`, `frequency ≥ 15 min`) | none guaranteed; `BGAppRefreshTask` ≈ 30 s runtime, hours or days apart |
| Long work | `registerOneOffTask` with `Constraints(networkType: .connected, requiresBatteryNotLow: true)` | `BGProcessingTask`: minutes, usually only while charging |
| Registration | task names in one `BackgroundTasks` registry (`core/platform/`) | identifiers listed in `BGTaskSchedulerPermittedIdentifiers`; `UIBackgroundModes` has `fetch`/`processing` ([operations/platform-config.md](operations/platform-config.md)) |
| Entry point | `@pragma('vm:entry-point') void callbackDispatcher()` top-level; `BackgroundIsolateBinaryMessenger.ensureInitialized(token)` before any plugin call | same dispatcher |
| Storage in the isolate | `SharedPreferencesAsync` (shared_preferences 2.5.6 (2026-10)), Drift with `shareAcrossIsolates: true`; secure storage read-only | same |
| Payload | `inputData` ≤ 10 KB of primitives; ids, never entities | same |
| Result | `true` on success, `false` to retry with backoff (≤ 3 attempts), then give up and leave a `syncFailedAt` marker for the foreground | same |

- Every task is idempotent and re-entrant: it reads its own cursor, writes through the same repositories
  the foreground uses, and tolerates being killed mid-run.
- No UI, no navigation, no `AppLogger` console output, no DI graph assumptions beyond what the dispatcher
  builds itself: the background isolate has its own DI container ([architecture/dependency-injection.md](architecture/dependency-injection.md)).
<!-- IF:mobile.push -->
- Time-sensitive sync uses a silent data push (`content-available`) handled by the FCM background handler,
  not a shorter period ([standards/push-notifications.md](standards/push-notifications.md)).
<!-- /IF -->

HARD RULE: foreground sync on `onResume` and `onlineRestored` is the primary data-freshness path; a
background task only shortens the gap and no feature may depend on it having run.
<!-- /IF -->

## Battery and thermal awareness

Power state comes from one Pigeon host API (`PowerStateHostApi` — Android `PowerManager.isPowerSaveMode`
+ `getCurrentThermalStatus`, iOS `ProcessInfo.isLowPowerModeEnabled` + `thermalState`;
[standards/platform-integration.md](standards/platform-integration.md)) exposed as `PowerState` on
`AppLifecycle`, re-read on every `onResume`.

| Condition | Degradation |
|---|---|
| Low-power mode | polling intervals × 2; prefetch of next pages off; skeleton shimmer off; no background prefetch of images |
| Thermal `serious`/`critical` (iOS) · `THERMAL_STATUS_SEVERE`+ (Android) | `AppMotion` returns `Duration.zero` ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)); `imageCache.maximumSizeBytes` 50 MB; realtime streams fall back to pull every 60 s |
| Paused (`onPause`) | zero timers, zero polling, zero location updates unless the feature is a foreground service |
| Battery not low required | all deferrable uploads (> 1 MB) wait for `requiresBatteryNotLow` or Wi-Fi |

- A `Timer.periodic` outside a view model is a defect; polling lives in the view model, runs only while its screen
  is active ([standards/request-pacing.md](standards/request-pacing.md) §3), and is cancelled on `Paused` and in `dispose`/`close`.
- Location, camera and Bluetooth sessions stop on `onPause` within 1 s unless the feature is declared as
  a foreground service / background mode ([standards/platform-integration.md](standards/platform-integration.md)).

## Anti-patterns

- `WidgetsBindingObserver` with `didChangeAppLifecycleState` in a screen `State`; a second `AppLifecycleListener(`.
- `Connectivity().checkConnectivity()` called directly from a widget or repository; `result != ConnectivityResult.none` treated as online.
- An `OfflineBanner` toggled by a transport event without the probe; two offline surfaces on one screen.
- Retrying every failed request on reconnect without request dedupe; auto-retry that loops while still offline.
- `Timer.periodic(` in `initState` of a tab branch; polling that survives `onPause`.
- `Workmanager().registerPeriodicTask(` with `frequency` < 15 min; a callback dispatcher that is a closure or class method.
- Reading `SharedPreferencesWithCache` or `rootBundle` inside the background isolate; `openAppSettings()` from a task.
- A "sync every 15 minutes" promise in UI copy or store listing.
- `PowerState` ignored by polling code; animations running at `thermalState == .critical`.

See also: [architecture/app-startup.md](architecture/app-startup.md) ·
[standards/notification-and-feedback.md](standards/notification-and-feedback.md) ·
[standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) ·
[standards/repositories-and-caching.md](standards/repositories-and-caching.md) ·
[standards/networking.md](standards/networking.md) ·
[standards/platform-integration.md](standards/platform-integration.md) ·
[standards/performance-budgets.md](standards/performance-budgets.md)
