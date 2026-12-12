import { USER_AUTH_CACHE_TTL_MS } from "#constants/auth.js";

// AuthGuard's in-process memo of DB-side user state (security/auth.md §Auth cache memoization): one row per user,
// no credential in it. Password change, deactivation and the bootstrap script's password update invalidate it.
export interface UserAuthState { id: string; displayName: string; isActive: boolean; passwordChangedAt: Date | null }
const MAX_ENTRIES = 1_000;
const entries = new Map<string, { state: UserAuthState; until: number }>();

export function readUserAuthCache(userId: string): UserAuthState | undefined {
  const entry = entries.get(userId);
  if (!entry) return undefined;
  if (entry.until < Date.now()) { entries.delete(userId); return undefined; }
  return entry.state;
}

export function writeUserAuthCache(state: UserAuthState): void {
  if (entries.size >= MAX_ENTRIES && !entries.has(state.id)) entries.delete(entries.keys().next().value as string);
  entries.set(state.id, { state, until: Date.now() + USER_AUTH_CACHE_TTL_MS });
}

export const invalidateUserAuthCache = (userId: string): void => { entries.delete(userId); };
