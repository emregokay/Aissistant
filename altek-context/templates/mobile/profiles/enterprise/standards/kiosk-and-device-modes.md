# Kiosk and Device Modes

Dedicated terminals, counters and shared field tablets run the app without a personal owner: the OS locks the device to the app, users come and go within a shift, and nobody taps "Update". This doc owns kiosk and shared-device rules — lock task / Single App Mode, shared-device login, auto-logout and auto-update. The app lock and SSO mechanics are [standards/enterprise-auth-and-sso.md](standards/enterprise-auth-and-sso.md).

## 1. Modes

| Mode | Device | Who signs in | Lock mechanism |
|---|---|---|---|
| Dedicated kiosk | MDM-owned, supervised | nobody (device credential) or one service account | Android lock task mode; iOS Single App Mode via MDM |
| Shared device | MDM-owned, supervised | many users per day, one at a time | app lock + shared-device login (§4); OS lock optional |
| Demo / training | any | the demonstrator | Android screen pinning, iOS Guided Access — user-exitable, NOT a kiosk; never relied on in production |

`DeviceMode` (`lib/core/platform/device_mode.dart`) is resolved once at `bootstrap()` from managed config `kiosk_mode` and the `KioskHostApi` capability report; features read `context.deviceMode`, never `Platform` checks.

## 2. Android lock task mode

| Step | Rule |
|---|---|
| Manifest | the launch activity declares `android:lockTaskMode="if_whitelisted"`; the MDM (device policy controller) allow-lists `{{APP_ID}}` with `setLockTaskPackages` and sets `setLockTaskFeatures(LOCK_TASK_FEATURE_SYSTEM_INFO \| LOCK_TASK_FEATURE_KEYGUARD)` |
| Enter | `KioskHostApi.isLockTaskPermitted()` → `true` → `startLockTask()` on the first frame; `false` → the app runs normally and shows a persistent "Kiosk lock unavailable — contact IT" banner on the admin screen only |
| Exit | `stopLockTask()` only from `AdminScreen` after an authenticated admin (SSO with `usersManage`, or MDM-pushed admin PIN rotated per shift); no gesture, no back-press, no hidden tap sequence |
| Lifecycle | `onResume` re-checks `isInLockTaskMode()`; if the system dropped the lock (reboot, DPC change) the app re-enters |

```dart
// pigeons/kiosk.dart — pigeon 29.0.6 (2026-10)
@HostApi()
abstract class KioskHostApi {
  bool isLockTaskPermitted();   // DevicePolicyManager.isLockTaskPermitted(packageName)
  bool isInLockTaskMode();      // ActivityManager.lockTaskModeState != LOCK_TASK_MODE_NONE
  void startLockTask();
  void stopLockTask();
  bool requestGuidedAccess(bool enable); // iOS UIAccessibility.requestGuidedAccessSession (ASAM only)
}
```

HARD RULE: `startLockTask()` is called only after `isLockTaskPermitted()` returns `true`; an unpermitted call shows the system pinning dialog, which a user can dismiss — never acceptable as a kiosk.
HARD RULE: `stopLockTask()` and `requestGuidedAccess(false)` are reachable only from `AdminScreen` behind authentication; no other code path exits kiosk mode.

## 3. iOS Single App Mode

| Variant | Use | App code |
|---|---|---|
| Single App Mode (MDM) | default for kiosks: supervised device, MDM profile pins the app | none — the OS enforces it |
| Autonomous Single App Mode (ASAM) | only when the app must release itself (e.g. hand-off to a payment app, scheduled maintenance window); the app is on the MDM's ASAM allow-list | `requestGuidedAccess(true)` on entry; `requestGuidedAccess(false)` on the admin exit AND on every unrecoverable error path (`runZonedGuarded` handler, fatal `Failure`) so the device never locks on a dead screen |
| Guided Access | demos only | none |

HARD RULE: an ASAM app releases the session in every error path that stops rendering; a kiosk frozen on an error view with no way out is a severity-1 defect.

## 4. Shared-device login

