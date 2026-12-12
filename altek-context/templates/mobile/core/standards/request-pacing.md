# Request Pacing

How often a request that a user or a timer can repeat may leave the app: the refresh throttle, the toggle
settle, the paging back-off, polling a live screen and the server's `Retry-After`. The server's rate limit is
the real limit; these guards keep a normal user far below it and stop a flaky network from turning into a
request storm. The concurrency of one request (request-id guard, busy-return, `droppable`) is owned by
[architecture/state-management.md](architecture/state-management.md); identical in-flight writes are coalesced
by `ApiClient` ([standards/networking.md](standards/networking.md)).

## 1. Guards

| A user can repeat | Guard (`lib/core/utils/request_guards.dart`) | Rule |
|---|---|---|
| Pull-to-refresh, a refresh button, a tab re-tap that refreshes | `RefreshThrottle` (3 s) | one refresh at a time; none sooner than 3 s after the last one ENDED; a throttled pull completes `onRefresh` at once and sends nothing; scroll-to-top on a re-tap still runs every time |
| Toggle: like, save, follow, star | `ToggleSync<K>` (350 ms) | the state flips on every tap; after 350 ms without a tap ONE request carries the settled value; nothing is sent when the taps cancel out; one request in flight per key; `Err` rolls back to the last server value; `dispose()` flushes a pending value and calls nothing back |
| Next page after a failure | `PagingBackoff` | the index trigger stays off for 2 s, doubling per failure up to 30 s, or for `retryAfter` when that is longer; the footer's Retry button bypasses it; a loaded page or a page-1 load resets it |
| Search text | 300 ms debounce + request-id guard | [standards/forms-and-validation.md](standards/forms-and-validation.md) |
| Submit | `droppable` | [architecture/state-management.md](architecture/state-management.md) |

HARD RULE: a toggle never sends one request per tap — it goes through `ToggleSync`; a failed next page is never
re-triggered by scrolling before `PagingBackoff.canLoad`; a user-repeatable refresh goes through `RefreshThrottle`.

```dart
// lib/core/utils/request_guards.dart — no Flutter import; `now` is injected so fakeAsync tests control time
final class RefreshThrottle {
  RefreshThrottle({this.minInterval = const Duration(seconds: 3), DateTime Function()? now}) : _now = now ?? DateTime.now;
  final Duration minInterval;
  final DateTime Function() _now;
  bool _running = false;
  DateTime? _endedAt;

  /// Runs [refresh] unless one runs or the last one ended < [minInterval] ago; returns whether it ran.
  Future<bool> run(Future<void> Function() refresh) async {
    if (_running || (_endedAt != null && _now().difference(_endedAt!) < minInterval)) return false;
    _running = true;
    try { await refresh(); return true; } finally { _running = false; _endedAt = _now(); }
  }
}

final class ToggleSync<K> {
  ToggleSync({required this.send, required this.onFailed, this.debounce = const Duration(milliseconds: 350)});
  final Future<Result<void>> Function(K key, bool wanted) send; // idempotent "already done" replies are Ok
  final void Function(K key, bool serverValue) onFailed;        // the view model restores serverValue
  final Duration debounce;
  final _server = <K, bool>{}, _wanted = <K, bool>{}, _timers = <K, Timer>{}, _inFlight = <K>{};
  bool _disposed = false;

  /// The view model has already flipped its state to [wanted]; [current] is the value before the first tap.
  void set(K key, {required bool wanted, required bool current}) {
    _server.putIfAbsent(key, () => current);
    _wanted[key] = wanted;
    _timers.remove(key)?.cancel();
    _timers[key] = Timer(debounce, () => unawaited(_flush(key)));
  }

  Future<void> _flush(K key) async {
    _timers.remove(key);
    final wanted = _wanted[key]!, server = _server[key]!;
    if (wanted == server || _inFlight.contains(key)) return;        // taps cancelled out, or the running call re-checks
    _inFlight.add(key);
    final ok = await send(key, wanted) is Ok;
    _inFlight.remove(key);
    if (!ok) { _wanted[key] = server; if (!_disposed) onFailed(key, server); return; }
    _server[key] = wanted;
    if (_wanted[key] != wanted) unawaited(_flush(key));               // a newer tap landed while in flight
  }

  void dispose() {
    _disposed = true;
    for (final key in _timers.keys.toList()) { _timers.remove(key)!.cancel(); unawaited(_flush(key)); }
  }
}

final class PagingBackoff {
  PagingBackoff({DateTime Function()? now}) : _now = now ?? DateTime.now;
  final DateTime Function() _now;
  Duration _delay = Duration.zero;
  DateTime? _until;

  bool get canLoad => _until == null || !_now().isBefore(_until!);
  void failed(Failure f) {
    _delay = _delay == Duration.zero ? const Duration(seconds: 2) : _delay * 2;
    if (_delay > const Duration(seconds: 30)) _delay = const Duration(seconds: 30);
    final server = f is ServerFailure ? f.retryAfter : null;
    _until = _now().add(server != null && server > _delay ? server : _delay);
  }
  void reset() { _delay = Duration.zero; _until = null; }
}
```

