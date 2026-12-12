# RBAC (role-based access control)

## Single source of truth — two constants modules

Role and permission constants live in exactly two modules: `src/constants/roles.ts` and
`src/constants/permissions.ts`. Everything (guards, seeds, tests, admin UI export)
imports from them. Duplicate or legacy constants files are the #1 source of RBAC drift —
if one exists, delete it or mark it a dead stub, and record that here.

HARD RULE: never inline a role or permission string in routes, services, or tests —
always import from the two constants modules.
HARD RULE: no guard short-circuits on a role name (`roles.includes(` in a guard is a lint
error) — every check runs for every caller. An emergency is met by a time-boxed, audited
break-glass grant, never by a permission-check shortcut.

<!-- IF:auth.scoped_roles -->
Rights in this product are scoped, dated assignments with a risk per key:
[security/scoped-role-assignments.md](security/scoped-role-assignments.md). It replaces §DB schema's `UserRole`
and `UserPermission` and §Scope enforcement's `self` and `team` suffixes below.

<!-- /IF -->
## Role constants (`src/constants/roles.ts`)

```ts
export const ROLES = {
  SUPER_ADMIN: "SUPER_ADMIN", // holds EVERY key by seed — data, never a code-level bypass
  ADMIN: "ADMIN",             // all permissions except a small excluded set (restart, impersonate)
  {{STAFF_ROLE_A}}: "{{STAFF_ROLE_A}}", // scoped staff role (content team, support, …)
  {{STAFF_ROLE_B}}: "{{STAFF_ROLE_B}}",
  USER: "USER",               // end user; no panel permissions
} as const;
export type Role = (typeof ROLES)[keyof typeof ROLES];

// Staff roles allowed into the admin surface. PermissionGuard checks membership ONLY;
// fine-grained control stays in per-route requirePermission.
export const PANEL_ROLES: readonly Role[] = [
  ROLES.SUPER_ADMIN, ROLES.ADMIN, ROLES.{{STAFF_ROLE_A}}, ROLES.{{STAFF_ROLE_B}},
];
```

## PERMS catalog (`src/constants/permissions.ts`)

