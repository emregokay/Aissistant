# Background and Lifecycle

The app reacts to foreground/background transitions, network changes, memory pressure and power state
through two app-level services in `lib/core/platform/`: `AppLifecycle` (one `AppLifecycleListener`) and
`ConnectivityService` (transport events + reachability probe). This doc owns the lifecycle policy table, the
connectivity contract and the reconnect signal, background execution and battery/thermal degradation; the
offline banner's look is [notification-and-feedback.md](notification-and-feedback.md),
the retry UI is [loading-empty-error-states.md](loading-empty-error-states.md).

## Lifecycle policy

Mobile order: `detached → resumed → inactive → hidden → paused → detached`. One listener, one policy:

| Callback | Action | Owner of the rule |
|---|---|---|
| `onResume` | `ConnectivityService.probe()`; emit `resumed(after: Duration)` | this doc |
| `onResume`, away ≥ 5 min | repositories refresh stale data (`forceRefresh`, SWR) | [repositories-and-caching.md](repositories-and-caching.md) |
| `onResume` | `SessionManager.accessToken()` once — proactive refresh when the token is inside the 30 s leeway | [session-and-auth.md](session-and-auth.md) |
| `onResume`, away ≥ 5 min | biometric re-lock before any screen content | [session-and-auth.md](session-and-auth.md) |
| `onInactive` / `onHide` | privacy mask on sensitive routes (`FLAG_SECURE` / overlay) | [security-and-privacy.md](security-and-privacy.md) |
| `onPause` | persist form drafts; stop polling; cancel a screen-scoped GET `CancelToken` only when its owner re-issues the request on `onResume` (cancel contract) | [forms-and-validation.md](forms-and-validation.md) · [networking.md](networking.md) |
| `didHaveMemoryPressure` (via `WidgetsBindingObserver`) | `imageCache.clear()` + `clearLiveImages()`; drop in-memory caches | [images-and-assets.md](images-and-assets.md) |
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

- Registered as a `registerLazySingleton<AppLifecycle>` in `app/di/injection.dart`; cubits subscribe to
  `events` in their constructor and cancel the subscription in `close()`; `if (isClosed) return;` guards
  every emit after an await. `ConnectivityService` is a lazy singleton wrapped by one app-level
  `ConnectivityCubit` (`state.isOnline`) that screens read with `context.select`.

HARD RULE: exactly one `AppLifecycleListener` and one lifecycle `WidgetsBindingObserver` exist, both inside
`AppLifecycle`; a feature that needs a lifecycle signal subscribes to `AppLifecycle.events`, never adds
its own observer.

## Connectivity

`ConnectivityService` (`lib/core/platform/connectivity_service.dart`) turns transport events from
connectivity_plus 7.3.2 (2026) plus an active reachability probe into one `Stream<NetworkStatus>`.

| Input | Rule |
|---|---|
| Transport (`List<ConnectivityResult>`) | `none` → `offline` immediately; anything else → `probing`, never `online` on its own (captive portals, Wi-Fi without internet) |
| Reachability probe | `HEAD http://localhost:3000/api/health` through `ApiClient`, 3 s timeout, no auth header, no retry interceptor; 2xx–4xx = reachable, timeout/socket error = unreachable |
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
  ([notification-and-feedback.md](notification-and-feedback.md)).
- On `onlineRestored`: every visible `AppErrorView` whose failure is `NetworkFailure`/`TimeoutFailure`
  retries exactly once; repositories re-run SWR for watched streams; request dedupe prevents a stampede
  ([repositories-and-caching.md](repositories-and-caching.md)). Screens with data on
  screen do nothing visible beyond the "Back online" snack bar.
- A mutation submitted while `offline` fails fast with `NetworkFailure` (no 30 s wait): `ApiClient` checks
  `status.value` before sending non-idempotent requests.
- Offline-first apps instead queue the mutation in the outbox and sync on `onlineRestored`:
  [offline-first-sync.md](offline-first-sync.md).


## Battery and thermal awareness

Power state comes from one Pigeon host API (`PowerStateHostApi` — Android `PowerManager.isPowerSaveMode`
+ `getCurrentThermalStatus`, iOS `ProcessInfo.isLowPowerModeEnabled` + `thermalState`;
[platform-integration.md](platform-integration.md)) exposed as `PowerState` on
`AppLifecycle`, re-read on every `onResume`.

| Condition | Degradation |
|---|---|
| Low-power mode | polling intervals × 2; prefetch of next pages off; skeleton shimmer off; no background prefetch of images |
| Thermal `serious`/`critical` (iOS) · `THERMAL_STATUS_SEVERE`+ (Android) | `AppMotion` returns `Duration.zero` ([motion-and-haptics.md](motion-and-haptics.md)); `imageCache.maximumSizeBytes` 50 MB; realtime streams fall back to pull every 60 s |
| Paused (`onPause`) | zero timers, zero polling, zero location updates unless the feature is a foreground service |
| Battery not low required | all deferrable uploads (> 1 MB) wait for `requiresBatteryNotLow` or Wi-Fi |

- A `Timer.periodic` outside a view model is a defect; polling lives in the view model, runs only while its screen
  is active ([request-pacing.md](request-pacing.md) §3), and is cancelled on `Paused` and in `dispose`/`close`.
- Location, camera and Bluetooth sessions stop on `onPause` within 1 s unless the feature is declared as
  a foreground service / background mode ([platform-integration.md](platform-integration.md)).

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

See also: [../architecture/app-startup.md](../architecture/app-startup.md) ·
[notification-and-feedback.md](notification-and-feedback.md) ·
[loading-empty-error-states.md](loading-empty-error-states.md) ·
[repositories-and-caching.md](repositories-and-caching.md) ·
[networking.md](networking.md) ·
[platform-integration.md](platform-integration.md) ·
[performance-budgets.md](performance-budgets.md)
