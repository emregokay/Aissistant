import { createHash, timingSafeEqual } from "node:crypto";
import { env } from "#config/env.js";

// Development API key (security/auth.md §Development API key). env.ts refuses to boot with DEV_API_KEY in production,
// so outside development and test this answers false for every input. Both sides are hashed first: equal-length
// buffers for timingSafeEqual, and the compare time does not depend on where the strings differ or on their length.
const digest = (value: string): Buffer => createHash("sha256").update(value, "utf8").digest();
const expected = env.DEV_API_KEY === undefined ? undefined : digest(env.DEV_API_KEY);

export const devApiKeyEnabled = (): boolean => expected !== undefined;

export function devApiKeyMatches(presented: string): boolean {
  if (expected === undefined) return false;
  return timingSafeEqual(digest(presented), expected);
}
