# Realtime over SSE

> Template note (delete on generation): emitted as `infrastructure/realtime.md` when `modules.realtime=sse`.

A panel that only needs "something changed" needs no socket server and no per-socket permission model. Two products built this shape independently.

A frame is a ping, not the store. The client refetches through the normal routes, which check permission, and never writes frame data into state.

## Transport

One `GET /events/stream` per session, held by a leader tab. Same-origin cookie auth. No WebSocket package.

## Frames

HARD RULE: a frame carries ids, enum tokens, timestamps and counts, never a name, a body or a value. A catalog (`REALTIME_EVENT_FIELDS`) lists each event and its fields; an uncatalogued type is never published and an uncatalogued field is dropped and logged once.

`MAX_EVENT_BYTES` 16384 is the last guard.

| Control event | Meaning |
|---|---|
| `ready` | Stream open; carries `heartbeatSeconds` |
| `ping` | Every 25 s |
| `resync` | State may have been missed: refetch |
| `overflow` | This client fell behind: refetch |
| `expired`, `session.revoked` | Close the stream |
| `shutdown` | Server is going down, reconnect with backoff |

## Delivery

- `Last-Event-ID` answers `resync`: no replay log, so a missed frame costs one refetch. (A replay window from a Redis Stream is the alternative when refetching is expensive; record the choice here.)
- Must-deliver channels are fed only by outbox handlers after commit. Ephemeral frames publish directly and may be lost.
- Redis down: streams stay open on pings, `resync` after recovery.

## Limits

| Limit | Value |
|---|---|
| Streams per user | 3, plus a connect budget |
| Heartbeat tick | Re-reads all sessions in one query and ends revoked or expired streams within ≤ 25 s |
| Slow client | A socket with `writableLength` > 256 KiB is destroyed |

The client closes its stream itself after `session.revoked`, or it replays a dead cookie forever.

## Test

A stream opened, the session revoked: closed within one tick. A type outside the catalog: nothing leaves. Redis stopped: no 500, `resync` after recovery.

## Anti-patterns

- A person's name in a frame.
- The client patching its cache from a frame.
- Permission checks per frame instead of on the refetch.
- `Access-Control-Allow-Origin: *` on the stream.

See also: [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) · [infrastructure/cache.md](infrastructure/cache.md)
