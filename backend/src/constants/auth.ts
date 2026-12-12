// Auth constants (security/account-flows.md §Lockout, security/auth.md §Refresh). TTLs and secrets live in #config/env.
export const LOCK_AFTER_FAILURES = 5;                 // wrong passwords per account …
export const LOCK_SECONDS = 900;                      // … in this window, counted from the first failure
export const REFRESH_RACE_WINDOW_MS = 120_000;        // a rotated-away token inside it is a race (REFRESH_TOKEN_STALE)
export const SESSION_TOUCH_INTERVAL_MS = 60_000;      // lastSeenAt / lastIp written at most this often per session
export const USER_AUTH_CACHE_TTL_MS = 60_000;         // AuthGuard's in-process user state cache
export const lockoutKey = (userId: string): string => `lockout:${userId}`;
