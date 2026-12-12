# Push Notifications

Push is FCM on both platforms (APNs behind it on iOS): firebase_messaging 16.7.0 (~2026-09) for transport and
flutter_local_notifications 22.3.1 (~2026-09) for foreground display and scheduling, both imported only by
`PushService` (`lib/core/platform/push_service.dart`). This doc owns setup, permission timing, the token
lifecycle, the state × message handling table, channels, local notifications, badge and push analytics.
Routing a tap is owned by [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md).

## 1. Setup

| Item | Rule |
|---|---|
| Credentials | APNs **.p8** key (never a .p12 certificate) uploaded to Firebase; one Firebase app per flavor, `google-services.json` / `GoogleService-Info.plist` per flavor ([operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md)) |
| iOS | capabilities Push Notifications + Background Modes → Remote notifications; `aps-environment` entitlement; with the UIScene lifecycle the `UNUserNotificationCenter` delegate is set explicitly in `AppDelegate` |
| Android | `POST_NOTIFICATIONS` in the manifest; `compileSdk` ≥ 35 and core-library desugaring for scheduling; default channel meta-data `com.google.firebase.messaging.default_notification_channel_id` = `transactional` |
| Background handler | registered with `FirebaseMessaging.onBackgroundMessage` before `runApp`; rule below |
| Exact files | manifest and plist edits are owned by [operations/platform-config.md](operations/platform-config.md) |

HARD RULE: the background handler is a top-level function annotated `@pragma('vm:entry-point')` that calls
`Firebase.initializeApp()` first, touches no UI, navigation or DI graph, and finishes in < 30 s; an anonymous
closure or instance method is never callable from the background isolate.
Registering it before `runApp` needs no Firebase initialisation: `onBackgroundMessage` only stores the callback;
`Firebase.initializeApp()` runs in `bootstrap()` ([architecture/app-startup.md](architecture/app-startup.md)) and again inside the handler's own isolate.

```dart
// lib/core/platform/push_service.dart — contract; the two plugins are imported only here and in push_router.dart
abstract interface class PushService {
  Future<void> init();                       // bootstrap: channels, local plugin, onMessage, onTokenRefresh — no prompt, no registration
  Future<PermissionOutcome> requestPermission({bool provisional = false}); // only from a priming screen or a settings toggle
  Future<bool> isAuthorized();               // getNotificationSettings(); never prompts
  Future<void> registerForSession();         // after authResolved == authenticated; single-flight
  Future<void> unregister();                 // logout, "all notifications off", account deletion
  Future<void> setBadge(int count);
}

@pragma('vm:entry-point')
Future<void> onBackgroundMessage(RemoteMessage message) async {
  await Firebase.initializeApp();            // own isolate — persist or enqueue only, < 30 s
  await PushBackgroundWork.handle(message.data);
}
```

## 2. Permission timing

HARD RULE: `requestPermission()` is never called at first launch, in `bootstrap()`, on the splash or inside
onboarding; it runs only after the user taps "Enable notifications" on a priming screen or a settings toggle,
and the answer never gates token registration.

- The priming screen names the categories the user will receive and offers "Not now"; it is re-shown only after
  `PermissionService.declinedWithin` expires (cadence set by the profile docs) and never after an error. Prime → request → denied → blocked follows the
  `PermissionService` state machine in [standards/platform-integration.md](standards/platform-integration.md).
- iOS prompts once per install: when the product can start quietly, call `requestPermission(provisional: true)`
  first (silent delivery to Notification Center, no dialog) and prompt for full alerts from a later value moment.
- Android 13+ requires `POST_NOTIFICATIONS`; two denials block the permission. Below 13 the status is
  `authorized` unless the user disabled the app in OS settings.
- `isAuthorized()` re-runs on `AppLifecycle.onResume`; a blocked state renders the settings row as
  "Enable in Settings" → `openSettings()`.

## 3. Token lifecycle

| Event | Action |
|---|---|
| Session resolves `authenticated` (login, restored session) | `registerForSession()`: iOS waits for `getAPNSToken()` (null → retry) → `getToken()` → `POST /devices/push-tokens {token, platform, appVersion, locale}`; 4 attempts with 2 s · 5 s · 12 s backoff; 4xx stops; triggered from the authed bootstrap in [architecture/app-startup.md](architecture/app-startup.md), never from `bootstrap()` |
| `onTokenRefresh` | re-register when a session exists; otherwise the token is picked up at the next login |
| App update or locale change | re-register: `StorageKeys.pushRegistration` holds `sha256(token + appVersion + locale)`; a matching hash skips the call |
| Logout · account deletion | server `DELETE` first, then `deleteToken()`, then clear `StorageKeys.pushRegistration` — in the logout cleanup list |
| "All notifications" toggle off | `unregister()`; a single category off is a server preference, the token stays |
| Server receives `UNREGISTERED` / `NotRegistered` | server deletes the token row; the client does nothing |

HARD RULE: the push token is registered only for an authenticated session and deleted on logout; a token
registered in `bootstrap()` or kept after sign-out delivers one user's notifications to the next.

## 4. Handling by app state

