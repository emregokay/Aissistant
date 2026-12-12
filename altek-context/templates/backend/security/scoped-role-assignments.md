# Scoped role assignments

> Template note (delete on generation): generate this doc when `auth.scoped_roles` is true.

This doc serves a product with several companies, sites or units, or with time-limited grants. It replaces the flat `UserRole` and `UserPermission` tables of [security/rbac.md](security/rbac.md); the constants, the catalog discipline and the cache rules there stay.

A person's rights are exactly the union of their live assignments. No per-user overrides exist.

## Permission catalog

Each key is declared in code with its risk: `LOW | MEDIUM | HIGH | CRITICAL`. CRITICAL is the dangerous set; a key's risk decides its
step-up level ([security/audit-and-reauth.md](security/audit-and-reauth.md)), so no handler repeats it.

- Preset roles are seeded `is_template`, immutable through the API, and reconciled additively on deploy.
- Custom roles are composed from catalog keys. A role holding a CRITICAL key needs a second signer.
- A test asserts the seeded database equals the catalog. A key in the catalog with no seeded row works for nobody, and no ordinary
  test notices.

## Assignment

| Column | Rule |
|---|---|
| `role_id`, `user_id` | Real FKs |
| `scope_type` | `INSTANCE` or the product's own units: company, site, org unit, warehouse |
| one target column per scope type | A CHECK binds each target column to its scope type, each with a real FK |
| `valid_from`, `valid_to` | An EXCLUDE constraint refuses overlaps of the same role, person and target |
| `granted_by`, `reason` | `reason` ≥ 10 characters |
| `revoked_at`, `revoked_by` | A revocation records; it never deletes |

## Reach and record policy are two things

`SELF` and `DIRECT_REPORTS` are not scope values. They are a **record policy** on the role-permission binding: `ANY | SELF`.

| Concept | Combines by | Example |
|---|---|---|
| Reach dimension (company, site, unit) | Widen, OR | Two assignments reach two companies |
| Record policy (ANY, SELF) | Narrow, AND with reach | "All leave" for HR, "my own" for an employee, on ONE key |
| Across roles | Widest wins | HR plus employee reads as HR |

One key means "all leave" for HR and "my own" for an employee. A `_self` twin of every key is what this design removes.

Self-scope has three states, and collapsing them is a security defect:

| Value | Means |
|---|---|
| `undefined` | Not self-scoped |
| `id` | Narrowed to that person |
| `null` | The caller has no live employment: **matches nothing** |

A leaver's `null` collapsed into `undefined` hands them the whole reach of their assignments.

## The dimension rule

A grant reaches a row only through a dimension the row carries: its own column, a required to-one parent, or an effective-dated child.

HARD RULE: when none of a scope's dimensions is on the row, the query gets a match-nothing clause, never "no clause"; a `null` dimension means "no grant of this type", never "no limit". Only an all-null (`INSTANCE`) scope reaches without a dimension.

This was measured: a site-only grant produced an empty `where` on three entities and reached every company until the rule existed.

- Company questions outside a query go through one helper (`reachesCompany(scope, id)`); a source-scan test refuses direct reads of the
  scope's id arrays.
- Test every table against every grant type. The default factory graph holds more than one company, site and manager chain, or the test
  cannot fail.

## Decision order

Each gate answers with its own status. Gates that would confirm existence answer 404, never 403.

| # | Gate | Answer |
|---|---|---|
| 1 | Instance active | 503 |
| 2 | Session | 401, or 403 for a blocked state |
| 3 | Module off or outside the package | 404 (lapsed subscription 402; the core layer is never refused) |
| 4 | Permission | 403 |
| 5 | Scope | 404 |
| 6 | Record policy | 404 |
| 7 | Field sensitivity | The field is omitted |
| 8 | Business state | 422 |
| 9 | Step-up | Per risk |
| 10 | Audit row | Written |

Guards check possession; row work belongs to the service and the repository.

## Screens depend on it

The grant dialog shows the role, the target and the dates; a role carrying a CRITICAL key says a second signature is needed. Lists show who holds
what, where, until when, by whom, why. An expired assignment stays visible as history.

## Anti-patterns

- A `UserPermission` table beside assignments.
- A `<resource>.read.self` key beside `<resource>.read`.
- `where: {}` as the fallback for an unknown dimension.
- A revocation that deletes the row.
- A scope test written after the fix and never run against the old code.

See also: [security/rbac.md](security/rbac.md) · [backend/services.md](backend/services.md) ·
[development/testing.md](development/testing.md)
