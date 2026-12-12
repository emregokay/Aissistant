import { createHmac, randomUUID, timingSafeEqual } from "node:crypto";
import { env } from "#config/env.js";
import { Errors } from "#core/errors/index.js";

interface Payload { v: "r1"; uid: string; scope: string | null; exp: number; jti: string }
const mac = (encoded: string) => createHmac("sha256", env.ADMIN_REAUTH_SECRET ?? "").update(encoded).digest();

export function issueReauthToken(userId: string, scope: string | null = null): { token: string; expiresAt: number } {
  const exp = Date.now() + env.ADMIN_REAUTH_TTL_MS;
  const encoded = Buffer.from(JSON.stringify({ v: "r1", uid: userId, scope, exp, jti: randomUUID() } satisfies Payload)).toString("base64url");
  return { token: `${encoded}.${mac(encoded).toString("base64url")}`, expiresAt: exp };
}

export function verifyReauthToken(token: string, userId: string, requiredScope?: string): void {
  const [encoded, signature] = token.split(".");
  const given = Buffer.from(signature ?? "", "base64url");
  const expected = mac(encoded ?? "");
  if (!encoded || given.length !== expected.length || !timingSafeEqual(given, expected)) throw Errors.forbidden("REAUTH_INVALID");
  const payload = JSON.parse(Buffer.from(encoded, "base64url").toString()) as Payload;
  if (payload.exp <= Date.now()) throw Errors.forbidden("REAUTH_EXPIRED");
  if (payload.uid !== userId) throw Errors.forbidden("REAUTH_USER_MISMATCH");
  if (requiredScope && payload.scope !== requiredScope) throw Errors.forbidden("REAUTH_SCOPE_MISMATCH");
}
