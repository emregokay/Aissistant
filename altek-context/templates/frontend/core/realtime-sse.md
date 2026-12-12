# Realtime over SSE

> Template note (delete on generation): generate this doc when `modules.realtime=sse`.

A frame is a ping, not the store. A missed frame must cost seconds of staleness, not a permanently wrong row; a laptop lid that closes must not leave a rail that quietly stopped.

HARD RULE: react to a frame by invalidating the query that OWNS the data. Never splice a payload into the cache.

## The reader

Read the stream with `fetch`, not `EventSource`: `EventSource` turns 401, 403, 400, 429-with-Retry-After and 502 into one status-less error and reconnects with a revoked cookie. Open the stream only in one client file; lint bans `new EventSource(` and a stream `fetch(` elsewhere.

## One stream

The server caps streams per person and evicts the oldest: six tabs that each opened one evicted each other forever. Pick one design and record it:

| Design | How |
|---|---|
| Leader relay | Tabs elect a leader (`navigator.locks`, a `BroadcastChannel` lease as fallback) that relays frames |
| Per tab with takeover | Another tab of the same sign-in takes over; the older one says so and stays down until pressed |

Features subscribe; they never open.

## Reconnect

| Case | Behaviour |
|---|---|
| Dropped connection | The server's `retry` (3 s; 1 s after shutdown) doubling to a 30 s ceiling, ±20 % jitter, 8 attempts, then `stopped` with a manual reconnect |
| 429 | Waits its `Retry-After` |
| Two missed heartbeats | A watchdog marks it stale, then reopens 5 s later. The server heartbeat is a NAMED `ping` event: comment frames never reach script |
| `visibilitychange`, `focus`, `online` | Reopen at once |
| `expired`, `session.revoked` | CLOSE the stream FIRST, then re-read the session: it must never present a revoked cookie |
| Gate refuses the account | Standby, no retry: a driver account retried a 403 eight times per page |

## Resume

`Last-Event-ID` is sent on every reopen after a frame was seen. `resync` means "re-read what is on screen": invalidate active queries. A first connect is not a gap: a first-connect `resync` cancelled the opening queries and delayed first paint.

## Surface

A polite `role=status` region mounted EMPTY with the shell, speaking only after about 10 s degraded, and at once when stopped or taken over, with one "Reconnect" button. No "connected" copy: announcing a 2 s reconnect trains people to ignore it.

A surface polls only as a FALLBACK while its channel is not live. The event-name list carries the contract's names and nothing else: an invented name waits forever and fails silently. Log lines and typing indicators are the frames that ARE the data.

## Anti-patterns

- A stream opened in a feature.
- `queryClient.setQueryData` from a frame.
- A "Connecting…" toast on each blip.
- Retrying a 403.

See also: [standards/data-fetching.md](standards/data-fetching.md) · [standards/api-client.md](standards/api-client.md)
