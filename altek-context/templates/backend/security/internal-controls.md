# Internal controls — preventing and detecting misuse from inside

> Template note (delete on generation): emitted only when `auth.admin_surface` is true —
> see this template's `MANIFEST.md`.

External attackers are handled by [security/auth.md](security/auth.md),
[security/http-security.md](security/http-security.md) and
[operations/security-operations.md](operations/security-operations.md). This doc is about
the person who already has a badge: the operator who "adjusts" a shortage, the manager who
approves their own request, the admin who quietly reads a colleague's record. Controls run
in the background; the user sees a reason field and, sometimes, a second approver.

## Threats this doc addresses

| Threat | Typical pattern | Primary control |
|---|---|---|
| Value hidden as a correction | negative adjustment after hours, vague reason | four-eyes threshold, reason codes, anomaly report |
| Phantom record | a receipt, invoice or completion posted for something that never happened | linkage to evidence (attachment, counterpart record) |
| Self-approval | requester and approver are the same or collude | separation of duties, approver rotation |
| Privilege creep | roles accumulate, nobody reviews | periodic access review, stale-assignment flag |
| Data snooping | reading records without a business need | [sensitive access log](security/audit-and-reauth.md#sensitive-read-log--who-read-whose-data), purpose field, off-hours report |

## Separation of duties — enforced in services

Each rule returns 422 `SEPARATION_OF_DUTIES` (403 where the existence of the record must
stay hidden). Extend this table per domain; the rows below are the platform floor.

| Rule | Where checked |
|---|---|
| The creator of a record cannot approve it | approval service |
| Nobody decides a request about themselves | the domain service, before the state transition |
| Nobody grants themselves a permission | role assignment service |
| Holding the right to assign roles does not imply reading the data those roles unlock | permission catalog ([security/rbac.md](security/rbac.md)) — no implied grants |
| A high-value correction needs a second person who is not the creator | four-eyes threshold below |

## Four-eyes thresholds

| Action | Threshold config key | Second approver |
|---|---|---|
| Value correction above a limit | `<module>.<action>.four_eyes_amount` | the module's manager role, never the creator |
| Reversal of a posted record | always | manager + step-up reauth |
| Critical role assignment | always | a second security admin when one exists |
| Reopening a closed period or record | always | reauth + reason; executive notified |

HARD RULE: no endpoint writes an append-only ledger row directly. Every ledger row is the
result of a posted record or an approved system job, and every one of those is audited.

## Mandatory reason codes

Reasons are a lookup (`<module>.<action>_reason`) plus free text of at least 10
characters. Required on: corrections, reversals, backdated posts, balance adjustments,
unlinking evidence, reopening, cancellation, exception closure. A reason shorter than the
minimum is rejected with `REASON_TOO_SHORT`.

## Anomaly reports — weekly read models

| Report key | Signal |
|---|---|
| `controls.corrections-by-user` | corrections per user vs their 12-week median; negative corrections on top-value items |
| `controls.self-chain` | records where the same user created, posted and confirmed |
| `controls.off-hours` | postings, approvals and sensitive reads outside the working calendar |
| `controls.reversal-frequency` | users or records with reversals above the median |
| `controls.sensitive-reads` | [sensitive access rows](security/audit-and-reauth.md#sensitive-read-log--who-read-whose-data) per user vs their role's median |
| `controls.permission-changes` | role assignments granted and revoked, by whom |
| `controls.stale-assignments` | role assignments unused for 90 days |

A row that crosses its threshold becomes a finding with an owner; findings are readable by
the roles that own them, never broadcast. Thresholds are config, tuned per installation,
never hard-coded.

## Access reviews

A quarterly job builds, per manager, the list of their reports' roles and scopes; each
manager acknowledges or requests removal within 14 days. Unacknowledged reviews escalate to
the security admin; assignments unused for 90 days are proposed for revocation.

## Keeping it simple for users

- Controls never add screens for ordinary users: a reason field, sometimes a second approver.
- Findings are questions for the process owner, not accusations.
- Every threshold has a default; a new installation works before anyone tunes it.

## Anti-patterns

- A "super user" who can both correct and approve.
- Reversals without reauth; corrections without a reason lookup.
- Fixing a balance by editing the projection table instead of posting a record.
- Hiding the anomaly reports because "they make people nervous".

See also: [security/rbac.md](security/rbac.md) ·
[security/audit-and-reauth.md](security/audit-and-reauth.md) ·
[security/session-and-device-tracking.md](security/session-and-device-tracking.md)
<!-- IF:modules.jobs -->
· [jobs/background-jobs.md](jobs/background-jobs.md)
<!-- /IF -->
