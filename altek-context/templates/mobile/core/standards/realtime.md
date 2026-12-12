# Realtime

One app-wide realtime connection that keeps server state fresh without polling. Realtime is an
enhancement: every screen works with it disabled, events are signals to reconcile, and the
connection follows the session and the app lifecycle.

## Files

| File (`lib/core/network/realtime/`) | Responsibility |
|---|---|
| `realtime_client.dart` → `RealtimeClient` | transport adapter: connect, send, raw frames, close codes; the only file that opens a socket |
| `realtime_service.dart` → `RealtimeService` | connection state machine, auth hand-off, backoff, heartbeat, subscriptions, envelope parsing, dedupe; exposes typed broadcast streams per channel |
| `realtime_event.dart` | `RealtimeEnvelope`, sealed `RealtimeConnectionState`, per-channel event DTOs with defensive `fromJson` |

```dart
sealed class RealtimeConnectionState { const RealtimeConnectionState(); }
final class RealtimeDisabled extends RealtimeConnectionState { const RealtimeDisabled(); }      // no realtimeUrl
final class RealtimeConnecting extends RealtimeConnectionState { const RealtimeConnecting(this.attempt); final int attempt; }
final class RealtimeConnected extends RealtimeConnectionState { const RealtimeConnected(this.since); final DateTime since; }
final class RealtimeDisconnected extends RealtimeConnectionState { const RealtimeDisconnected(this.reason); final DisconnectReason reason; }
enum DisconnectReason { offline, background, auth, server, manual }
```

`RealtimeService.connectionState` is a `ValueListenable` (replays the current value to late subscribers); event streams are broadcast and do not replay.

## Transport choice

| Transport | Package | Choose when |
|---|---|---|
| WebSocket (default with `mobile.backend=rest`) | `dart:io WebSocket` via `web_socket_channel` (version unverified) | server pushes events on channels; bidirectional (subscribe, ack) |
| socket.io | `socket_io_client` (version unverified) | an existing backend already speaks socket.io; use its Engine.IO ping and set `transports: ['websocket']`. A kit-generated backend moves to the raw contract below with its first phone client |
| SSE | dio `ResponseType.stream` ([standards/networking.md](standards/networking.md)) | server → client only, plain HTTP infrastructure, no subscribe protocol |
| Polling fallback | `Timer` inside `RealtimeService` only | socket down while HTTP is up — 60 s interval, stops on `RealtimeConnected` |
<!-- IF:mobile.backend=firebase -->
| Firestore snapshots (firebase_core 4.14.0, 2026-09) | `snapshots(includeMetadataChanges: true)` → `isFromCache` / `hasPendingWrites` drive the UI state; persistence stays on; no custom socket | BaaS backend |
<!-- /IF -->
<!-- IF:mobile.backend=supabase -->
| Supabase Realtime (supabase_flutter 2.18, 2026) | `supabase.channel()` Postgres Changes / Broadcast / Presence; the SDK re-authenticates channels on token refresh and pauses on app pause | BaaS backend |
<!-- /IF -->
<!-- IF:mobile.backend=graphql -->
| GraphQL subscriptions (graphql_flutter 5.3, 2026-04) | `WebSocketLink` with `initialPayload` from `SessionManager.accessToken()`; one link per app | GraphQL backend |
<!-- /IF -->

HARD RULE: a socket is opened only inside `lib/core/network/realtime/realtime_client.dart`; features never import a transport package.

## Wire contract

```json
{ "type": "{{DOMAIN_A}}.updated", "channel": "{{DOMAIN_A}}.{{RESOURCES}}", "ts": 1760000000000, "data": { "id": "…" } }
{ "type": "subscribe", "channels": ["{{DOMAIN_A}}.{{RESOURCES}}"] }
{ "type": "subscribed", "joined": ["…"], "denied": [{ "channel": "…", "reason": "FORBIDDEN" }] }
```

- `type` is required; payload ≤ 1 KB — an event is a trigger to go check, never a count and never the full entity. The server may batch (only the last event in a window is sent).
- Nested maps arrive as `Map<dynamic, dynamic>`: parse with `Map<String, Object?>.from(raw)`; a strict `is Map<String, dynamic>` check drops every nested event.
- `subscribed` must arrive within 10 s; `INVALID_CHANNEL` (typo) and `FORBIDDEN` (needs auth) are logged as distinct warnings. Unknown `type` → log + drop; a parse failure never closes the socket.
- Dedupe: FIFO `LinkedHashSet` of the last 200 event ids per channel; an event older than the row's `updatedAt` is dropped.

## Connect follows auth

| Session state | Connection |
|---|---|
| unresolved (startup) | nothing — wait for session resolution ([architecture/app-startup.md](architecture/app-startup.md)) |
| signed in | connect; the access token is fetched from the session layer immediately before EVERY connect (so it is never < 30 s from expiry) |
| guest / signed out | connect anonymously only when `RealtimeService.publicChannels` is non-empty; otherwise closed |
| logout | `manualClose = true` → close, no reconnect; sign-in → connect + resubscribe |
<!-- IF:auth.enabled -->
`RealtimeService` listens to `SessionManager.state` and calls `SessionManager.accessToken()` / `refresh()` — [standards/session-and-auth.md](standards/session-and-auth.md).
<!-- /IF -->

- Token transport: `Authorization` header on the upgrade request, or an `auth` frame as the first message — never `?token=` (query strings land in proxy logs).
- Expired token mid-connection: the server validates at handshake only. Close code `4401` or an `unauthorized` error → one token refresh → reconnect with the new token; two consecutive `4401` → the session-expired path.
- Never pass a token to a public-only connection: an expired token fails the handshake with no anonymous fallback.