<!-- IF:mobile.state=riverpod -->
The guards are fields of the notifier; `ref.onDispose` calls `ToggleSync.dispose()`.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
The guards are fields of the cubit; `close()` calls `ToggleSync.dispose()` before `super.close()`.
<!-- /IF -->

## 2. `Retry-After`

- `ErrorMapper` reads the header on 429 and 503 into `ServerFailure.retryAfter` (`Duration?`,
  [standards/error-handling.md](standards/error-handling.md)); `RetryInterceptor` honours it inside its own
  3 tries ([standards/networking.md](standards/networking.md)), and the field carries it past them: paging and polling
  back-offs wait at least `retryAfter`.

```dart
// lib/core/network/retry_after.dart — delay-seconds or an HTTP-date; a past date waits zero
Duration? parseRetryAfter(String? value, {DateTime? now}) {
  final v = value?.trim() ?? ''; if (v.isEmpty) return null;
  final seconds = int.tryParse(v);
  if (seconds != null) return seconds < 0 ? null : Duration(seconds: seconds);
  try {
    final wait = HttpDate.parse(v).difference((now ?? DateTime.now()).toUtc()); // dart:io
    return wait.isNegative ? Duration.zero : wait;
  } on HttpException {
    return null;                                                                // unreadable → no server hint
  }
}
```

## 3. Polling a live screen

| Rule | Value |
|---|---|
| Owner | the view model holds the timer and cancels it on `Paused` and in its dispose hook ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)); the screen reports `setActive(bool)` |
| Active | every route between the screen and the root navigator is the top route of its navigator, the screen's shell branch is the selected one, and the app is resumed. `ModalRoute.isCurrent` of the screen's own route alone is true for the top route of a hidden branch and under a root-navigator sheet or dialog |
| Interval | read from state: `null` (no timer) while nothing on screen can change; every cadence is a constant of one `PollIntervals` class, never below 15 s; low-power mode doubles it ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) |
| Refresh | `refresh()` never moves `status` back to `loading`; a failure keeps the data and sets a "couldn't update" flag; it returns `bool` so the timer backs off (≥ 60 s or `retryAfter` after a 429); becoming active again refreshes at once only when the last success is older than the interval |
| Stale snapshots | when a CDN may answer with an older snapshot, rows merge by the server's `version`; a lower version never replaces a higher one |
| Side effects | a poll sends no analytics event and no screen view |
<!-- IF:modules.realtime -->
| Realtime | a live channel speeds updates up and slows the poll to its realtime interval; it never replaces the poll ([standards/realtime.md](standards/realtime.md)) |
<!-- /IF -->

## 4. Tests

| Subject | Assertion |
|---|---|
| `RefreshThrottle` | a second `run` inside 3 s returns `false` and sends nothing; one at 3 s after the end runs |
| `ToggleSync` | 3 taps in 300 ms → one request with the final value; 2 taps → none; failure → `onFailed` with the server value; a tap while in flight → a second request after the first lands; `dispose()` → no callback |
| `PagingBackoff` · `parseRetryAfter` | delays 2 · 4 · 8 · … · 30 s; a `retryAfter` of 45 s wins; `reset()` reopens at once · `'120'`, an HTTP-date, a past date (zero), `'soon'` (null) |
| Live screen | a branch switch, a pushed dialog and `Paused` each stop the fake timer; return refreshes only when stale |

## Anti-patterns

- `onTap: () => repo.toggleLike(id)` — one request per tap; `ToggleSync`.
- Pagination that re-triggers `loadMore()` from `itemBuilder` while `pageFailure != null` and the back-off runs.
- `Timer.periodic` started in a screen `State`; a poll that keeps running in a hidden branch; `route.isCurrent` as the "on screen" test inside a tab shell.
- A poll interval literal (`Duration(seconds: 10)`) in a feature; a poll that sends `screen_view`; a back-off shorter than `retryAfter`.

See also: [architecture/state-management.md](architecture/state-management.md) · [standards/networking.md](standards/networking.md) · [standards/error-handling.md](standards/error-handling.md) · [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) · [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) · [development/testing.md](development/testing.md)
