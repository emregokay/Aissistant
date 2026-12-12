// Logs, error `details`, audit before/after, SSE frames and notification bodies all
// pass through here. There is no second implementation anywhere in the repository.
export const LOG_LINE_MAX_BYTES = 8192;
const MASK = "[REDACTED]";
const MAX_DEPTH = 8;

// Key match, case-insensitive, by word: camelCase, snake_case and kebab-case keys are split; a word,
// or two adjacent words joined, must be listed. pendingToken, x-csrf-token, apiKey, recoveryCodes
// match; a count such as inputTokens does not. Catalog: security/secrets-management.md.
const SENSITIVE_WORDS = new Set([
  "password", "passwords", "passwd", "secret", "secrets", "token", "authorization", "cookie", "csrf",
  "assertion", "dpop", "otp", "apikey", "privatekey", "recoverycode", "recoverycodes",
]);
export function isSensitiveKey(key: string): boolean {
  const words = key.replace(/([a-z0-9])([A-Z])/gu, "$1 $2").toLowerCase().split(/[\s_.-]+/u);
  return words.some((w, i) => SENSITIVE_WORDS.has(w) || SENSITIVE_WORDS.has(w + (words[i + 1] ?? "")));
}

// Value patterns. Linear-time only: no nested unbounded quantifier, no backreference, the `u` flag —
// the benchmark times a 1 MiB adversarial line under 50 ms (logging/performance.md).
export const REDACT_PATTERNS: readonly RegExp[] = [
  /\b(?:__Host|__Secure)-[a-z]+=[^;\s]+/gu,                                           // auth cookie values
  /\bBearer\s+[A-Za-z0-9._~+/=-]{16,}/gu,                                             // bearer credentials
  /\bDPoP\s+[A-Za-z0-9._~+/=-]{16,}/giu,                                              // a DPoP-bound access token
  /\beyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/gu,                          // any compact JWS / JWT
  /\bpdk_[A-Za-z0-9_-]{32,}/gu,                                                      // the development API key (DEV_API_KEY)
  /\bglpat-[A-Za-z0-9_-]{20,}/gu,                                                     // GitLab tokens; add one row per key format you mint or hold
  /-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----/gu,     // PEM private keys
  /\b(?:postgres(?:ql)?|redis|amqp|mysql):\/\/[^\s"']+/giu,                           // connection strings
  /\b(?:password|passwd|secret|token|api[_-]?key)\s*[=:]\s*[^\s,;"']{4,}/giu,         // key=value in shell lines
  /\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/giu,                                     // e-mail addresses
  /\b(?:\d{1,3}\.){3}\d{1,3}\b/gu,                                                    // IPv4
  /\b(?:[0-9a-f]{1,4}:){7}[0-9a-f]{1,4}\b|\b(?:[0-9a-f]{1,4}:){1,6}:[0-9a-f]{0,4}/giu, // IPv6, full or with ::
];

/** Masks one string. Cap first, mask second: the 8 KiB cap bounds the regex cost. */
export function redactText(text: string): string {
  const bytes = Buffer.byteLength(text);
  let out = bytes > LOG_LINE_MAX_BYTES
    ? `${Buffer.from(text).subarray(0, LOG_LINE_MAX_BYTES).toString()}…[TRUNCATED]`
    : text;
  for (const pattern of REDACT_PATTERNS) out = out.replace(pattern, MASK);
  return out;
}

/** Depth-capped, cycle-safe walk; every string goes through redactText. Never throws — a masker
 *  that throws is a masker that gets bypassed. */
export function redact(value: unknown, depth = 0, seen = new WeakSet<object>()): unknown {
  if (typeof value === "string") return redactText(value);
  if (typeof value === "bigint") return value.toString();                         // `seq` survives JSON
  if (typeof value === "function" || typeof value === "symbol") return "[UNSERIALIZABLE]";
  if (value === null || typeof value !== "object") return value;
  if (depth >= MAX_DEPTH) return "[DEPTH]";
  if (seen.has(value)) return "[Circular]";
  seen.add(value);
  if (value instanceof Date) return value;
  if (Buffer.isBuffer(value)) return `[Buffer ${value.length} bytes]`;           // bytes are never logged
  if (value instanceof Error) {                                                   // the stack repeats the message
    return { name: value.name, message: redactText(value.message), stack: value.stack && redactText(value.stack) };
  }
  if (Array.isArray(value)) return value.map((v) => redact(v, depth + 1, seen));
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(value)) out[k] = isSensitiveKey(k) ? MASK : redact(v, depth + 1, seen);
  return out;
}
