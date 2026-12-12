# Account flows

Password reset, email verification, lockout, and email change. The session/token model
they sit on is [security/auth.md](security/auth.md).
<!-- IF:auth.admin_surface -->
Admin step-up reauth tokens are [security/audit-and-reauth.md](security/audit-and-reauth.md).
<!-- /IF -->

## Shared one-time-token pattern

Every emailed link uses the same token discipline:

```ts
import { randomBytes, createHash } from "node:crypto";

const raw = randomBytes(32).toString("base64url");            // 256-bit, URL-safe
const tokenHash = createHash("sha256").update(raw).digest("hex");
// persist { tokenHash, type, userId, expiresAt, usedAt: null } — raw exists only in the email
```

- Single-use: consume (`usedAt = now`) inside `withTx` with the state change it authorizes.
- Issuing a new token of a type invalidates the user's outstanding tokens of that type.
- A token is bound to its flow: every verify function takes the expected flow as a required parameter and looks the row up by
  (token, flow). A row of another flow answers the same invalid code as a wrong one and stays unconsumed. Test: for each pair of
  flows, a valid token of flow A at flow B's route returns the invalid code. A reset challenge posted to a sign-in route once
  opened a full session, with no password change and no alert.
- The emailed link opens a frontend page; the frontend POSTs the token in the BODY to
  the consume endpoint. Emails are dispatched async.
<!-- IF:modules.jobs -->
  See [jobs/background-jobs.md](jobs/background-jobs.md).
<!-- /IF -->

HARD RULE: raw tokens are never stored, never logged, and never accepted via query
string on an API endpoint (URLs land in proxy and access logs).

HARD RULE: the outbox handler that sends the mail mints the token, and the token leaves only in that mail. A payload holds the user's id: an outbox row outlives the link, an operator's list reads it, and a dead letter keeps it until someone resolves it.

```ts
// The handler, inside the dispatcher's transaction ([architecture/domain-events-and-outbox.md]). A failed send rolls the row back and a retry mints another.
const raw = randomBytes(32).toString("base64url");
await this.tokens.replaceOutstanding(tx, { userId, type: "password_reset", tokenHash: sha256(raw), expiresAt });
await mail.send({ to: user.email, ...resetMail(raw, user.locale) });   // the external call is last
```

| Type | TTL | Rate limit (tier per [security/rate-limit.md](security/rate-limit.md)) | On successful consume |
|---|---|---|---|
| `password_reset` | 30 min | `@RateLimit("password-reset")`: 5 per hour; one mail per address in 15 min | set password → revoke ALL sessions + `invalidateUserAuthCache` |
| `email_verify` | 24 h | resend: 1/min + 5/h per account | set `emailVerifiedAt` |
| `email_change` | 30 min | 3/h per account | swap email → revoke other sessions + notify old address |

## Password reset

1. `POST {{API_BASE}}{{API_VERSION_PREFIX}}/auth/password/forgot` — uniform
   `success({ message: "If that account exists, an email was sent." })` whether or
   not the email matches an account and whether or not a mail goes. A limit per IP does not protect
   the person who receives the mail, so one e-mail address gets one mail in 15 minutes, however many ask:

   ```ts
   const user = await this.repo.activeByEmail(this.prisma.db, email);
   if (!user) return;
   if ((await hitAttempt(`forgot:${user.id}`, RESET_MAIL_COOLDOWN_SECONDS)) > 1) return;   // the same answer, no mail
   await this.outbox.enqueue("user.password_reset_requested", { userId: user.id }, this.prisma.db);   // no token
   ```
2. `POST {{API_BASE}}{{API_VERSION_PREFIX}}/auth/password/reset` `{ token, newPassword }` —
   verify hash + TTL + unused, then in one `withTx`: consume token, store the new
   argon2id hash via `#core/hash`, revoke all sessions, bump `passwordChangedAt`.
   Then invalidate the auth cache and write a `PASSWORD_RESET_COMPLETED` audit event.
3. Send a "your password was changed" notification email after success.

Invalid, expired, and already-used tokens all return one code: 400 `RESET_TOKEN_INVALID`.
Distinct "expired" messaging is a frontend concern only after a valid-shape check.

## Email verification

Registration issues an `email_verify` token and sends the mail; the account is usable
immediately but capability-limited until verified:

| Capability | Unverified | Verified |
|---|---|---|
| Login, read own profile, logout | yes | yes |
| Password reset | yes | yes |
| Write operations (create {{RESOURCE}}, comment, purchase) | no — 403 `EMAIL_NOT_VERIFIED` | yes |
| Change email | no | yes |

