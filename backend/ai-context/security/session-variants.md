# Session variants

[auth.md](auth.md) describes JWT access plus refresh. Panels and mobile apps need different things, so two variants stand beside it.

## Server-side session (staff panels)

An opaque `__Host-` cookie, one row per session in `sessions`, grouped in families.

- Revocation is one row write and works on the next request.
- A HIGH step-up stamp lives on the row and survives rotation.
- `__Host-` requires `Secure`, `Path=/` and no `Domain`: the browser enforces what a review would miss.

## Mobile carrier

A mobile client gets a short access token, DPoP-bound, and every request reads the session row, because `exp` alone is not enough to honour a revocation.

## Refresh as a rotation of the family

| Presented token | Answer |
|---|---|
| Current | Rotate; same family |
| Rotated away, inside 120 s | A race: 401, nothing else |
| Rotated away, outside the window, by the bound key | Revoke the whole FAMILY, never the user's other sessions; `TOKEN_REUSE_DETECTED` |
| Revoked any other way | A stale client: plain 401 |

Check key binding BEFORE the verdict, so a foreign proof never reaches the window.

## Transport rules

- Transport is chosen by `X-App-Platform`. Both credentials on one request → 400.
- No code path issues a session to a person holding TOTP on the password alone.

## Which variant

| Product | Variant |
|---|---|
| Staff panel on one origin | Server-side session |
| Web and mobile on one API | Server-side session for web, DPoP carrier for mobile, one session model |
| Public consumer app with no sensitive staff actions | JWT per [auth.md](auth.md) |

A product whose platform layer is copied from a sibling follows that sibling.

Planlayıcı runs JWT (access + refresh) per [auth.md](auth.md): the only client is its own mobile app, carrying the tokens as a bearer; there is no staff panel and no web origin, so a server-side cookie session buys nothing here.

See also: [auth.md](auth.md) · [session-and-device-tracking.md](session-and-device-tracking.md)
