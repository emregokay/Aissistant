# Security operations — perimeter, rotation, vulnerabilities, incidents

Application controls live in `security/*`. This doc is what the operators of an
environment do: harden the edge, rotate secrets, patch, test and respond. Every
environment follows the same runbook because it runs the same image.

## Perimeter

| Layer | Rule |
|---|---|
| Public surface | only 443 on the reverse proxy; API, worker, database, cache and object storage on the private network or localhost |
| Reverse proxy | TLS 1.2+, HSTS 1 year, HTTP→HTTPS redirect, body cap per route class (uploads vs others), edge rate limit as a backstop to the app tiers ([security/rate-limit.md](security/rate-limit.md)) |
| WAF | OWASP CRS in blocking mode for SQLi/XSS/RCE classes; paranoia level 1; every exception documented per rule id |
| Host | SSH key-only, firewall allowing 22/80/443 only, fail2ban in its default mode (`mode = aggressive` counts every connection closed before auth, so a monitor bans itself), unattended security upgrades, a Docker↔firewall guard, `.env` mode 600 |
| Containers | non-root user, read-only root FS, no shell in the runtime image, role from env, health checks |
| Untrusted processors | anything that opens user uploads (converters, OCR, previewers) runs on its own internal network with no egress, no capabilities, resource limits |
| Database | separate application, migration and read-only reporting roles; TLS when not on localhost; no superuser for the app ([database/data-access.md](database/data-access.md)) |

HARD RULE: no environment exposes the database, the cache or object storage to the
internet — not even "temporarily for a migration".

## Secret rotation calendar

| Secret | Rotate every | On incident | Method |
|---|---|---|---|
| Session signing secret | 180 days | immediately | dual-key window: verify old + new for 24 h, sign with new |
| Reauth / CSRF secrets | 180 days | immediately | same |
| API keys issued to consumers | 365 days, per key | revoke the key | new key issued, old revoked after the consumer switches |
| Database passwords (every role) | 180 days | immediately | rotate + rolling restart |
| Object storage credentials | 180 days | immediately | new credentials in `credential_ref`, old revoked |
| KEK (envelope encryption) | 12 months | immediately | new key version; DEKs re-wrapped by a job; payload keeps its key version |
| TLS certificate | automated (ACME) | revoke + reissue | ACME client |

HARD RULE: a rotation is a runbook entry with date, operator and verification in the
environment's ops log. "Rotated it last year probably" is not a state.

## Vulnerability management

| Source | Gate | SLA (critical / high / medium) |
|---|---|---|
| `npm audit` + an OSV scanner on every CI run | fails on critical | 48 h / 7 d / 30 d |
| Container image scan on every build | fails on critical | same |
| Base image refresh | monthly rebuild even without code changes | — |
| Node.js | Active LTS line; upgrade within 60 days of a security release | — |
| Database / cache / storage servers | minor versions within 30 days | — |
| Pinned third-party images | pinned by digest; an upgrade is a task that re-checks flags and config against the new image | — |

Exceptions require a written risk acceptance with an expiry date, reviewed monthly.

## Penetration testing

Before the first go-live, then annually and after any major auth or authorization change.
Scope: external (proxy, API, web app), authenticated per role template, and a targeted
review of authorization scope leakage, file download reachability and the admin surface.
Findings enter the tracker under the vulnerability SLA; a retest closes them.

## Signals that page someone

| Signal | Source | Action |
|---|---|---|
<!-- IF:modules.uploads -->
| Infected upload | file scanner | security channel; verdict logged, object deleted per [infrastructure/file-storage.md](infrastructure/file-storage.md) |
<!-- /IF -->
| Refresh-token or session reuse | auth (family revoked) | notify user + security admin; review sessions |
| Failed-login burst per IP or per user | `security_events` | temporary lock already applied; review for credential stuffing |
| Permission or role change outside working hours | `audit_logs` | security admin review next morning |
| Audit chain broken | chain-verify job | **P1 incident** |
<!-- IF:auth.admin_surface -->
| Audit append failing | `audit_append_failed_total` increase over 15 min | investigate the writer; the trail has a hole |
<!-- /IF -->
| Boot refused (missing secret, scanner not configured, manifest error) | process logs | deploy rolled back |

## Incident response

Severity: **P1** data exposure, chain broken, active intrusion · **P2** single account
compromise, infected file linked · **P3** policy violation without exposure.

First 30 minutes (P1/P2):

1. Open an incident record (id, time, reporter, what is known).
2. Contain: revoke affected sessions in bulk, disable involved API keys, block source IPs at
   the proxy, put the affected module into maintenance mode if needed.
3. Preserve: export `audit_logs`, `security_events` and sensitive-access logs for the window;
   never delete infected objects; snapshot the database.
<!-- IF:auth.admin_surface -->
   Sensitive-access logs: [security/audit-and-reauth.md](security/audit-and-reauth.md#sensitive-read-log--who-read-whose-data).
<!-- /IF -->
4. Rotate every secret marked "on incident: immediately".
5. Communicate: customer contact within 4 h; for personal-data breaches the controller notifies
   the authority within the legal deadline and affected persons as required — the ops team
   supplies the evidence pack.
6. Recover: patch, redeploy, verify chains and integrity checks, re-enable.
7. Post-mortem within 5 working days: timeline, root cause, the control that failed, actions
   with owners and dates.

## Backup and restore

Encrypted nightly backups plus WAL for point-in-time recovery; object storage versioning on;
copies outside the host ([operations/backups.md](operations/backups.md)). Quarterly restore
drill into an isolated target: migrations pass, chains verify, a sample of files opens. After
any restore: rotate session/reauth/CSRF secrets, invalidate caches, re-run the chain verify.

## Hardening checklist — at provisioning and every major release

- [ ] Only the proxy is public; private network verified with a port scan from outside.
- [ ] TLS, HSTS, WAF active; security headers verified ([security/http-security.md](security/http-security.md)).
- [ ] Database roles separated, grants asserted by a CI invariant test.
- [ ] `NODE_ENV=production`, real scanner, every secret reference present.
- [ ] MFA enforced for administrative roles; no shared accounts.
- [ ] Backup job green; last restore drill within 90 days.
- [ ] Secret rotation dates within the calendar.
- [ ] Monitoring signals routed to a channel someone reads.

## Anti-patterns

- Debugging in production with the migration role or a superuser.
- A shared "ops" account instead of per-person admins with MFA.
- Deleting evidence to "clean up" during an incident.
- Postponing a critical patch because "the customer is busy".
- A restore that was never rehearsed.

See also: [security/http-security.md](security/http-security.md) ·
[security/secrets-management.md](security/secrets-management.md) ·
[operations/docker.md](operations/docker.md) · [operations/ci-cd.md](operations/ci-cd.md) ·
[operations/health-and-shutdown.md](operations/health-and-shutdown.md) ·
[operations/backups.md](operations/backups.md)
