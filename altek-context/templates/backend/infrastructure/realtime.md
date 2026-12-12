# Realtime (WebSocket role)

Realtime events are served from a **dedicated `ws` role**, its own process; the `api` and the `worker`
never touch socket.io directly — they publish through a bus that bridges to the `ws` process.
<!-- IF:backend.multi_process -->
See [architecture/process-roles.md](architecture/process-roles.md).
<!-- /IF -->

## Server

- `attachSocketServer(httpServer, { corsOrigins })` on the WS process only; path
  `{{WS_PATH}}`, sane `pingInterval` / `maxHttpBufferSize`, transports `websocket` + `polling`.
<!-- IF:auth.enabled -->
- **Handshake:** no token → anonymous socket (public channels only); token → JWT verify +
  short-TTL user cache (no DB hit per connect). Web clients on cookie transport cannot set
  handshake headers — accept the httpOnly access cookie as fallback, same verification path
  ([security/auth.md](security/auth.md)). Load permissions **lazily** — only when the
  socket subscribes to a non-public channel, so N thousand anonymous clients cost zero
  permission queries.
<!-- /IF -->
- `wsHandshakeRateLimit` runs BEFORE JWT verify (`io.use`), per-IP
  ([security/rate-limit.md](security/rate-limit.md)).
- Per-socket abuse guards: sliding message window + max rooms per socket → disconnect on breach.
- **Scale-out:** 2+ WS instances require the Redis adapter (`WS_USE_REDIS_ADAPTER=1` +
  `REDIS_URL`) and sticky sessions at the proxy.
- Observability: periodic heartbeat summary log (clients / peak / connects / auth fails).

Client contract: `subscribe` / `unsubscribe` (with ack); server emits `hello` on connect
and `event` per room.

## Channel catalog + permission model

One module (`#infra/realtime/channels.ts`) declares every channel with its required
permission; undeclared channels are rejected at subscribe time.

| Kind | Example channels | Permission |
|---|---|---|
| Public | `feed.{{RESOURCES}}.latest`, `app.config.public` | `__PUBLIC__` (anonymous allowed) |
| Admin domain | `jobs.run(:jobKey)`, `logs.tail(:category)`, `system.health` | matching `SYSTEM_*` / `*_READ` permission |
| Per-entity dynamic | `{{DOMAIN_A}}.run(:runId)` | domain read permission |
| Self-scoped | `user.alerts:<userId>` | `__SELF_USER__` — only own userId suffix |

`permissionForChannel(name)` resolves the required key; dynamic channels match by prefix.

## Publisher API + delivery guarantee

Domain services never import socket.io or Redis — they call typed publishers
(`#infra/realtime/publishers.ts`), payload standard `{ type, channel, ts, ...data }`:

```ts
import { publishJobRun, publishDomainEvent } from "#infra/realtime/publishers";
publishJobRun({ jobKey, status, durationMs, summary });   // jobs.run + jobs.run:<jobKey>
publishDomainEvent({ kind: "{{RESOURCE}}.updated", id }); // hot-path safe — never throws
```

HARD RULE: must-deliver events originate from the outbox relay
([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)) —
the event row is written in the same transaction; the relay publishes after COMMIT.
Direct publisher calls from services are allowed only for ephemeral UI events.

| Event | Path |
|---|---|
| State change clients must not miss (`{{RESOURCE}}.updated`, payment settled) | Outbox → relay → publisher |
| Presence/typing indicator, live counter tick, progress ping | Direct publisher (fire-and-forget) |
| Cross-domain fan-out (realtime + email + cache invalidation) | One outbox event; consumers fan out |

Rule of thumb: if a dropped event leaves client state wrong until reload → outbox.

High-volume public feeds get a dedicated debounced publisher (delta-only payloads,
batch window env, e.g. 750 ms).

## Bus bridging from other roles

`realtimeBus.publish(channel, payload)`:

1. Stamp `_origin: { pid, bootId, seq }` (process identity) — the cross-process dedup key.
2. Emit on the local EventEmitter — on the WS process, a bridge forwards to
   `io.to("ch:" + channel).emit("event", payload)`.
3. Fire-and-forget publish to Redis Pub/Sub (`rt:<channel>`).

The `ws` process subscribes to Redis at boot, pulling events from every api and worker instance
into its local bus (dropping own loopback + duplicates via `_origin`). Events reach
clients as one stream regardless of producing role. If Redis is down: direct bus events
from other roles are lost — acceptable for ephemeral pings; must-deliver events survive
because the outbox relay retries with backoff until publish succeeds or the row dead-letters.

## A phone client

The kit's phone template speaks raw WebSocket: `{ "type": "subscribe", "channels": [...] }` from the client, `{ "type", "channel", "ts", "data" }` from the server. A generated client cannot talk to the socket.io tier above. The first phone client moves this tier to raw `ws` with that contract, in the same change as the client: no second protocol stays, and no project invents a third.

## Adding a new channel

1. Declare it in `channels.ts` (static or dynamic prefix) with its `perm`; add a name constant.
2. Write a `publishXxx()` helper in `publishers.ts` using the standard payload wrapper;
   decide outbox vs direct with the table above.
3. Subscribe from the client via the project hook (e.g. `useWsChannel("<name>")`).
   Public channels need explicit review — `__PUBLIC__` means anonymous reach.

See also: [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md),
<!-- IF:backend.multi_process -->
[architecture/process-roles.md](architecture/process-roles.md),
<!-- /IF -->
[security/rate-limit.md](security/rate-limit.md),
<!-- IF:auth.enabled -->
[security/auth.md](security/auth.md),
<!-- /IF -->
[infrastructure/cache.md](infrastructure/cache.md).
