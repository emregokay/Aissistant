# Session, device and network tracking

Every authenticated action answers three questions: **who**, **from which device**, **from
where**. Sessions carry it, security events carry it, audit rows carry it. Authentication
mechanics stay in [auth.md](auth.md); this doc is the normative home of
the client signal — how it is collected, stored, kept lawful and used to detect misuse.

This project today: `ctx.client` carries `platform` and `appVersion` (`X-App-Platform`,
`X-App-Version`) beside `ip` and `userAgent`; `Session` rows store them with `created*`,
`last_ip`, `last_seen_at` (60 s touch) and `revoke_reason`; `SecurityEvent` rows record
`LOGIN_SUCCESS`, `LOGIN_FAILED`, `LOGOUT`, `LOCKOUT`, `TOKEN_REUSE_DETECTED` and
`ACCESS_DENIED` (a guard refusal of a write). Not built yet: `user_devices`, the device
fingerprint, GeoIP, the detections, the retention job and the session-list endpoints.

## Signal collected once per request

The `onRequest` hook builds `ctx.client` once; nothing downstream reads raw
headers again.

| Field | Source | Notes |
|---|---|---|
| `ip` | leftmost untrusted hop of `X-Forwarded-For`, else the socket address | hop count from `TRUSTED_PROXY_HOPS`; never the raw header |
| `userAgent` | `User-Agent`, truncated to 512 chars | stored verbatim for forensics |
| `platform` | `X-App-Platform` | also selects the auth transport ([auth.md](auth.md)) |
| `appVersion` | `X-App-Version` | client build, for support; the forced-upgrade gate is `standards/external-clients.md` when a phone app consumes the API |
| `deviceType` / `os` / `browser` (+ versions) | parsed from the User-Agent | best-effort; unknown stays `null`, never guessed |
| `deviceFingerprint` | `sha256(X-Device-Id ‖ platform ‖ os ‖ browser ‖ DEVICE_FINGERPRINT_PEPPER)` | what is stored and matched; the raw id is never stored |
| `country` / `city` / `asn` | local GeoIP lookup of `ip` | coarse only, cached 24 h |
| `timezone` | `X-Client-Timezone` (IANA name) | display and travel sanity checks |

HARD RULE: `X-Device-Id` is a hint, not an identity. It never grants access on its own; the
session and its permissions decide. A changed device id on a valid session raises a
`DEVICE_CHANGED` security event — it does not authenticate anyone.
HARD RULE: the client IP is derived once, in one helper, honouring `TRUSTED_PROXY_HOPS`.
Reading `X-Forwarded-For` anywhere else is a spoofing hole and a greppable defect.

## `user_devices` — a device across sessions

| Column | Notes |
|---|---|
| `id`, `user_id` | uuid v7, FK |
| `fingerprint` | unique per user; the hash above |
| `display_name` | user-editable, defaults to `"{browser} · {os}"` |
| `device_type`, `os`, `os_version`, `browser`, `browser_version`, `platform`, `app_version` | last observed |
| `first_seen_at`, `last_seen_at`, `last_ip`, `last_country`, `last_city` | rolling |
| `trusted_at`, `trusted_by_user_id` | set when the user confirms a new-device notification |
| `blocked_at`, `blocked_reason`, `blocked_by_user_id` | a blocked device cannot open a session |

A first sighting creates the row, notifies the user and marks the session `is_new_device`.
Blocking a device revokes its live sessions.

## Session rows — network and device columns

Beyond the auth columns, every session stores `device_id`, `platform`, `app_version`,
`created_ip/country/city/user_agent`, `last_ip/country/city`, `last_seen_at`,
`last_activity_route`, `is_new_device`, `mfa_satisfied`, `revoked_at` and `revoke_reason`
(`LOGOUT`, `ROTATION`, `PASSWORD_CHANGED`, `ADMIN_REVOKED`, `DEVICE_BLOCKED`, `REUSE_DETECTED`,
`EXPIRED`, `IMPOSSIBLE_TRAVEL`).