HARD RULE: `?token=` never appears in a realtime URL; the token travels in a header or the first frame.

## Lifecycle, reconnect and heartbeat

| Trigger | Action |
|---|---|
| `AppLifecycleState.paused` / `hidden` | start a 10 s grace timer, then close (`DisconnectReason.background`); `inactive` (permission sheet, control centre) is NOT a trigger |
| `resumed` | cancel the grace timer or redial + resubscribe; reset backoff |
| `NetworkStatus.offline` ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) | close with `offline`, cancel the backoff timer, wait for `online` |
| `online` while disconnected | redial immediately (attempt 0) |
| close / error / subscribe timeout | `_scheduleReconnect()` — ONE idempotent scheduler, one `Timer?`; a second request while a timer is pending is a no-op |
| server `Retry-After` or close code 1013 | wait that long (min 60 s) before redialing |

- Backoff: 1 s → 2 s → 4 s → … capped at 30 s, ±20 % jitter, reset on `RealtimeConnected`; no give-up while foregrounded.
- Heartbeat: client `{"type":"ping","ts":…}` every 30 s, server pong; 2 missed pongs → close → reconnect. When the transport has its own ping (`WebSocket.pingInterval`, Engine.IO) use that and send no app-level ping.
- Every reconnect is a fresh handshake + fresh subscribe (the server has no session recovery), followed by a gap reconcile (below).
- The app never holds a socket in the background: iOS suspends it and Android Doze drops it; handshakes are rate-limited server-side.

HARD RULE: exactly one reconnect scheduler exists; two timers double-step the backoff and burn the handshake budget.

## Merging live events into state

| Event kind | Strategy |
|---|---|
| High-frequency deltas (progress, presence, ticker) | patch view-model state in place, throttle to one emit per 250 ms; never refetch per event |
| Entity created / updated in a visible list | upsert the row in `AppDatabase`; the repository `Stream` re-emits ([standards/repositories-and-caching.md](standards/repositories-and-caching.md)); the next full refresh replaces preview rows |
| Entity deleted | remove / tombstone the row; clear detail caches for that id |
| "New items" feed signal | buffer ids → "N new" banner → merge on tap; or debounce 1.2 s → refetch page 1 and diff against loaded ids |
| Aggregates (dashboard counters) | debounced invalidate, 500 ms – 2 s |
| Reconnect after a drop | gap reconcile: refetch with `since=<lastEventTs>` or page 1; events emitted while disconnected are lost |

- An event for a row with an optimistic mutation in flight applies only when `ts` is newer than the local operation ([architecture/state-management.md](architecture/state-management.md) owns optimistic updates).
- Stale guard: a view model runs the liveness check of [architecture/state-management.md](architecture/state-management.md) §4 before applying an event that arrived after `dispose`.
<!-- IF:mobile.state=riverpod -->
- Consume through `@riverpod` stream providers per channel (`ordersEventsProvider`, autoDispose; `ref.onDispose` cancels); the view model `ref.listen`s and patches `state`.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
- The cubit subscribes in its constructor, cancels in `close()`, and guards every `emit` with `isClosed`; widgets rebuild via `BlocBuilder` only.
<!-- /IF -->

HARD RULE: widgets never `listen()` to realtime streams; events reach the UI through a repository stream or a view model.

## Offline degrade and status UI

| Condition | Behaviour |
|---|---|
| `RealtimeDisabled` (`AppEnv.realtimeUrl` null) | all hooks inert; screens use pull-to-refresh and SWR only |
| `RealtimeDisconnected(offline)` | offline banner ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)); no polling |
| `RealtimeDisconnected(server)` / `RealtimeConnecting(attempt ≥ 2)` | "Reconnecting…" status derived from `connectionState`; 60 s polling fallback for surfaces with a channel |
| `RealtimeConnected` after a drop | banner auto-dismisses; gap reconcile runs once |

Static "Live"/"Connected" copy is forbidden — status text derives from `connectionState`; lists show "Updated 2 min ago" from the last successful fetch.

## Adding a channel

1. Add the channel name to `RealtimeService.channels` (or `publicChannels`); one subscribe message carries all channels.
2. Add an event DTO with a defensive `fromJson` returning `null` on a missing required key ([standards/models-and-serialization.md](standards/models-and-serialization.md)) and a parser test in `test/core/network/realtime/`.
3. Pick the merge-strategy row first; filter client-side only with fields the payload carries — missing fields are a backend ask, never a guess.
4. Test reconnect and dedupe with a fake `RealtimeClient` and `fakeAsync` ([development/testing.md](development/testing.md)).

## Anti-patterns

- `WebSocketChannel.connect(` / `WebSocket.connect(` / `io(` outside `realtime_client.dart`.
- `?token=` in a `wss://` URL · a token passed to a public-only connection.
- `Timer.periodic(` polling on a surface that has a channel while `RealtimeConnected`.
- `.listen(` on a realtime stream inside a widget `initState`.
- Refetch or `invalidate` per message on a high-frequency channel.
- `is Map<String, dynamic>` on a nested payload · counting events ("3 new") instead of reconciling.
- Reconnect on `AppLifecycleState.inactive` · two reconnect timers · backoff without jitter.
- Hard-coded "Live" label · a screen that breaks when `realtimeUrl` is null.

See also: [standards/networking.md](standards/networking.md) · [standards/repositories-and-caching.md](standards/repositories-and-caching.md) · [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) · [standards/notification-and-feedback.md](standards/notification-and-feedback.md) · [architecture/state-management.md](architecture/state-management.md)
<!-- IF:auth.enabled -->
· [standards/session-and-auth.md](standards/session-and-auth.md)
<!-- /IF -->