| State | Visible message (`notification` + `data`) | Data-only message | Tap |
|---|---|---|---|
| Foreground | OS shows nothing; `onMessage` → `PushService` posts a local notification carrying `jsonEncode(data)` as payload — suppressed when the current route equals `data['route']` (the screen refreshes through repository invalidation instead) | `onMessage` → repository invalidation / sync trigger; no banner unless `data['display'] == 'true'` | `onDidReceiveNotificationResponse` → `PushRouter` |
| Background | OS displays it; handler not invoked for the notification block | `onBackgroundMessage`: persist, enqueue sync, update badge | `onMessageOpenedApp` → `PushRouter` |
| Terminated | OS displays it | handler runs on Android; on iOS only with `content-available: 1` and never after a force-quit | `getInitialMessage()` (consumed once) · local: `getNotificationAppLaunchDetails()` → `PushRouter` |

- All three tap sources end in `PushRouter` → `ExternalRouteResolver` → `PendingNavigation`; the payload keys
  (`route`, `params`, `dispatch_id`) and the allowlist are the contract in
  [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md); code in
  [examples/push-and-deep-link-routing.md](examples/push-and-deep-link-routing.md).
- The server sends visible notifications as `notification` + `data` (the OS renders in background, `data`
  carries the route) and silent syncs as data-only with `content-available`. FCM `data` values are strings;
  the payload stays ≤ 4 KB and never contains PII or a token ([standards/security-and-privacy.md](standards/security-and-privacy.md)).
- Time-sensitive sync is a silent push, not a shorter background period ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)).

## 5. Channels and categories

| Channel id (`PushChannels`) | Android importance | Content | In-app toggle |
|---|---|---|---|
| `transactional` | high (heads-up + sound) | status changes of things the user did (orders, approvals, security) | none — OS settings only |
| `reminders` | default | scheduled local reminders (§6) | yes |
| `social` | default | mentions, messages, assignments | yes |
| `marketing` | low (no sound) | promotions, tips | yes — default **off**, separate consent |

- Channels are created in `init()` with `createNotificationChannel`; importance is immutable after creation —
  changing it means a new id and `deleteNotificationChannel` of the old one. Names and descriptions are ARB
  keys ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)).
- iOS categories mirror the ids (`UNNotificationCategory`, ≤ 4 actions); the server selects both via
  `android.notification.channel_id` and `apns.payload.aps.category`. An unknown channel falls back to `transactional`.
- Per-category preferences are a server record; the settings screen reads them, never the OS state alone.

## 6. Local notifications

- Scheduling uses `zonedSchedule` with `tz.TZDateTime` (`tz.initializeTimeZones()` and `tz.local` set in bootstrap)
  and `AndroidScheduleMode.inexactAllowWhileIdle`; `SCHEDULE_EXACT_ALARM` is requested only by alarm/calendar products.
- Ids are deterministic (`entityId.hashCode & 0x7fffffff`) so an updated entity replaces its reminder and a
  deleted one cancels it; ≤ 64 pending notifications (iOS cap), oldest-due first.
- Android: `ScheduledNotificationReceiver` + `ScheduledNotificationBootReceiver` and `RECEIVE_BOOT_COMPLETED` in
  the manifest; without them scheduled notifications silently never fire. iOS re-schedules on next launch.
- Payload = the same `data` JSON as a push, so a tap routes through `PushRouter` with no second code path.

## 7. Badge

- The badge shows the server-side unread count: APNs `aps.badge` on delivery, `setBadge(count)` after the inbox
  or a detail screen marks items read, `setBadge(0)` on logout; Android launcher badges come from channel
  notifications and are not set directly.

## 8. Analytics and logging

<!-- IF:mobile.analytics -->
| Event | When | Params |
|---|---|---|
| `push_permission_prompted` / `push_permission_granted` / `push_permission_denied` | around `requestPermission()` | `provisional`, `source` (`priming` · `settings`) |
| `push_received` | `onMessage` only (foreground) | `channel`, `dispatch_id` |
| `push_opened` | once per tap in `PushRouter`, one `openedAt` | `dispatch_id`, `routed` |

Delivery and server-side opens correlate on `dispatch_id`; events go through `AnalyticsService`
([standards/analytics-and-consent.md](standards/analytics-and-consent.md)) and are dropped without consent.
<!-- /IF -->
Registration and permission failures are logged through `AppLogger` at `warning` with no token value
([standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)).

## Anti-patterns

- `requestPermission(` in `bootstrap()`, `main.dart`, a splash or an onboarding page; `registerPushToken()` before `authResolved`.
- An anonymous closure or instance method passed to `onBackgroundMessage`; `Navigator`/`router.go` inside the background handler.
- Expecting `onMessage` to display anything; a second queue or `_readyToRoute` flag in push code instead of `PendingNavigation`.
- `getToken()` on iOS without checking `getAPNSToken()`; a token kept in memory across logout.
- Raising a channel's importance in place; a channel name as a Dart literal instead of an ARB key.
- `AndroidScheduleMode.exactAllowWhileIdle` for reminders; `.p12` APNs certificates.

See also: [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [architecture/app-startup.md](architecture/app-startup.md) · [standards/platform-integration.md](standards/platform-integration.md) · [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) · [examples/push-and-deep-link-routing.md](examples/push-and-deep-link-routing.md)