| Item | Rule |
|---|---|
| Sign-in | SSO with `preferEphemeralSession: true` (no browser cookies between users), or badge/QR scan + 6-digit PIN exchanged for a short session (access 15 min, refresh ≤ 12 h, never rotating across users) |
| Persistence | no refresh token survives a sign-out; `TokenStore.clear()` + `StorageWiper.wipeUserData()` run on every user switch; the device id and managed config survive ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)) |
| Switch user | "Switch user" on the lock screen = `logout()` then sign-in; no account picker with cached identities |
| Pending work | unsynced outbox rows block a switch until synced or explicitly discarded by the same user ("3 unsynced changes — Sync now / Discard") |
| Drafts | per user; wiped with the user's data — a shared device never restores another user's draft |

HARD RULE: no user-scoped data survives a user switch on a shared device — tokens, drafts, caches, image cache and outbox rows are gone before the next sign-in screen renders.

## 5. Auto-logout

Timeouts come from `AppLockPolicy` (managed config); the enterprise defaults for kiosks are shorter than the 5-minute personal-device default.

| Trigger | Default | Behaviour |
|---|---|---|
| Inactivity (no pointer events) | shared device 2 min; kiosk service account never (device stays signed in) | 30 s before: countdown toast "Signing out in 30 s — Stay signed in"; then `logout()` |
| End of shift | `shift_end_hhmm` from managed config, optional | `logout()` at the time if idle, else at the next idle moment |
| Dock / charger connected | optional, via `KioskHostApi` power event | `logout()` after 60 s idle |
| Attract screen | kiosk only, after 60 s idle on the home screen | full-screen idle view; any tap returns to the start route |

## 6. Auto-update

| Platform | Mechanism | App duty |
|---|---|---|
| Android (managed Play) | MDM sets high-priority auto-update for the private app; Play applies it when idle and charging | release lane sets `inAppUpdatePriority: 5` for kiosk builds ([operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)) |
| iOS (MDM) | MDM pushes the Custom App update | none |
| Both | `GET {{API_VERSION_PREFIX}}/app-config` → `minVersion`, `kioskMinVersion` | below `minVersion` → the core force-update guard; a kiosk below `kioskMinVersion` shows "Updating…" and stops accepting input until the MDM update lands |

HARD RULE: a kiosk build never depends on a user tapping "Update": there is no in-app update button; `in_app_update` flows and store links are excluded from kiosk builds.

## 7. Kiosk UI constraints

- Screen stays awake while in kiosk mode (a wakelock plugin; version unverified) and dims to the attract screen instead of sleeping.
- No external navigation: `url_launcher` and `share_plus` calls are no-ops in `DeviceMode.kiosk`, and `AppWebView` is limited to the intranet allow-list.
- Touch targets ≥ 56 dp on kiosks (gloves, stand-off distance); text scale fixed at 1.15 by `MediaQuery.withClampedTextScaling` in `AppLockGate` — the kiosk clamp exception itself is granted and owned by [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md); this doc only names the value.
- No notifications, snackbars or dialogs that outlive 10 s without input; errors route to the start screen after 30 s.
- Hardware keys (volume, power) are not relied on for any flow.

## Anti-patterns

- `startLockTask()` without `isLockTaskPermitted()`; a kiosk exit on a 5-tap corner gesture.
- Screen pinning or Guided Access described as "kiosk mode" in the product.
- A refresh token or account picker persisting across users on a shared device.
- `Duration(minutes: 2)` auto-logout literal in a feature; a timeout that ignores managed config.
- An ASAM app without `requestGuidedAccess(false)` in `runZonedGuarded`.
- An "Update available — tap to install" button on a kiosk build.
- `Platform.isAndroid` branching for kiosk behaviour instead of `context.deviceMode`.

See also: [standards/enterprise-auth-and-sso.md](standards/enterprise-auth-and-sso.md) · [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) · [standards/platform-integration.md](standards/platform-integration.md) · [operations/platform-config.md](operations/platform-config.md) · [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)
<!-- IF:mobile.mdm -->
· [standards/mdm-and-managed-config.md](standards/mdm-and-managed-config.md)
<!-- /IF -->
