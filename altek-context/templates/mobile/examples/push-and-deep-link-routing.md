# Example: Push and deep-link routing

Reference implementation of the external-navigation path: an untrusted `Uri` or push payload → `ExternalRouteResolver` (pure) → `PendingNavigation` (queue until navigation-ready) → `router.go(...)` through the normal guards. Rules live in [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md); the navigation-ready signal and splash gate live in [architecture/app-startup.md](architecture/app-startup.md). This file only shows the code.

| File | Role |
|---|---|
| `lib/app/router/external_routes.dart` | `ExternalRouteResolver` — input → typed route or `null`; no I/O |
| `lib/core/platform/pending_navigation.dart` | `PendingNavigation` — latest-wins queue, flushes post-frame once ready |
| `lib/core/platform/push_router.dart` | `PushRouter` — cold + warm push taps → resolver → queue |
| `lib/core/platform/deep_link_service.dart` | `DeepLinkService` — `app_links` raw stream → resolver → queue (only when that transport is chosen) |

## Resolver — the only place external input is interpreted

```dart
// lib/app/router/external_routes.dart
import 'package:go_router/go_router.dart';
import 'package:{{PACKAGE_NAME}}/app/router/routes.dart';

/// Pure. Treats every input as attacker-controlled and returns a typed route or null.
final class ExternalRouteResolver {
  const ExternalRouteResolver({required this.host});
  final String host; // AppEnv.deepLinkHost → {{DEEP_LINK_HOST}}

  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
  static const _maxLength = 200;

  GoRouteData? fromUri(Uri uri) {
    if (uri.scheme != 'https') return null;
    if (uri.host != host && uri.host != 'www.$host') return null;
    if (uri.path.length > _maxLength) return null;
    return fromSegments(uri.pathSegments);
  }

  GoRouteData? fromPayload(Map<String, Object?> data) {
    final route = data['route'];
    if (route is! String || route.length > _maxLength || !route.startsWith('/')) return null;
    final uri = Uri.tryParse(route);
    return uri == null ? null : fromSegments(uri.pathSegments);
  }

  GoRouteData? fromSegments(List<String> segments) => switch (segments) {
        [] || ['home'] => const HomeRoute(),
        ['orders'] => const OrderListRoute(),
        ['orders', final id] when _id.hasMatch(id) => OrderDetailRoute(id: _slug(id)),
        ['settings', 'notifications'] => const NotificationSettingsRoute(),
        _ => null, // unknown → caller maps to NotFoundRoute
      };

  static String _slug(String s) => s.trim().toLowerCase();
}
```

Adding a deep-linkable route means adding one `case` here and one row to the resolver test — nothing else.

## Pending navigation queue

```dart
// lib/core/platform/pending_navigation.dart
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/app/router/routes.dart';

final class PendingNavigation {
  PendingNavigation({required this.router, required this.navigationReady}) {
    navigationReady.addListener(_flush);
  }
  final GoRouter router;
  final ValueListenable<bool> navigationReady; // owned by bootstrap/app-startup

  static const _ttl = Duration(minutes: 10);     // app-startup.md: depth 1 (newest wins) · 10 min entry TTL
  GoRouteData? _pending;
  DateTime? _pendingAt;
  Uri? _lastUri;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Latest wins; null (unresolved input) becomes NotFoundRoute so the user sees feedback.
  void enqueue(GoRouteData? route, {Uri? source}) {
    if (source != null && _isDuplicate(source)) return;
    _pending = route ?? const NotFoundRoute();
    _pendingAt = DateTime.now();
    _flush();
  }

  void clear() => _pending = null; // call from logout cleanup

  void _flush() {
    final route = _pending;
    if (route == null || !navigationReady.value) return;
    _pending = null;
    if (DateTime.now().difference(_pendingAt!) > _ttl) return;   // an older target is dropped, never replayed
    WidgetsBinding.instance.addPostFrameCallback((_) => router.go(route.location));
  }

  bool _isDuplicate(Uri uri) {
    final now = DateTime.now();
    final dup = uri == _lastUri && now.difference(_lastAt) < const Duration(seconds: 2);
    _lastUri = uri;
    _lastAt = now;
    return dup;
  }

  void dispose() => navigationReady.removeListener(_flush);
}
```