Naming convention: `<domain>.<action>[.<scope>]`. Optional scope suffixes: `self` (own
resources), `team` (assigned team's resources), `any` (unrestricted). Group keys by domain
in the file (content, users, notifications, system, role/permission management, …). If an
admin frontend mirrors these keys, the two catalogs must stay in lockstep — note it here.

```ts
export const PERMS = {
  {{RESOURCE_CLASS}}S_CREATE_SELF: "{{RESOURCES}}.create.self",
  {{RESOURCE_CLASS}}S_DELETE_SELF: "{{RESOURCES}}.delete.self",
  {{RESOURCE_CLASS}}S_DELETE_ANY: "{{RESOURCES}}.delete.any",
  USERS_BAN_TOGGLE: "users.ban.toggle",
  SYSTEM_CONFIG_WRITE: "system.config.write",
  SYSTEM_OUTBOX_READ: "system.outbox.read",   // architecture/domain-events-and-outbox.md
  SYSTEM_OUTBOX_RETRY: "system.outbox.retry",
  // … grouped by domain
} as const;
export type PermKey = (typeof PERMS)[keyof typeof PERMS];

// Routes gated by these require step-up reauth (security/audit-and-reauth.md) and a
// confirm dialog in the UI: destructive deletes, bans, impersonation, broadcasts, restarts.
export const DANGEROUS_PERMS: ReadonlySet<PermKey> = new Set([
  PERMS.USERS_BAN_TOGGLE, PERMS.{{RESOURCE_CLASS}}S_DELETE_ANY,
]);

// Seed/migration source ONLY — the live source is the RolePermission table.
export const ROLE_PERMISSIONS_DEFAULT: Readonly<Partial<Record<Role, readonly PermKey[]>>> = { /* … */ };
```

## Guard: `@RequirePermission`

Rejects requests lacking **at least one** of the given keys with
`Errors.forbidden("PERMISSION_DENIED")` (403). No role name short-circuits the check. Requires an
authenticated user (`AuthGuard` ran first). Array form = OR semantics:
`@RequirePermission([PERMS.A, PERMS.B])`. Side effects: populates `user.roles` /
`ctx.actor.permissions` from the cache and records the checked key on `ctx.requiredPermission`
for the access log.

```ts
@Patch("users/:id/banned")
@RequirePermission(PERMS.USERS_BAN_TOGGLE)
<!-- IF:not auth.step_up_levels -->
@RequireReauth()                                 // DANGEROUS_PERMS member → step-up reauth
<!-- /IF -->
@HttpCode(200)
@Returns(userDetailSchema)
@Audit({ action: "USER_SET_BANNED", entity: "User", entityIdFrom: "params.id" })
async setBanned(@Validated(zIdParams, "params") params: IdParams, @Validated(setBannedSchema) body: SetBannedInput, @Ctx() ctx: RequestContext) { /* … */ }
```

## Permission cache

- In-process map, TTL 60 s — each check reads the cache instead of a 3-table DB join.
- Computation: `UserRole → RolePermission → Permission.key`, then apply `UserPermission`
  overrides (`GRANT` adds, `DENY` removes). `SUPER_ADMIN` gets the full `PERMS` set up front.
- The permission cache (admin-gate cache included) and the auth-state cache
  ([security/auth.md](security/auth.md)) are in-process maps: a local delete clears ONE
  process — every other web replica and any process that evaluates permissions keeps the
  revoked grant until the 60 s TTL expires.
- `invalidatePermissionCache(userId)` and `invalidateUserAuthCache(userId)` run after the
  write commits: each clears its local entry, then publishes `authz:invalidate { userId }`
  through `#infra/cache` ([infrastructure/cache.md](infrastructure/cache.md) — no direct
  Redis client). Every process that runs `@RequirePermission` or `AuthGuard` subscribes
  at boot and drops both local entries without re-publishing. Triggers: role,
  role-permission, user-role and user-permission override writes, plus the auth-state
  writes in [security/auth.md](security/auth.md) §Auth cache memoization.
- One process without Redis: the publish never leaves the process — record that in
  [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md); a second instance makes Redis mandatory
  ([environments/prod.md](environments/prod.md) §Scaling notes).
- Alternative: no permission cache — recompute per request (`UserRole → RolePermission →
  UserPermission`) and revoke the user's sessions on any role change.
- Optionally expose a `permsVersion` (max of user `updatedAt`/`passwordChangedAt`) so
  clients can invalidate their cached permission sets.

HARD RULE: a role, permission, assignment or user-status write that does not publish
`authz:invalidate` is incomplete — a revoked grant must fail on the next request on every
instance, not when the TTL expires.

Test: two cache instances on one fake bus — revoke a role via instance A, call a gated
route via instance B → 403 `PERMISSION_DENIED`.

## DB schema (5 tables)

| Model | Fields (summary) |
|-------|------------------|
| `Role` | `name @unique`, `label`, `description`, `isSystem` (undeletable system roles) |
| `Permission` | `key @unique`, `description` |
| `UserRole` | `userId + roleId @@unique` |
| `RolePermission` | `roleId + permissionId @@unique` — **live permission source** |
| `UserPermission` | `userId + permissionId @@unique`, `effect` (`GRANT`/`DENY`) — per-user override |

## Seeding (idempotent)

An idempotent seed script writes `PERMS` keys into `Permission` and
`ROLE_PERMISSIONS_DEFAULT` into `RolePermission` (skip-if-exists). Run at bootstrap/deploy;
after that the DB is authoritative and admin UI edits diverge from defaults intentionally.

## Scope enforcement (`self`/`team`) — service layer

The guard verifies key possession only. Ownership is asserted in the service, after the
repository fetch, with a shared helper:

```ts
// #core/rbac
type Scoped = { any: PermKey; self: PermKey };
export function assertOwnership(
  ctx: RequestContext,
  resource: { ownerId: string },
  perm: Scoped & { read?: Scoped }, // read omitted = every caller who reaches the route may see the row
): void {
  const user = ctx.actor;
  if (!user) throw Errors.unauthorized("TOKEN_MISSING");
  const holds = (p: Scoped) =>
    user.permissions.has(p.any) || (user.permissions.has(p.self) && resource.ownerId === user.id);
  if (perm.read && !holds(perm.read)) throw Errors.notFound(); // outside read reach: existence stays hidden
  if (!holds(perm)) throw Errors.forbidden("PERMISSION_DENIED"); // sees the row, may not act on it
}

// service usage — fetch → reach → state → act (backend/services.md pattern 5)
const {{RESOURCE}} = await {{RESOURCE}}Repository.findById(db, input.id);
if (!{{RESOURCE}}) throw Errors.notFound("{{RESOURCE}}");
assertOwnership(ctx, {{RESOURCE}}, {
  any: PERMS.{{RESOURCE_CLASS}}S_DELETE_ANY,
  self: PERMS.{{RESOURCE_CLASS}}S_DELETE_SELF,
});
```

`team` scope follows the same shape: compare `resource.teamId` against the caller's team
membership instead of `ownerId`.

## Rules

1. New permission checklist: add to `PERMS` → mirror in the frontend catalog (if any) →
   add to `ROLE_PERMISSIONS_DEFAULT` for the right roles → seed the `Permission` row.
<!-- IF:not auth.step_up_levels -->
2. Dangerous action → add to `DANGEROUS_PERMS` **and** wire `@RequireReauth()` on the route; the boot refuses a write that misses it.
<!-- /IF -->
<!-- IF:auth.step_up_levels -->
2. Dangerous action → give the key a HIGH or CRITICAL `riskLevel` ([security/step-up.md](security/step-up.md)).
<!-- /IF -->
3. Scope enforcement never lives in a guard: `assertOwnership` in the service layer.
4. `ROLE_PERMISSIONS_DEFAULT` is never read at request time — the DB is authoritative.

See also: [security/auth.md](security/auth.md),
<!-- IF:auth.admin_surface -->
[security/audit-and-reauth.md](security/audit-and-reauth.md),
<!-- /IF -->
[backend/middlewares.md](backend/middlewares.md),
[backend/services.md](backend/services.md).
