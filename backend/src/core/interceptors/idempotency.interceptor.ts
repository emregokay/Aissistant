import { Injectable, type CallHandler, type ExecutionContext, type NestInterceptor } from "@nestjs/common";
import { HTTP_CODE_METADATA } from "@nestjs/common/constants.js";
import { Reflector } from "@nestjs/core";
import { createHash } from "node:crypto";
import type { FastifyReply, FastifyRequest } from "fastify";
import { catchError, from, map, mergeMap, of, throwError, type Observable } from "rxjs";
import { requireContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { logger } from "#core/logging/logger.js";
import { isRedisUp, redis } from "#infra/redis.js";
import { IDEMPOTENT, type IdempotentOptions } from "./decorators.js";

interface IdempotencyRecord {
  fingerprint: string;               // sha256(JSON { userId, method, path, sha256(rawBody) }) — path without query
  status: "IN_FLIGHT" | "DONE";
  statusCode?: number;
  response?: unknown;                // the envelope, or { data: { id } } in reference mode
}
type Claim =
  | { kind: "claimed"; storeKey: string; fingerprint: string }
  | { kind: "replay"; record: IdempotencyRecord };

const DEFAULT_TTL_SEC = 86_400;
const RETRY_AFTER_SEC = 1;
const KEY_FORMAT = /^[A-Za-z0-9._:-]{8,128}$/u;
const sha256 = (input: string | Buffer) => createHash("sha256").update(input).digest("hex");
// Redis lost mid-request answers like Redis down at the start: 503, never a 500, never another store.
const viaRedis = <T>(op: Promise<T>): Promise<T> => op.catch(() => { throw Errors.serviceUnavailable("redis"); });

@Injectable()
export class IdempotencyInterceptor implements NestInterceptor {
  constructor(private readonly reflector: Reflector) {}

  intercept(execution: ExecutionContext, next: CallHandler): Observable<unknown> {
    const options = this.reflector.getAllAndOverride<IdempotentOptions | undefined>(
      IDEMPOTENT, [execution.getHandler(), execution.getClass()]);
    if (!options) return next.handle();
    const http = execution.switchToHttp();
    const request = http.getRequest<FastifyRequest>();
    const reply = http.getResponse<FastifyReply>();
    const scope = options.scope ?? `${execution.getClass().name.replace(/Controller$/u, "")}_${execution.getHandler().name}`;
    const ttl = options.ttlSeconds ?? DEFAULT_TTL_SEC;
    // Nest sets the reply's status only after the interceptor chain: read the route's own code, or a 204 route stores 200.
    const declared = this.reflector.get<number | undefined>(HTTP_CODE_METADATA, execution.getHandler());
    const statusCode = declared ?? (request.method === "POST" ? 201 : 200);

    return from(this.claim(request, scope, ttl)).pipe(
      mergeMap((claim) => {
        if (claim.kind === "replay") {                            // the handler does NOT run
          void reply.status(claim.record.statusCode ?? 200).header("Idempotency-Replayed", "true");
          return of(claim.record.response);
        }
        return next.handle().pipe(
          mergeMap((body) => from(this.finish(claim, statusCode, body, options.replay ?? "full", ttl))
            .pipe(map(() => body))),
          // A throw is never replayed: the claim is deleted and the retry re-executes.
          catchError((error) => from(this.release(claim.storeKey)).pipe(mergeMap(() => throwError(() => error)))),
        );
      }),
    );
  }

  private async claim(request: FastifyRequest, scope: string, ttl: number): Promise<Claim> {
    const key = request.headers["idempotency-key"];
    // The client mints the key; the server never does (standards/idempotency.md § Client contract).
    if (typeof key !== "string" || !KEY_FORMAT.test(key)) throw Errors.idempotencyKeyRequired();
    const ctx = requireContext();
    if (!ctx.actor) throw Errors.unauthorized("TOKEN_MISSING");                // every idempotent route is authenticated
    if (!isRedisUp()) throw Errors.serviceUnavailable("redis"); // a duplicate write is worse than a delayed one

    const storeKey = `idem:${ctx.tenantId ?? "app"}:${ctx.actor.id}:${scope}:${key}`;
    const fingerprint = sha256(JSON.stringify({
      userId: ctx.actor.id, method: request.method, path: request.url.split("?", 1)[0],
      body: sha256(request.rawBody ?? Buffer.alloc(0)),
    }));
    const fresh: IdempotencyRecord = { fingerprint, status: "IN_FLIGHT" };
    if (await viaRedis(redis.set(storeKey, JSON.stringify(fresh), "EX", ttl, "NX"))) {
      return { kind: "claimed", storeKey, fingerprint };
    }
    const raw = await viaRedis(redis.get(storeKey));
    if (raw === null) throw Errors.idempotencyKeyInFlight(RETRY_AFTER_SEC);       // expired between SET and GET
    const existing = JSON.parse(raw) as IdempotencyRecord;
    if (existing.fingerprint !== fingerprint) throw Errors.idempotencyKeyPayloadMismatch();     // 422
    if (existing.status === "IN_FLIGHT") throw Errors.idempotencyKeyInFlight(RETRY_AFTER_SEC);  // 409 + Retry-After
    return { kind: "replay", record: existing };
  }

  private async finish(claim: { storeKey: string; fingerprint: string }, statusCode: number, body: unknown,
                       replay: "full" | "reference", ttl: number): Promise<void> {
    if (statusCode >= 400) return this.release(claim.storeKey);  // only a successful answer is stored
    const record: IdempotencyRecord = { fingerprint: claim.fingerprint, status: "DONE", statusCode,
      response: statusCode === 204 ? undefined : storable(body, replay) };   // a 204 replays with no body
    // XX: overwrite our own claim only. A failed write leaves IN_FLIGHT until the TTL — a 409, never a double run.
    await redis.set(claim.storeKey, JSON.stringify(record), "EX", ttl, "XX")
      .catch((error: unknown) => logger.error("IDEMPOTENCY_STORE_WRITE_FAILED", { op: "finish", error }));
  }

  private async release(storeKey: string): Promise<void> {
    await redis.del(storeKey)
      .catch((error: unknown) => logger.error("IDEMPOTENCY_STORE_WRITE_FAILED", { op: "release", error }));
  }
}

// "full" (the default) stores the envelope and replays it byte for byte. "reference" stores only the id and the client
// re-reads through its normal route, under today's permissions: for any answer carrying a person's words, a CONFIDENTIAL
// or RESTRICTED field, a reason text or a revealed value (standards/idempotency.md §Replay by reference).
function storable(body: unknown, replay: "full" | "reference"): unknown {
  if (replay === "full") return body;
  const id = (body as { data?: { id?: string } } | undefined)?.data?.id;
  return { data: id ? { id } : null };
}