Enforce with a `@RequireVerified()` marker, read by `AuthGuard`, on the gated routes —
never scattered `if` checks in services.

`POST .../auth/verify/resend`: throttled 1/min + 5/h per account; uniform success
response regardless of account/verification state.

## Account-enumeration prevention

Uniform behavior on every surface that takes an email:

| Surface | Behavior |
|---|---|
| Register with taken email | Same success envelope as a fresh signup; the email sent says "you already have an account" |
| Login wrong email / wrong password | Identical 401 `INVALID_CREDENTIALS` — one code for both |
| Forgot password | Uniform success (above) |
| Resend verification | Uniform success (above) |

HARD RULE: login ALWAYS runs an argon2id verify — for unknown emails, against a
constant pre-computed dummy hash (`DUMMY_PASSWORD_HASH` module const). Skipping the
compare makes account existence measurable from response timing.

## Lockout

The counters are `#core/security/attempts` ([examples/core-modules/tokens-and-reauth.md](examples/core-modules/tokens-and-reauth.md)):

```ts
if ((await readAttempts(`lockout:${user.id}`)) >= LOCK_AFTER_FAILURES) throw Errors.forbidden("USER_LOCKED");
if (!(await verifyPassword(input.password, user.passwordHash))) {
  await hitAttempt(`lockout:${user.id}`, LOCK_SECONDS);
  throw Errors.unauthorized("INVALID_CREDENTIALS");
}
await clearAttempts(`lockout:${user.id}`);
```

- Failed login: a budget of 5 wrong passwords in 900 s (15 min), counted from the first failure. `LOCK_AFTER_FAILURES` and `LOCK_SECONDS` live in `src/constants/`.
- 5th failure locks the account: subsequent logins return 403 `USER_LOCKED`
  (`Errors.forbidden("USER_LOCKED")`) WITHOUT running the password compare.
- `USER_LOCKED` implicitly confirms the account exists — accepted trade-off, since the
  lock only arises after 5 failed probes and the user needs actionable guidance.
- Unlock: counter TTL expiry, or a completed password reset (reset deletes the key).
- Successful login deletes the counter.
- This is the per-ACCOUNT layer; the per-IP layer is `@RateLimit("login")` in
  [security/rate-limit.md](security/rate-limit.md) — both run, they cover different attackers.

## Email change

1. `POST .../auth/email/change` — step-up re-confirmation: the current password in the body,
   verified through `#core/hash` before anything else runs.
2. Verify-new: an `email_change` token is mailed to the NEW address; the account email
   does NOT change until it is consumed.
3. Notify-old: the OLD address is mailed immediately ("if this wasn't you, contact
   support") and a `EMAIL_CHANGE_REQUESTED` audit event is written.
4. On consume: swap the email in `withTx`, revoke all other sessions, invalidate the
   auth cache, audit `EMAIL_CHANGED`, confirm to both addresses.

If the new address already belongs to another account, do NOT return 409 — respond
with the uniform success envelope and disclose "already registered" only inside the
email sent to the new address (enumeration rule above applies here too).

## Phone verification

A code comes from a CSPRNG, is stored hashed with a 10-minute expiry, has an attempt cap and a resend cooldown, is never logged, and is sent to E.164 including the country code.

## Anti-patterns

- Storing or logging raw tokens; tokens accepted in query strings.
- A token in an outbox payload, or minted by the service that writes the row.
- Distinct `EMAIL_NOT_FOUND` / `WRONG_PASSWORD` codes anywhere.
- Skipping the hash compare for unknown emails (timing leak).
- Lockout counters in process memory as the store (resets on deploy, wrong under multi-instance); the map in `attempts.ts` stands in only while Redis is down.
- `INCR` and `EXPIRE` as two calls: a crash between them locks an account for ever.
- Switching the account email before the new address is verified.
- Blanket-revoking sessions on reset FAILURE paths (only success revokes).

See also: [security/auth.md](security/auth.md), [security/rate-limit.md](security/rate-limit.md),
<!-- IF:auth.admin_surface -->
[security/audit-and-reauth.md](security/audit-and-reauth.md),
<!-- /IF -->
<!-- IF:modules.jobs -->
[jobs/background-jobs.md](jobs/background-jobs.md),
<!-- /IF -->
[standards/error-handling.md](standards/error-handling.md).
