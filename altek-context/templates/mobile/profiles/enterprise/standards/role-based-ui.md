# Role-Based UI

One `Permission` enum and one `can()` decide what every role sees; the server decides what every role may do. This doc owns the hide / read-only / disabled decision, role landing, the no-empty-screen cascade and the lowest-role test. Claims transport is core ([standards/session-and-auth.md](standards/session-and-auth.md)); guard mechanics are [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md).

## 1. Permission model

```dart
// lib/core/auth/permission.dart — one enum, wire names mirror the server
enum Permission {
  {{RESOURCES}}Read, {{RESOURCES}}Create, {{RESOURCES}}Update, {{RESOURCES}}Delete, {{RESOURCES}}Export, {{RESOURCES}}Approve,
  usersManage, settingsManage;
  static Permission? fromWire(String s) => _byWire[s]; // '{{RESOURCES}}.update' → {{RESOURCES}}Update; unknown → null (logged once)
}

// lib/core/auth/access_policy.dart
final class AccessPolicy {
  const AccessPolicy(this._granted);
  final Set<Permission> _granted;
  bool can(Permission p) => _granted.contains(p);
  bool canAny(Iterable<Permission> ps) => ps.any(can);
}
```

| Source | Rule |
|---|---|
| Claims | `GET /auth/me` → `permissions: [String]`; roles only as labels for copy ("Ask your Supervisor") via `RoleMap` in `lib/core/auth/role_map.dart` |
| Cache | in memory as the single `AccessPolicy` (app-scoped DI singleton); `PrefsStore` `StorageKeys.permissions` (this profile adds it to `prefs` + `userScoped`) hydrates the cold start so the first frame is correct |
| Refresh | on `onSignedIn()`, on `onResume` after > 5 min, and after any `403` (§5); the UI re-evaluates within one resume |
| Screens ask | `can(Permission.x)` — never a role name |

HARD RULE: exactly one `Permission` enum and one `AccessPolicy.can()`; role strings (`'admin'`, `'manager'`) appear only in `role_map.dart` and never under `lib/features/`.
HARD RULE: hiding is UX, not security — the server re-checks every write and every restricted read and answers `403`; a hidden button is not a protected action.

## 2. Hide, read-only or disabled

Decide per control; the first matching row wins.

| The user … | Treatment | Renders as |
|---|---|---|
| cannot obtain it in this app (no permission and no request path; module not licensed) | **Hidden** | nothing — no greyed control, no lock icon, no teaser |
| may view but not change it (read permission only; approved/archived record; server-owned field) | **Read-only** | value as text or `AppTextField(readOnly: true)`: focusable, announced, no Save |
| can obtain it here (request access) | **Disabled + reason + path** | `AppButton(enabled: false, disabledReason:)` + one "Request access" action (mail/ticket link from managed config or `AppEnv`) |
| will meet it later (record state, quota, offline, prerequisite) | **Disabled + reason** | reason names the unblock condition: "Available when synced" |
| holds it, form invalid or unchanged | **Submit enabled** | errors on submit; only in-flight locks — core submit contract |

```dart
// lib/core/auth/access.dart
sealed class Access { const Access(); }
final class AccessEnabled extends Access  { const AccessEnabled(); }
final class AccessReadOnly extends Access { const AccessReadOnly(); }
final class AccessDisabled extends Access { const AccessDisabled(this.reason, {this.request}); final String reason; final VoidCallback? request; }
final class AccessHidden extends Access   { const AccessHidden(); }

Access accessFor(AccessPolicy policy, {required Permission action, Permission? view, ({bool met, String reason})? prerequisite});
// order: action missing → read-only when `view` is held, disabled+request when a request path exists, else hidden;
// then unmet prerequisite → disabled(reason); else enabled.  `Can(permission:, child:)` is the pure hide/show widget.
```

- Reason copy, one sentence: "Available when {condition}" · "Available for {role label}" · "Unavailable due to {constraint}". "Not allowed" and "You can't do this" are defects.
- Read-only is never built from `enabled: false`: disabled widgets leave the focus order and dim what the user may read.

HARD RULE: a capability the user cannot obtain in this app is hidden — never disabled or teased; `enabled: !policy.can(` is forbidden, controls go through `accessFor`.
HARD RULE: every disabled control exposes its reason as text reachable by TalkBack/VoiceOver (`Semantics(hint:)` or visible text); a `Tooltip` alone is allowed only on icon-only controls.

## 3. Routes and landing