HARD RULE: `PendingNavigation` navigates only inside `addPostFrameCallback` and only while `navigationReady.value` is true; a `go` issued in the same frame as the splash's own navigation is wiped by it.

Guards still run: an enqueued `OrderDetailRoute` for an anonymous user lands on `LoginRoute(from:)` and resumes afterwards. `navigationReady` flips back to `false` during logout and `clear()` runs in the logout cleanup list, so a warm tap after logout never pushes content over the login screen.

<!-- IF:mobile.push -->
## Push taps — cold and warm

```dart
// lib/core/platform/push_router.dart
import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:{{PACKAGE_NAME}}/app/router/external_routes.dart';
import 'package:{{PACKAGE_NAME}}/core/analytics/analytics_service.dart';
import 'package:{{PACKAGE_NAME}}/core/platform/pending_navigation.dart';

final class PushRouter {
  PushRouter({required this.messaging, required this.resolver, required this.pending, required this.analytics});
  final FirebaseMessaging messaging;
  final ExternalRouteResolver resolver;
  final PendingNavigation pending;
  final AnalyticsService analytics;
  StreamSubscription<RemoteMessage>? _sub;

  /// Called once from bootstrap(); never requests permission, never registers tokens.
  Future<void> start() async {
    final initial = await messaging.getInitialMessage(); // terminated → tap (consumed once)
    if (initial != null) _onTap(initial);
    _sub = FirebaseMessaging.onMessageOpenedApp.listen(_onTap); // background → tap
  }

  void _onTap(RemoteMessage message) {
    final data = message.data;
    final route = resolver.fromPayload(data);
    analytics.track(PushOpened(dispatchId: data['dispatch_id'] as String?, routed: route != null));
    pending.enqueue(route);
  }

  Future<void> dispose() async => _sub?.cancel();
}
```

`PushRouter` stays dumb: no screen names, no repository calls. Foreground display (`onMessage` → local notification) and token registration are separate services per [standards/push-notifications.md](standards/push-notifications.md).
<!-- /IF -->

<!-- IF:mobile.deep_links -->
## Deep links

With the default built-in transport there is no service to write: the router receives the link and guard step 2 parks it in `SplashRoute(from:)`. The splash resumes it once the session resolves:

```dart
// inside StartupScreen._decide() (examples/app-bootstrap-and-router.md §5), after StartupGate reports the session resolved
final from = widget.from;                                   // ?from=<encoded location>
final target = from == null ? null : resolver.fromSegments(Uri.parse(from).pathSegments);
WidgetsBinding.instance.addPostFrameCallback((_) => (target ?? const HomeRoute()).go(context));
```

Only when the raw `Uri` stream is required (attribution SDK, email-link sign-in) does `DeepLinkService` exist — and then built-in deep linking is disabled in both platform configs:

```dart
// lib/core/platform/deep_link_service.dart — app_links 7.2.2 (2026-10) transport only
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:{{PACKAGE_NAME}}/app/router/external_routes.dart';
import 'package:{{PACKAGE_NAME}}/core/platform/pending_navigation.dart';

final class DeepLinkService {
  DeepLinkService({required this.links, required this.resolver, required this.pending});
  final AppLinks links; // constructed in bootstrap() before runApp — the first link is otherwise missed
  final ExternalRouteResolver resolver;
  final PendingNavigation pending;
  StreamSubscription<Uri>? _sub;

  Future<void> start() async {
    final initial = await links.getInitialLink();           // cold start
    if (initial != null) _onUri(initial);
    _sub = links.uriLinkStream.listen(_onUri);              // warm; may re-deliver the initial link
  }

  void _onUri(Uri uri) => pending.enqueue(resolver.fromUri(uri), source: uri); // 2 s de-dupe inside

  Future<void> dispose() async => _sub?.cancel();
}
```
<!-- /IF -->

## Wiring

