import { createHmac, randomBytes, timingSafeEqual } from "node:crypto";
import { env } from "#config/env.js";

export function issueCsrfToken(sessionId: string): string {
  const random = randomBytes(16).toString("base64url");
  const mac = createHmac("sha256", env.CSRF_SECRET ?? "")
    .update(`${sessionId}!${random}`).digest("base64url");
  return `${mac}.${random}`;                      // hmac.random
}

export function verifyCsrfToken(token: string, sessionId: string): boolean {
  const [mac, random] = token.split(".");
  if (!mac || !random) return false;
  const expected = createHmac("sha256", env.CSRF_SECRET ?? "")
    .update(`${sessionId}!${random}`).digest();
  const given = Buffer.from(mac, "base64url");
  return given.length === expected.length && timingSafeEqual(given, expected);
}
