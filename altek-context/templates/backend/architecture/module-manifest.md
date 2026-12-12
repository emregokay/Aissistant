# Module manifest and per-customer gating

> Template note (delete on generation): generate this doc when `backend.module_manifest` is true.

One codebase serves customers with different modules, or modules can be switched on and off.

The module catalog and its dependencies are code. The database holds only this installation's state.

## The manifest

Each module declares one manifest: key, version, `dependsOn`, permissions, config keys, lookup types, entity slots, attachment slots, events, notification templates, number sequences, jobs, retention, data migrations.

- Boot fails on a duplicate key, an unknown dependency or an undeclared permission.
- A capability absent from a manifest does not exist.

## Installation state

`module_installations` states: `ENABLED`, `DISABLED`, `MAINTENANCE`, `MIGRATION_REQUIRED`.

The sync inserts unknown rows (core and business `ENABLED`, sector `DISABLED`) and never flips an existing status. A deploy never turns a customer's closed module back on.

## The gate

The gate derives the module from the route's permission key, so there is no second table to keep in sync.

| State | Answer |
|---|---|
| Module off, or outside the customer's package | 404, not 403 |
| Lapsed subscription | 402 |
| The `core` layer | Never refused |

An endpoint doing another module's work declares `@RequireModule`.

HARD RULE: the menu and the session's module list are `module rows ∩ package`. A menu built from the rows alone showed modules whose routes answered 404.

## Caches

Module state is cached per process AND per tenant, 30 s. With no tenant the answer is closed: nothing read, nothing cached. Full cache rules: [architecture/multi-tenancy.md](architecture/multi-tenancy.md).

## Sector packs

A sector pack never edits a core table, never bypasses a core service, and never adds a `*_code varchar`. It extends through profile tables, custom fields, lookups, config, events and adapters.

Decision test: if the new thing needs its own status enum, approval subject or KPI set, it is a module, not a `job_type`.

## Departments are data

A department is org units, not a module. A module derives its department role from a declared `departmentOf`, so a licensed unit can belong to another desk with no role of its own, and a restructuring is not a release.

## Anti-patterns

- A customer's name in code, or a config branch per customer.
- A module's route list duplicated in a gate table.
- A migration that enables a module on an existing tenant.
- A 403 for a module the customer never bought: it confirms the feature exists.

See also: [architecture/multi-tenancy.md](architecture/multi-tenancy.md) · [security/rbac.md](security/rbac.md) · [architecture/extensibility.md](architecture/extensibility.md)
