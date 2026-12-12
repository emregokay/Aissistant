import { Prisma } from "#generated/prisma/client.js";
import { getContext } from "#core/context/request-context.js";
import { logger } from "#core/logging/logger.js";
import { SLOW_QUERY_MS } from "#core/logging/thresholds.js";

const N_PLUS_ONE_THRESHOLD = 15;                     // database/indexing-and-performance.md
const counts = new WeakMap<object, number>();        // keyed by the request's context: it dies with the request

export const queryLoggingExtension = Prisma.defineExtension({
  name: "queryLogging",
  query: {
    async $allOperations({ model, operation, args, query }) {   // raw SQL too: `$allModels` would miss it
      const ctx = getContext();
      if (ctx) {
        const count = (counts.get(ctx) ?? 0) + 1;
        counts.set(ctx, count);
        if (count === N_PLUS_ONE_THRESHOLD + 1) logger.warn("N_PLUS_ONE_SUSPECT", { count, requestId: ctx.requestId });
      }
      const startedAt = performance.now();
      try {
        return await query(args);
      } finally {
        const durationMs = Math.round(performance.now() - startedAt);
        // NEVER args: they carry personal data. Model, operation and duration only.
        if (durationMs >= SLOW_QUERY_MS) logger.warn("SLOW_QUERY", { model, operation, durationMs });
      }
    },
  },
});
