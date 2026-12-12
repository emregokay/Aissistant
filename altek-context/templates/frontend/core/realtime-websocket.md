# Realtime & WebSocket

Native WebSocket layer that keeps server state fresh without polling. When the
realtime env is absent the whole layer is a silent no-op (§Configuration), so screens
ship before the backend channel exists.

## Modules

| File | Responsibility |
|---|---|
| `src/lib/ws/socket.ts` | WebSocket wrapper: connect, envelope parse, heartbeat, backoff, resubscribe |
| `src/lib/ws/RealtimeProvider.tsx` | Binds connection lifecycle to auth state |
| `src/lib/ws/hooks.ts` | `useRealtime` · `useRealtimeStatus` · `useRealtimeInvalidate` |

## Wire contract

```json
{ "channel": "{{DOMAIN_A}}.{{RESOURCES}}", "event": "updated", "payload": {} }
```

Subscribe / unsubscribe (server applies filtering when supported):

```json
{ "type": "subscribe", "channel": "{{DOMAIN_A}}.{{RESOURCES}}" }
{ "type": "unsubscribe", "channel": "{{DOMAIN_A}}.{{RESOURCES}}" }
```

Heartbeat: client sends `{ "type": "ping", "ts": <epoch ms> }` every 30s; server answers
`{ "type": "pong" }`; two missed pongs → dropped, start reconnect. Channel naming:
`domain.entity` (e.g. `{{DOMAIN_A}}.{{RESOURCES}}`, `workspace.notifications`).

## Auth handshake

| Client | Handshake |
|---|---|
| Web, cookie mode (default) | Browser attaches httpOnly cookies on the WS upgrade automatically — no token in the URL |
| Bearer/native clients only | `?token=` query param (native WebSocket cannot set an `Authorization` header); short-lived access token |

HARD RULE: in cookie mode the WS URL never carries `?token=` — query strings leak into proxy/server logs.

## Connection lifecycle

- Connect when `isAuthenticated` becomes true; logout sets `manualClose = true` — no reconnect.
- Reconnect: exponential backoff 1s → 2s → 4s → … capped at 30s, ±20% jitter.
  Every (re)connect re-subscribes all active channels — the hooks make this automatic.
- Provider order in `src/app/providers.tsx`:
  `QueryProvider → AuthProvider → ThemeProvider → RealtimeProvider → shell`.

## Hooks

```tsx
useRealtime<OrderEvent>("{{DOMAIN_A}}.{{RESOURCES}}", (event, payload) => { /* patch */ });

const status = useRealtimeStatus();
// "idle" | "connecting" | "open" | "reconnecting" | "closed" | "error" | "disabled"
```

HARD RULE: manual `socket.subscribe` + `useEffect` cleanup is forbidden — always the
hooks (auto cleanup, idempotent subscribe, re-subscribe on reconnect).

`useRealtimeInvalidate` — WS event → Query cache refresh, three call shapes:

```ts
// 1. Static keys
useRealtimeInvalidate("articles.new", [["articles", "list"], ["dashboard"]]);
// 2. Resolver — dynamic key from payload
useRealtimeInvalidate<{ runId: string }>("job.logs", (evt) => [["jobs", "logs", evt.payload.runId]]);
// 3. Filtered
useRealtimeInvalidate("ingestion.runs", [["ingestion", "list"]], {
  when: (evt) => evt.payload.status === "completed",
});
```

## Patch vs invalidate (decide per event type)

| Event type | Strategy |
|---|---|
| High-frequency small deltas (progress %, ticker, presence) | `setQueryData` patch — never invalidate per message |
| Entity created/updated/deleted in a visible list | Patch the list cache, then background invalidate (`refetchType: "none"`) |
| Aggregates touched by many writers (dashboard KPIs) | Debounced invalidate, 500ms–2s window |
| Rare event / unknown payload shape | Plain invalidate |

A patched row must match what the server would return — honesty contract in [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md).

## Presence (sketch)

- Channel `presence.<room>`: server sends a full `state` roster snapshot on subscribe,
  then `join`/`leave` deltas. Liveness is server-derived — the client never times out peers.
- Roster lives in one Zustand slice (`src/lib/stores/presence.ts`); components read via
  selectors — no per-component rosters.

## Status UI

`status === "reconnecting" | "error"` → top status banner ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)) + badge; auto-dismiss on `open`.
Static "Connected" copy forbidden — status text always derives from `useRealtimeStatus()`.

## Configuration & errors

- `env.wsUrl` (`VITE_WS_URL`, typed in `src/lib/env.ts`) unset → `connect()` no-ops,
  status is `"disabled"`, all hooks inert.
- Envelope parse failure → `logger.warn` and drop the message — never crash the socket.

## Adding a channel

1. Backend exposes `publish(channel, event, payload)` for the channel.
2. Pick the patch-vs-invalidate row first, then consume via `useRealtime`/`useRealtimeInvalidate`.
3. Name it `domain.entity`; type the payload next to the consumer.

## Anti-patterns

- `new WebSocket(` anywhere outside `src/lib/ws/socket.ts`.
- `?token=` in a cookie-mode WS URL.
- Per-message `invalidateQueries` on a high-frequency channel.
- `setInterval` polling on a surface that already has a realtime channel.
- Subscribe inside `useEffect` with hand-written cleanup.

See also: [standards/data-fetching.md](standards/data-fetching.md) ·
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) ·
[standards/notification-and-feedback.md](standards/notification-and-feedback.md)
<!-- IF:auth.enabled -->· [standards/auth-and-security.md](standards/auth-and-security.md)<!-- /IF -->
