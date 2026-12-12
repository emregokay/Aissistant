# Engine bridge

> Template note (delete on generation): generate this doc when `backend.engine_bridge` is true.

This API fronts a separate engine process in another language, over gRPC.

Two processes, two languages, one contract file. The gaps that hurt were an engine restart leaving rows `RUNNING` with nothing running, and a raw RPC error text reaching clients.

## Calls

- One client module, called from services only. Controllers, consumers and jobs never reach the engine directly.
- Load the proto at runtime from the root `contracts/` with `{ keepCase: false, longs: String, enums: String, defaults: true }`. No copy of the proto and no generated client inside the package.
- One wrapper gives every call a 5 000 ms deadline and the request id as metadata. No call bypasses it.
- Money and quantities stay decimal strings across the call; they never become a JS number.

| Engine answer | HTTP |
|---|---|
| `accepted=false` | A return value, never an exception: 422 with the engine's code in `details` |
| `UNAVAILABLE`, `DEADLINE_EXCEEDED` | 503 `ENGINE_UNAVAILABLE` |
| Any other status | 500 with a fixed message, never the RPC text |

A deadline can expire after the engine acted. Mandatory writes derive the engine's key from the HTTP key ([standards/idempotency.md](standards/idempotency.md) §Forwarding to a system with its own key).

## Events

- Each event channel has one consumer: parse, call one service `apply*`. A parse or handler failure is logged and the message skipped.
- An order-sensitive channel runs on one promise chain.
- The row that mirrors an engine status follows [patterns/state-machines.md](patterns/state-machines.md) §A status another system owns.
- A must-deliver event (a fill) never rests on at-most-once Pub/Sub alone: a subscriber blip loses it, with no trade and no ledger row. Reconcile by a read RPC, or use a stream or Redis Streams ([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)).

## Restarts

On the engine's boot event, reconcile mirrored run state: running bots, open orders. A state the engine no longer holds must not read as running.

## Anti-patterns

- A second client or a direct `client[method]` call.
- An engine rejection thrown as a 500.
- A health check that says nothing about the engine while orders depend on it.

The shared contract itself is one root doc: `ai-context/contracts.md`, per the repo's router.

See also: [integrations/outbound-client.md](integrations/outbound-client.md) · [standards/error-handling.md](standards/error-handling.md)