<!-- IF:mobile.state=riverpod -->
```dart
// lib/core/platform/platform_providers.dart
@Riverpod(keepAlive: true)
ExternalRouteResolver externalRouteResolver(Ref ref) =>
    ExternalRouteResolver(host: ref.watch(appEnvProvider).deepLinkHost);

@Riverpod(keepAlive: true)
PendingNavigation pendingNavigation(Ref ref) {
  final pending = PendingNavigation(
    router: ref.watch(appRouterProvider),
    navigationReady: ref.watch(navigationReadyProvider), // ValueNotifier<bool> from bootstrap
  );
  ref.onDispose(pending.dispose);
  return pending;
}
```
`bootstrap()` reads `container.read(pushRouterProvider).start()` after the router provider exists; `start()` is idempotent-guarded by a `bool _started`.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
```dart
// lib/app/di/injection.dart (injectable module)
@module
abstract class PlatformModule {
  @lazySingleton
  ExternalRouteResolver resolver(AppEnv env) => ExternalRouteResolver(host: env.deepLinkHost);

  @lazySingleton
  PendingNavigation pendingNavigation(GoRouter router, NavigationReady ready) =>
      PendingNavigation(router: router, navigationReady: ready.listenable);
}
```
`bootstrap()` calls `getIt<PushRouter>().start()` after `configureDependencies()`; the logout use case calls `getIt<PendingNavigation>().clear()`.
<!-- /IF -->

## Tests

```dart
// test/app/router/external_routes_test.dart
void main() {
  const resolver = ExternalRouteResolver(host: 'example.com');

  test('resolves https order link, normalizing the slug', () {
    final route = resolver.fromUri(Uri.parse('https://www.example.com/orders/ ABC-1 '));
    expect(route, isA<OrderDetailRoute>().having((r) => r.id, 'id', 'abc-1'));
  });

  test('rejects wrong scheme, wrong host, bad id, unknown path', () {
    expect(resolver.fromUri(Uri.parse('http://example.com/orders/1')), isNull);
    expect(resolver.fromUri(Uri.parse('https://evil.example.net/orders/1')), isNull);
    expect(resolver.fromUri(Uri.parse('https://example.com/orders/../admin')), isNull);
    expect(resolver.fromPayload({'route': 'https://example.com/orders/1'}), isNull); // must be a path
    expect(resolver.fromPayload({'route': '/nope'}), isNull);
  });
}
```

```dart
// test/core/platform/pending_navigation_test.dart
void main() {
  late FakeRouter router; late ValueNotifier<bool> ready; late PendingNavigation pending;
  setUp(() { router = FakeRouter(); ready = ValueNotifier(false); pending = PendingNavigation(router: router, navigationReady: ready); });

  testWidgets('holds the route until ready, then navigates post-frame', (tester) async {
    pending.enqueue(const OrderDetailRoute(id: '1'));
    await tester.pump();
    expect(router.locations, isEmpty);
    ready.value = true;
    await tester.pump();
    expect(router.locations, ['/orders/1']);
  });

  testWidgets('latest wins and unresolved input becomes not-found', (tester) async {
    pending..enqueue(const OrderDetailRoute(id: '1'))..enqueue(null);
    ready.value = true;
    await tester.pump();
    expect(router.locations, ['/not-found']);
  });

  testWidgets('same uri within 2 s is delivered once', (tester) async {
    ready.value = true;
    final uri = Uri.parse('https://example.com/orders/1');
    pending..enqueue(const OrderDetailRoute(id: '1'), source: uri)..enqueue(const OrderDetailRoute(id: '1'), source: uri);
    await tester.pump();
    expect(router.locations, hasLength(1));
  });

}
```

`FakeRouter` records `go(location)` calls; add a fourth case asserting `clear()` drops the pending route. The guard matrix test (route × auth state) is in `test/app/router/guards_test.dart`; cold-start links are exercised by the Patrol flow in [development/testing.md](development/testing.md).

## Anti-patterns

- `router.go(message.data['route'])` or `router.go(uri.toString())` — resolver skipped.
- `rootNavigatorKey.currentState!.push(` from an FCM or `app_links` callback — bypasses guards, runs on a disposed context at cold start.
- A retry loop polling `currentState != null` every 250 ms — replaced by the `navigationReady` listenable.
- `AppLinks()` constructed lazily inside a widget — the cold-start link is missed.
- Both `DeepLinkService` and built-in deep linking active — double navigation.
- `_pending` never cleared on logout — content pushed over the login screen.

See also: [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [architecture/app-startup.md](architecture/app-startup.md) · [examples/app-bootstrap-and-router.md](examples/app-bootstrap-and-router.md) · [development/testing.md](development/testing.md)
