# Step-up — HIGH and CRITICAL

> Template note (delete on generation): generate this doc when `auth.step_up_levels` is true.

This doc serves a product that holds a second factor and has actions worth signing. It replaces the password re-entry and the stateless token of [security/audit-and-reauth.md](security/audit-and-reauth.md) §Step-up.

A bearer reauth token cannot be bound to one request, cannot be revoked, and cannot be re-verified by whatever later runs the job. Step-up
here is a level, read from the permission key's risk, and at the top level it signs the request itself.

| Level | Proof | Lives where | Window |
|---|---|---|---|
| HIGH | TOTP re-entry | `sessions.reauth_stamp_at` on the SESSION ROW: survives token rotation, never in a token | 5 minutes |
| CRITICAL | One WebAuthn assertion over the canonical envelope, plus `reason` ≥ 10 characters | Single-use challenge bound to the session | 5 minutes |

## Rules

- The level comes from the key's `riskLevel`. No per-handler decorator; a self-service route declares its level on its marker.
- CRITICAL signs an RFC 8785 canonical envelope `{ action, method, path, body, sessionId, nonce }`. Change one byte of the body and the signature fails.
- Challenge: single-use, session-bound, 5 minutes, `userVerification: required`; the counter must advance; non-backup-eligible (hardware) keys only.
  The upper tier registers two hardware keys.
- A password is never a proof where a second factor exists.
- Registering or revoking a factor is never weaker than what it unlocks.
- Service accounts never pass a step-up gate.

HARD RULE: guard order is `RateLimit → Auth → Csrf → Permission → StepUp`, listed in one constant, so a request with a bad session never reaches the
step-up verifier.

HARD RULE: a CRITICAL action's refusal to verify writes nothing, and its success writes the audit row in the same transaction as the action.

## Client contract

`403 STEP_UP_REQUIRED` carries the level. The one API client opens the matching dialog, retries the same request once with the proof and never
re-prompts in a loop; the frontend owner of this is `standards/auth-and-security.md`.

## Acceptance tests

| Case | Expected |
|---|---|
| Replayed assertion | Refused |
| Body changed by one byte after signing | Refused |
| Synced (backup-eligible) credential at CRITICAL | Refused |
| Counter regression | Refused |
| Expired challenge | Refused, new challenge issued |
| HIGH stamp older than 5 minutes | `STEP_UP_REQUIRED` |
| Session rotation inside the HIGH window | Stamp survives |
| Service account on a HIGH route | Refused |

## Anti-patterns

- `x-reauth-token` as a bearer proof for a CRITICAL action.
- A step-up decorator repeated per handler that disagrees with the catalog.
- The HIGH stamp inside the access token.
- A password fallback "for when the key is lost": recovery is its own audited flow.

See also: [security/rbac.md](security/rbac.md) · [security/audit-and-reauth.md](security/audit-and-reauth.md) · [security/auth.md](security/auth.md)
