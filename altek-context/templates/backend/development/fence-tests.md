# Fence tests

A large codebase stays honest only where a deliberate violation turns CI red. A fence is a test that reads the code or the live database and
refuses a class of mistake, instead of checking one feature. Ordinary tests prove a feature works; fences prove nobody bypassed the rules.

HARD RULE: each fence ships a violating fixture that must fail and a compliant twin that must pass, linted with the REAL config. A fence that cannot fail does not exist.

The self-check matters: a lint rule whose glob silently matches nothing and a fence that scans the wrong folder both stay green forever.

## Layout

```
tests/fences/
  <name>.fence.test.ts
  fixtures/<name>/violating.ts
  fixtures/<name>/compliant.ts
```

Every fence runs inside `npm run verify`, the same command CI runs. None has `allow_failure` or runs only on a schedule.

## Minimum set

| Fence | Refuses |
|---|---|
| `deep-import`, `kernel-import` | A module reaching into another module's internals; the kernel importing a feature |
| `lint-bans` | One violating and compliant pair per banned pattern, so a ban that stopped matching goes red |
| `tenant-column` | A model outside the global allow-list without non-null `tenantId`, an FK and a leading index; a repository call that does not state the tenant; raw SQL that does not bind it; two-tenant leak case |
| `superuser-connection` | A process connecting as a superuser or `BYPASSRLS` role |
| `invariants` | `UPDATE`, `DELETE`, `TRUNCATE` succeeding on an append-only table |
| `role-matrix` | Any change to who holds what: every role × every key, against a checked-in matrix |
| `seed-check` | A catalog key with no seeded row, or a seeded row with no catalog key |
| `endpoint-coverage` | A route with not exactly one of public, authenticated or permission marker, with no response schema, or a write under a dangerous key with no step-up. Boot fails too, and the fence proves it on the real entry: a violating route, a non-zero exit, nothing listening |
| `fail-closed-permission` | A guard allowing a route with no metadata |
| `token-redaction` | A raw token appearing in any log line, stored row, outbox payload, Redis key or error body through a credential's whole life |
| `pii-inventory` | A column marked `RESTRICTED` without an inventory entry, or the reverse |
| `contract` | A committed OpenAPI spec that does not regenerate identically |
| `resilience` | Redis stopped → any 500 |
| `boot-smoke` | A process role that does not boot |
<!-- IF:integrations.gitlab or integrations.hetzner -->
| `provider-verbs` | A read-only provider client holding any verb but GET |
<!-- /IF -->
<!-- IF:integrations.healthchecks -->
| `dead-man` | A mandatory job key not registered, or the scheduler's wrapper not pinging for it ([integrations/healthchecks.md](integrations/healthchecks.md)) |
<!-- /IF -->
<!-- IF:modules.ops -->
| `forbidden-target` | A path reaching a host without asking `isForbiddenHost()` first; the constant and the `forbidden` column disagreeing |
| `no-command-surface` | `child_process` or an argv kind under the modules; a free-text command box in the panel's DOM |
<!-- /IF -->
| `ignored-source` | `git check-ignore` matching anything under `src/**`. An ignore rule for a runtime folder is root-anchored, never `**/name/*`: `**/storage/*` hid a source folder, and a clean checkout did not compile |
| `row-lock` | Two writers of one money or state row at once both acting on what they read: a callback twice, a press twice, a sweep beside a callback ([database/transactions.md](database/transactions.md) §Row locks) |

Pick what the project's modules need; the first set a project drops should come with a written reason.

## Race fences

A race has no fixture to lint: the violating twin of a `row-lock` fence is the same path with its lock statement taken out. Take it out, run the fence, watch it go red, put it back. Until then the fence proves nothing: it also passes on a pool of one connection, and on a window that never opened.

- Measured: with the lock out, three callbacks at once counted one payment three times and one cancel refunded twice.
- The writers go through the real app or the real service, on a pool with room for all of them, on separate transactions.
- The assertion names the money: rows written and amounts, never only the status codes.

## Wiring tests

Things that fail silently because nothing imports them. These read source, not behaviour:

- Every module is registered in the root module.
- Every permission key used is in the catalog.
- Job and consumer arrays are spread into their registries; a job or consumer file nothing imports is a failure.
- Every event-catalog row has a consumer; every consumed event has a notification template.
- The chain from the entry point to a screen or a worker is asserted link by link. A runtime hook defined, documented and never called left an app unable to reach any server under 3 600 green tests: each part was right, and the ends were not connected.
- Both sides of a contract compare their text: one consumer read `entityType` while the payload said `subjectType`, and every decision was silently dropped.

## Mandatory scenarios

A numbered table in this doc that may never be deleted, only extended. The scenarios survive refactors because they name outcomes:

| # | Scenario |
|---|---|
| 1 | Cross-user read answers 404 |
| 2 | Expired assignment loses access on the next request |
| 3 | Disabled module answers 404 |
| 4 | Duplicate submit replays, one row |
| 5 | Two approvers, one action |
| 6 | Double post, one ledger set |
| 7 | Projection drift raises an alarm |
| 8 | Outbox delivers once |

## Gates before a pull request

`verify` runs typecheck, lint, unit, integration, fences and the build in that order, never in parallel with another session's gate on a small machine. Each CI job exists locally under the same name.

## A green suite that lied

Rules below each cost one. They sit in [development/testing.md](development/testing.md) §Rules from incidents.

## Anti-patterns

- A fence with no violating fixture; a race fence never run with its lock out.
- A check that greps for a pattern and treats zero hits as a pass, with no fixture proving the pattern matches.
- A fence moved to a nightly job "because it is slow".
- `// fence-ignore` with no reason and no expiry.

See also: [development/testing.md](development/testing.md) · [development/feature-checklist.md](development/feature-checklist.md) ·
[database/data-access.md](database/data-access.md)