`last_*` fields update at most once every 60 s per session (`SESSION_TOUCH_INTERVAL_MS`) so a
busy client does not write on every request.

## Security events

`security_events` carries the full client block plus `event_type` (enum in the schema is
the source): `LOGIN_SUCCESS`, `LOGIN_FAILED`, `LOGOUT`, `LOCKOUT`, `REAUTH_SUCCESS`,
`REAUTH_FAILED`, `MFA_ENROLLED`, `MFA_FAILED`, `MFA_DISABLED`, `PASSWORD_CHANGED`,
`PASSWORD_RESET_REQUESTED`, `TOKEN_REUSE_DETECTED`, `NEW_DEVICE`, `DEVICE_CHANGED`,
`DEVICE_BLOCKED`, `IMPOSSIBLE_TRAVEL`, `CONCURRENT_SESSION_LIMIT`, `API_KEY_USED_FROM_NEW_IP`.
Audit rows copy `device_id`, `country` and `city` from `ctx.client`.

HARD RULE: a failed login writes a `security_events` row with the client block even though
no session exists — that is precisely the row an investigation needs. The account's own
credential routes (password change, reauth, MFA) record here with `result` `FAILURE` or
`BLOCKED`, never only on success.

## Detections — worker, cheap by design

| Detection | Rule | Reaction |
|---|---|---|
| New device | first `fingerprint` for this user | notify user, mark session, no block |
| Impossible travel | distance between two successful logins ÷ elapsed time > `security.max_travel_kmh` (default 900) | security event, notify user, require step-up on the newer session |
| Concurrent session limit | active sessions > `security.max_sessions_per_user` (default 10) | revoke the oldest, security event |
| Login burst | `security.failed_login_burst` failures per IP in 10 min | rate-limit tier already applied; row for the security admin |
| API key from a new IP | outside its `allowed_cidrs` | reject when the list is set, otherwise notify |

Detections never lock an account on their own — locking belongs to
[account-flows.md](account-flows.md); detections notify, mark and escalate.

## GeoIP and precise location

- Offline database mounted read-only and refreshed monthly by a job; resolution is country
  and city only; a lookup failure leaves the fields `null` and never fails the request.
- HARD RULE: no third-party geolocation API is called at request time — it would leak every
  user's IP to a vendor.
- HARD RULE: precise coordinates are never attached to a session, a login, an audit row or a
  page view. They are stored only on the record of a flow that needs proof of presence, the
  user is told at that moment, and the field is nullable — a refused OS permission produces a
  record without coordinates, never a blocked action.

## Retention

| Data | Kept | Then |
|---|---|---|
| Active session rows | while alive | revoked rows kept 90 days, then deleted |
| `user_devices` | while a session or event references it | 400 days after `last_seen_at` |
| `security_events` | 2 years | anonymised: IP truncated (`/24`, `/48`), user agent dropped |
| Audit client block | with the audit row | IP truncated at the audit retention boundary |

Retention runs through the retention job
([../database/soft-delete-and-retention.md](../database/soft-delete-and-retention.md)).

## What the user sees

`GET /auth/sessions` returns the caller's own sessions (device name, type, browser, OS,
platform, city, country, first and last seen, current flag, new-device flag);
`DELETE /auth/sessions/:id` kills one; `POST /auth/devices/:id/block` blocks a device and
its sessions. Administrators see the same for any user behind a dedicated permission, and
every such read is logged.

HARD RULE: a user always sees their own sessions and devices without a special permission.
Transparency is the control that makes the tracking lawful and useful.

## Anti-patterns

- Trusting `X-Forwarded-For` without the hop count, or reading it outside the helper.
- Treating `X-Device-Id` as authentication; storing the raw device id.
- Calling a geolocation API per request; coordinates on sessions or audit rows.
- Writing `last_seen_at` on every request; locking an account from a heuristic.
- Hiding a user's own session list behind a permission.

See also: [auth.md](auth.md) · [account-flows.md](account-flows.md) ·

[../database/soft-delete-and-retention.md](../database/soft-delete-and-retention.md)
