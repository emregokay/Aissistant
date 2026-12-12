# Push notifications (Web Push)

> Template note (delete on generation): emitted only when `modules.push` is true — see
> this template's `MANIFEST.md`.

The channel that survives a closed tab. Code: `src/infra/push/` (provider adapters,
endpoint allow-list), `src/modules/notifications/push.*` (subscriptions, sender), the
browser worker `public/sw.js`, and the key generator `npm run push:keys`.

## 1. The payload is content-free

```json
{ "kind": "chat", "url": "/chat/0192f0aa-…", "tag": "chat:0192f0aa-…" }
```

HARD RULE: a push message carries a KIND, an in-app URL made of ids and a collapse tag —
never a sentence, a name or a value. The service worker writes the on-screen line from
`kind`.

Reasons, in order of weight: the notification renders on a locked screen for whoever is
near the device; the push service is a third party (its metadata is theirs even though the
body is encrypted); one rule for the inbox row, the realtime frame and the push keeps three
channels consistent. The collapse tag reaches the push service only as a 32-character hash
(`Topic` header).

## 2. Who gets one — four filters, in this order

| Filter | Why |
|---|---|
| Presence | a user with a live realtime connection already saw it; a banner for what you are reading teaches people to switch notifications off |
| `user_notification_preferences` (`channel = PUSH`, `enabled = false`) | the user said no to this event; security events cannot be switched off (`MANDATORY_EVENT_KEYS`) |
| Subscriptions of the remaining users | a browser that never agreed has no row |
| A live session on that device | a subscription outlives a sign-out; without this, a shared machine keeps buzzing for the previous user |

`pushToUsers` NEVER throws — its callers have already committed the row the push announces.
It returns unit counters (`sent`, `skippedNoDevice`, `skippedSignedOut`, `skippedNotConfigured`,
`failed`). An unconfigured provider answers `skipped`, not `failed`: nothing is written,
`failure_count` does not move, one `PUSH_PROVIDER_NOT_CONFIGURED` warning is logged.

## 3. Subscriptions — `push_subscriptions`

- One row per browser per user; uniqueness on `endpoint_hash` (sha256 of the endpoint — the
  raw endpoint is often over 500 characters) with a real `upsert`, so two concurrent `PUT`s
  of the same endpoint cannot race into a unique-violation 500.
- HARD RULE: the endpoint is a DESTINATION the worker will call, so it is validated as one —
  `https:` only, no userinfo, host on the allow-list (`googleapis.com`,
  `push.services.mozilla.com`, `notify.windows.com`, `push.apple.com` or a subdomain) extended
  by `PUSH_ALLOWED_HOSTS`. `z.string().url()` is not a boundary: it accepts loopback, cloud
  metadata and `file:` URLs and turns the worker into a blind internal scanner. Enforced in the
  schema AND in `sendOne` (rows written before the check answer `gone` and are pruned).
- The endpoint belongs to the BROWSER: `upsert` deletes every other user's row for that endpoint
  first.
- `device_id` links the session's device row ([security/session-and-device-tracking.md](security/session-and-device-tracking.md)).
- `failure_count` grows on transient failures and resets on success; `404`/`410` deletes the
  row at once; `PUSH_MAX_FAILURES` (default 8) consecutive failures delete it as well.
- At most `PUSH_MAX_SUBSCRIPTIONS_PER_USER` (default 10) devices; the eleventh drops the oldest.

| Route | What |
|---|---|
| `GET /notifications/push/config` | `{ enabled, provider, publicKey }`; `enabled: false` without keys |
| `GET /notifications/push/subscriptions` | the caller's devices — id, provider, user agent, dates; NEVER the endpoint (a capability URL) |
| `PUT /notifications/push/subscriptions` | stores or refreshes this browser's subscription; idempotent by nature |
| `POST /notifications/push/subscriptions/remove` | turns this browser off by endpoint; 204 even when already gone |
| `DELETE /notifications/push/subscriptions/:id` | removes another device from the list |

## 4. Providers

`PushProvider = { kind, configured, send(target, message) }` maps every answer onto
`sent` · `gone` (delete the row) · `retry` (transient) · `failed`.

| Provider | Config | Notes |
|---|---|---|
| `webpush` | `PUSH_VAPID_PUBLIC_KEY`, `PUSH_VAPID_PRIVATE_KEY`, `PUSH_VAPID_SUBJECT` | generate ONCE per installation with `npm run push:keys`; changing the pair silently orphans every subscription |
| `fcm` / `apns` | declared, `configured: false` until a mobile client exists | same `PUT` route with `provider` and the device token as `endpoint`; data-only message; `tag` hash = collapse key |

Knobs: `PUSH_TTL_SECONDS` (default 4 h hold for an offline device), `PUSH_TIMEOUT_MS`
(default 10 s socket timeout so a stalled push service cannot hold a worker).

## 5. The browser side

- Permission is requested from a REAL CLICK in profile settings, never on page load.
- The service worker renders the line from `kind` and opens or focuses `url` on click.
- Signing out unsubscribes (`POST …/remove`).
- A mount-time sync re-`PUT`s what the browser already holds, once per page load, and asks
  for nothing.

## Anti-patterns

- Text, names or amounts in the payload; the collapse tag sent in clear.
- `z.string().url()` as the only endpoint check; the endpoint returned in any response.
- Asking for permission on load; a subscription kept after sign-out.
- Treating an unconfigured provider as a delivery failure.

See also: [infrastructure/realtime.md](infrastructure/realtime.md) ·
[security/secrets-management.md](security/secrets-management.md) ·
[architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)
