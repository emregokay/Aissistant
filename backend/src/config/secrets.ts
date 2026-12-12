import { createHash } from "node:crypto";
import { readFileSync, statSync } from "node:fs";
import { env } from "./env.js";

export type SecretFileKey = "AUDIT_CHAIN_KEY_FILE" | "KEK_FILE";
const cache = new Map<SecretFileKey, Buffer>();

/** Reads a key file ONCE per process. Refuses anything but a regular file, mode exactly 0400, owned by the process
 *  uid — in every environment, not only at the production boot check. The content never enters env, logs, config rows
 *  or error messages. Boot-time throws are plain Errors on purpose: there is no request to answer. */
export function readSecretFile(key: SecretFileKey): Buffer {
  const hit = cache.get(key);
  if (hit) return hit;
  const path = env[key];
  if (!path) throw new Error(`SECRET_FILE_UNSET: ${key}`);                 // unreachable after superRefine
  const st = statSync(path);
  if (!st.isFile()) throw new Error(`SECRET_FILE_NOT_REGULAR: ${key}`);
  if ((st.mode & 0o777) !== 0o400) throw new Error(`SECRET_FILE_MODE: ${key} must be 0400`);
  if (st.uid !== process.getuid?.()) throw new Error(`SECRET_FILE_OWNER: ${key} must be owned by the process user`);
  const content = readFileSync(path);
  if (content.length < 32) throw new Error(`SECRET_FILE_TOO_SHORT: ${key}`);
  cache.set(key, content);
  return content;
}

/** Stable id of a key (first 8 hex of its SHA-256) — the version tag of encrypted fields and the
 *  `key_id` of chained rows, so a rotation is attributable without exposing the key. */
export const secretKeyId = (key: SecretFileKey): string =>
  createHash("sha256").update(readSecretFile(key)).digest("hex").slice(0, 8);
