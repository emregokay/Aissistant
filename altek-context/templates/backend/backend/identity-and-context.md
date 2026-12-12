# Identity & request context

Every request carries a canonical `@Ctx()` object, built in the `onRequest` hook. Controllers, services, and loggers read from it — never from raw headers scattered across layers. The base contract is summarized in [backend/middlewares.md](backend/middlewares.md); this doc is the deep dive, including the anonymous device-identity pattern.

## Position in the pipeline

All three run in the `onRequest` hook of [backend/middlewares.md](backend/middlewares.md), before any guard:

- Context: assigns `requestId` (`x-request-id` adopted when well formed, or a new UUID), captures `ip` and `locale`, enters AsyncLocalStorage.
- `extractClient`: parses client identity from headers (rules below) into `ctx.client`.
- `ensureDeviceUser`: best-effort anonymous device identity (below).

## `RequestContext` additions

```ts
// #core/context
export interface GeoInfo {
  country?: string; region?: string; city?: string;
  ll?: [number, number]; accuracy?: number;
  source: "HEADER" | "IP" | "NONE";
}

export interface ClientInfo {
  platform?: "WEB" | "IOS" | "ANDROID" | "WEB_ADMIN";
  deviceIdHash?: string;              // SHA-256 of X-Device-Id; absent if not sent
  geo?: GeoInfo;
  userAgent?: string;
  sessionKey?: string;                // X-Session-Key — anonymous correlation
  appVersion?: string; osVersion?: string; model?: string; timezone?: string;
  browser?: { name: string; version: string } | null;
  os?: { name: string; version: string } | null;
}

// on the RequestContext of examples/core-modules/logger-and-time-async.md
export interface RequestContext {
  // … the core fields
  locale: string;
  client?: ClientInfo;
  deviceUser?: { id: bigint; publicId: string } | null;                  // shadow user
  userDevice?: { id: bigint; deviceIdHash: string; userId: bigint } | null;
}
```

HARD RULE: services never read the request — `ctx: RequestContext` is passed as the last argument to every service call ([backend/services.md](backend/services.md)).

`ClientInfo` extras beyond `platform`/`deviceIdHash`/`geo` are project-optional.

## Client extraction rules

- **IP:** honor `X-Forwarded-For` only per the deployed proxy topology (`trust proxy` set to the exact hop count, never `true`).
- **Caching:** UA parsing and IP-geo lookups run on every request — cache both in process-local LRU maps (short TTL, e.g. 10 min) to keep them off the hot path's CPU budget.
- **Platform:** read from the `X-App-Platform` header checked against the env allowlist — never UA sniffing.
<!-- IF:auth.enabled -->
  The same header drives auth transport selection ([security/auth.md](security/auth.md)).
<!-- /IF -->
  `WEB_ADMIN` requests may skip geo entirely.
- **Geo-spoof guard:** mobile clients may override IP-geo with explicit `X-Geo-*` headers; trust is gated behind an env flag, and the whole header block is ignored when its country contradicts the IP-resolved country.

## Anonymous device identity (shadow user)

A persistent shadow `User { kind: DEVICE }` row gives guest ↔ login continuity for mobile analytics/personalization:

- Device sends `X-Device-Id` → `UserDevice` row (unique `deviceIdHash`). First sight provisions the shadow user with a dedicated no-permission role.
- `UserDevice.deviceUserId` = permanent shadow user; `UserDevice.userId` = the **effective** user (shadow when logged out, human when logged in); link/unlink history lives in a join table.
- The step is best-effort: any failure sets `deviceUser = null` and never blocks the request. Early-exit no-ops: feature flag off, `WEB_ADMIN` platform, non-mobile platform, or no real device id (never derive one from IP+UA).
- Hot path is cached per `deviceIdHash` (TTL from env, e.g. 1 h); link/unlink mutations invalidate ([infrastructure/cache.md](infrastructure/cache.md)).

```ts
ensureDeviceUser({ client, ctx });                          // idempotent provisioning
linkDeviceToHuman({ tx, device, humanUser, loginMethod });  // inside the login withTx
unlinkDeviceFromHuman({ tx, device });                      // logout — userId reverts to shadow
mergeOnAuth({ userId, deviceIdHash, sessionKey });          // post-auth, idempotent + best-effort
```

**Merge-on-login:** after login/register/OAuth, `mergeOnAuth` backfills anonymous event rows to the human `userId`, merges shadow-user activity aggregates into the human's rows, and marks the anonymous profile merged so re-runs are no-ops.

HARD RULE: a `mergeOnAuth` failure must never block authentication — log it and continue.

Consumers resolve identity as `ctx.actor?.id ?? ctx.deviceUser?.id` — guest activity lands on the shadow user and survives the merge.

See also: [backend/middlewares.md](backend/middlewares.md), [backend/services.md](backend/services.md),
<!-- IF:auth.enabled -->
[security/auth.md](security/auth.md),
<!-- /IF -->
<!-- IF:modules.integrations -->
[integrations/README.md](integrations/README.md),
<!-- /IF -->
[logging/logger.md](logging/logger.md), [infrastructure/cache.md](infrastructure/cache.md)