| Situation | Rule |
|---|---|
| Protected route | `metadata: {'permission': Permission.x}`; `RouteGuard.onEnter` step 5 blocks to `ForbiddenRoute` |
| `ForbiddenRoute` | `AppEmptyState(variant: .noPermission)` with title "No access to {screen}", body naming the permission label and the granting role label, primary "Request access" when a path exists else "Go to home" → `landingFor(policy)` |
| Deep link or push to a denied route | same `ForbiddenRoute` — never a silent redirect to Home ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)) |
| `/` and post-login | `landingFor(policy)`: the first shell destination (nav order) whose permission is held; it is the only permission-driven redirect |
| 0 destinations | full-screen `noPermission` "Ask your administrator to assign a role" + Sign out; logged as a provisioning defect |
| Role defaults | `roleDefaults` per feature (`assigned-to-me`, range 7 d); precedence: route state → user's saved view → role default → built-in; a default is a starting point, the unfiltered view stays one tap away |

HARD RULE: a denied navigation lands on `ForbiddenRoute` naming the missing permission and who grants it; `HomeRoute` as a fallback for a permission miss is forbidden.

## 4. No empty screens — the removal cascade

| Level | Removed when | What happens to the rest |
|---|---|---|
| Shell destination (`NavigationBar` / `NavigationRail`) | its screen's permission is missing | the others keep their order; 1 destination left → no bar, the screen renders alone |
| Hub tile, KPI, shortcut | its target is not permitted | closes ranks — no gap, no "—", no lock tile |
| Tab / segment | its screen is not permitted | one left → no tab strip |
| Section (`AppCard` group) | all content hidden | removed; a requestable section keeps its heading with a dense request line |
| Header, row or overflow action | not permitted | no secondary promoted to primary; an empty overflow menu disappears |
| Bulk bar | 0 bulk actions permitted | no selection mode ([standards/enterprise-ux-conventions.md](standards/enterprise-ux-conventions.md)) |
| Field / column | view not permitted | removed; view-only → read-only |

HARD RULE: filtering only removes — it never reorders, renames or regroups what remains; every role meets the same relative order.
HARD RULE: no screen renders empty for a role: holding a destination's permission guarantees ≥ 1 visible section, list or hub block, enforced by the role matrix (§6).

## 5. `403` at runtime

| Cause | Handling |
|---|---|
| Permission revoked since the cache | refresh `/auth/me`, re-run the cascade, `showAppSnackBar(context, l10n.accessChanged, variant: .info)`; stay if the screen is still permitted, else `landingFor` |
| Record state changed (approved, locked) | `ForbiddenFailure` on the action → inline reason on the control, record reloaded |
| Any `403` | never a logout — only a rejected refresh ends a session (core) |

## 6. Test with the lowest role

`test/app/role_matrix_test.dart` runs every role fixture (`test/fixtures/roles/*.json`, `permissions` arrays mirroring the server) against every route with `metadata['permission']`:

| Assertion | Catches |
|---|---|
| `landingFor` returns a route the role may open | 0-destination roles, landings on denied screens |
| a permitted route renders ≥ 1 section, list or hub block | empty screens (§4) |
| a denied route renders `ForbiddenRoute` with the permission label | silent redirects, blank frames |
| every `AccessDisabled` control has reason text in the semantics tree | silent disabled controls (§2) |
| destinations, tabs and hub blocks keep the full-access relative order | per-role reordering |

HARD RULE: a screen is done only when the role matrix passes for every role fixture; review each screen first as the lowest role that can reach it, then as the highest.

## Anti-patterns

- `role == 'admin'`, `roles.contains('manager')` or `isAdmin` outside `lib/core/auth/role_map.dart`.
- `Visibility(visible: can(` next to `enabled: !can(` — a miss is hidden, read-only or requestable through `accessFor`.
- `Opacity(opacity: 0.5)` or a lock icon on a control the role can never obtain.
- `router.go(HomeRoute().location)` on a permission miss; `ForbiddenRoute` without the permission label.
- A `NavigationBar` with gaps, a "—" KPI, a tab strip with one tab, an overflow menu with 0 items.
- `logout()` on `403`.
- A screen merged after testing only with the full-access fixture.

See also: [standards/session-and-auth.md](standards/session-and-auth.md) · [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) · [standards/enterprise-auth-and-sso.md](standards/enterprise-auth-and-sso.md) · [standards/enterprise-ux-conventions.md](standards/enterprise-ux-conventions.md) · [development/testing.md](development/testing.md)
