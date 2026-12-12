import { SetMetadata } from "@nestjs/common";

export const IDEMPOTENT = Symbol("app:idempotent");

export interface IdempotentOptions {
  scope?: string;                    // default: the handler's operationId, <Controller>_<method> (standards/openapi.md)
  ttlSeconds?: number;               // default 86 400 — one TTL covers IN_FLIGHT and DONE alike
  replay?: "full" | "reference";     // default "full" — see storable() below
}

export const Idempotent = (options: IdempotentOptions = {}) => SetMetadata(IDEMPOTENT, options);
