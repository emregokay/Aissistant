# Core module — idempotency middleware

Full implementation of the `idempotent()` middleware. Semantics (IETF
`draft-ietf-httpapi-idempotency-key-header`), the outcome table and the
mandatory/opt-in route classes are normative in
[standards/idempotency.md](standards/idempotency.md) — this file is the code.
Position is fixed: after auth, before `validate()`.

## Prerequisite — raw-body capture

The fingerprint hashes the RAW body, before any parsing/transform concerns:

```ts
// src/app.ts — the same hook feeds webhook signature checks
app.use(express.json({
  limit: "1mb",
  verify: (req, _res, buf) => { (req as Request & { rawBody?: Buffer }).rawBody = buf; },
}));
```

## `src/middlewares/idempotency/idempotent.ts`

```ts
import { createHash } from "node:crypto";
import type { NextFunction, Request, Response } from "express";
import { AppError, Errors } from "#core/errors/index.js";
import { logger } from "#core/logging/index.js";
import { redis } from "#infra/redis.js";   // shared node-redis client (src/infra)

const TTL_SEC = 24 * 60 * 60;   // 24 h — one TTL covers BOTH states, so a crashed
                                // handler can wedge a key for at most 24 h
const RETRY_AFTER_SEC = 5;      // hint for in-flight retries

interface IdempotencyRecord {
  fingerprint: string;          // sha256(`${method}:${path}:${sha256(rawBody)}`)
  status: "in_flight" | "done";
  statusCode?: number;
  response?: unknown;           // the exact envelope sent the first time
}

const sha256 = (input: string | Buffer): string =>
  createHash("sha256").update(input).digest("hex");

function fingerprintOf(req: Request): string {
  const raw = (req as Request & { rawBody?: Buffer }).rawBody ?? Buffer.alloc(0);
  return sha256(`${req.method}:${req.baseUrl}${req.path}:${sha256(raw)}`);
}

export function idempotent(opts: { required?: boolean } = {}) {
  return async (req: Request, res: Response, next: NextFunction): Promise<void> => {
    const key = req.get("Idempotency-Key");
    if (!key) {
      // HARD RULE: the server never generates the key — it could not survive the
      // network failure it exists to protect against.
      if (opts.required) throw new AppError(400, "IDEMPOTENCY_KEY_REQUIRED", "Idempotency-Key header is required on this route");
      return next();   // opt-in route without a key → plain execution
    }
    if (key.length > 255) throw Errors.badRequest("Idempotency-Key too long");

    // Scope: userId when authenticated, client IP otherwise — one user's key can
    // never replay another user's response.
    const scope = req.context.user?.id ?? req.context.ip;
    const storeKey = `idem:${scope}:${key}`;
    const fingerprint = fingerprintOf(req);

    // Atomic claim — SET NX is the single-flight gate. Redis errors propagate
    // (fail closed): at-most-once beats availability on the routes that need this.
    const claim: IdempotencyRecord = { fingerprint, status: "in_flight" };
    const claimed = await redis.set(storeKey, JSON.stringify(claim), { EX: TTL_SEC, NX: true });

    if (claimed === null) {   // key already exists → mismatch, in-flight, or replay
      const raw = await redis.get(storeKey);
      if (raw === null) return next();   // claim expired between SET and GET — execute fresh
      const record = JSON.parse(raw) as IdempotencyRecord;
      if (record.fingerprint !== fingerprint) {
        throw Errors.unprocessable("IDEMPOTENCY_KEY_PAYLOAD_MISMATCH");   // 422: key reused across operations
      }
      if (record.status === "in_flight") {
        res.set("Retry-After", String(RETRY_AFTER_SEC));
        throw Errors.conflict("IDEMPOTENCY_KEY_IN_FLIGHT");   // 409: never run the handler concurrently
      }
      res.set("Idempotency-Replayed", "true");   // replay IS the success, not an error
      res.status(record.statusCode ?? 200).json(record.response);
      return;
    }

    // First execution: capture the exact serialized envelope via a res.json wrap.
    const originalJson = res.json.bind(res);
    let captured: unknown;
    res.json = (body: unknown) => { captured = body; return originalJson(body); };

    res.on("finish", () => {
      void (async () => {
        try {
          if (res.statusCode >= 400) {
            // HARD RULE: only a successful answer is stored; a thrown error of any status
            // (a refusal included) releases the claim so the retry re-executes.
            await redis.del(storeKey);
          } else {
            const done: IdempotencyRecord = { fingerprint, status: "done", statusCode: res.statusCode, response: captured };
            await redis.set(storeKey, JSON.stringify(done), { EX: TTL_SEC, XX: true });
          }
        } catch (err) {
          logger.error("IDEMPOTENCY_STORE_WRITE_FAILED", { storeKey, err });
        }
      })();
    });

    next();
  };
}
```

## Usage

```ts
// standards/idempotency.md decides which routes get it; chain order is canonical.
router.post("/orders", strictRateLimit, requiredAuth, idempotent({ required: true }),
  validate(createOrderSchema), orderController.create);
```

A refusal is never stored: a 4xx releases the claim like a 5xx, and a corrected resubmit
with the same key runs fresh. Error codes are typed in
[examples/core-modules/errors-and-response.md](examples/core-modules/errors-and-response.md).

See also: [standards/idempotency.md](standards/idempotency.md),
[backend/middlewares.md](backend/middlewares.md),
[standards/error-handling.md](standards/error-handling.md),
[examples/core-modules/errors-and-response.md](examples/core-modules/errors-and-response.md)
