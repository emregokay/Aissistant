# Performance logging

Every service method wraps its logic in `timeAsync` so slow operations surface in logs
with a stable operation name — no ad-hoc `console.time`, no per-method stopwatch code.

## `timeAsync` contract

```ts
import { timeAsync } from "#core/logging/index.js";
import type { RequestContext } from "#core/context/request-context.js";

export const orderService = {
  async list(input: ListOrdersInput, ctx: RequestContext) {
    return timeAsync(
      "SERVICE:orders.list",                      // stable op name: LAYER:domain.method
      () => orderRepository.findMany(db, input),
      { page: input.page, limit: input.limit },   // small meta only — never payloads
      ctx,                                        // correlates requestId (+ traceId)
    );
  },
};
```

Signature: `timeAsync<T>(op: string, fn: () => Promise<T>, meta?: object, slowMs?: number): Promise<T>`.

## Threshold and environment behavior

- Default threshold: by the op's prefix, from `#core/logging/thresholds.js` (`HTTP`, `SERVICE`, `REPO`, `OUTBOX`, `EXT`). `slowMs` is a per-op override; a job passes half of its `timeoutSec`.
- **Every environment:** a breach logs `logger.warn("SLOW_OP", { op, durationMs, slowMs, ...meta })`.
- **Development:** every call also logs `OP_TIMED` at debug, so a regression shows before it breaches.
- **On error (all environments):** `logger.error("OP_FAILED", { op, durationMs, error })` **then rethrow**. The wrapper never swallows exceptions.
- Aggregate percentiles (p50/p95/p99 across instances) come from the `http_request_duration_seconds` histogram (`logging/observability.md`); `SLOW_OP` logs are the per-op drill-down, not the aggregation source.

## HTTP layer

- The request logger emits `HTTP_SLOW` warn for requests over `SLOW_REQUEST_MS` (default 800 ms) in every profile (`logging/logger.md`).
- Slow list endpoints: fix with `select` projections and indexes in the repository — never widen the threshold first.

## DB rules

- List queries select only needed columns; heavy joins stay inside repositories.
- Large backfills: batch in chunks via maintenance scripts (`operations/scripts.md`) — never one whole-table transaction.
- Tune the connection pool via env (`connection_limit`, `pool_timeout` on `DATABASE_URL`) — details in `database/indexing-and-performance.md`.

<!-- IF:modules.integrations -->
## External APIs

Apply a global RPM/RPS limiter plus cooldown-on-429 per provider, and keep sync concurrency env-tunable. Provider specifics live in `integrations/README.md`.
<!-- /IF -->

## New-feature checklist

1. Is every new service method wrapped in `timeAsync` with a `SERVICE:domain.method` name?
2. Does each list endpoint pair pagination with a supporting index?
3. Can prod p95 for the new op be read from `SLOW_OP` logs plus the route histogram?

See also: [logging/logger.md](logging/logger.md), [logging/observability.md](logging/observability.md),
[database/indexing-and-performance.md](database/indexing-and-performance.md).
