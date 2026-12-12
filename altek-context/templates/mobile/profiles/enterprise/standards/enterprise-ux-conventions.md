# Enterprise UX Conventions

Cross-cutting display rules every enterprise surface follows — tablets and two-pane, dense lists, bulk actions, audit trail visibility, wipe on logout, accessibility expectations and intranet/VPN error surfaces. One convention = one implementation in `core/`; features never re-derive these locally. Layout mechanics are owned by [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md), feedback by [standards/notification-and-feedback.md](standards/notification-and-feedback.md).

## 1. Tablets and two-pane

Enterprise tablet apps target Android Large-screen Tier 2 ("optimized") and never below Tier 3; window-size classes, `NavigationRail` ≥ 600 dp and two-pane ≥ 840 dp are core. This profile ADDS:

| Rule | Value |
|---|---|
| List-detail | every record list is `AppScaffold(detail:)`-ready: selecting a row on ≥ 840 dp opens the detail in the pane and keeps the list; the selected row is highlighted and restored after rotation and process death |
| Forms on tablets | two columns at ≥ 600 dp, labels above fields, max 840 dp content width |
| Hardware input | hardware keyboard: Tab order follows reading order, Enter submits on the review step, Esc closes sheets; hardware barcode scanners type into the focused field ([standards/data-capture-and-forms-at-scale.md](standards/data-capture-and-forms-at-scale.md)); mouse/stylus hover shows row actions |
| Orientation | no locks; a landscape kiosk/tablet layout is a window class, not an orientation branch |

## 2. Dense lists

| Rule | Value |
|---|---|
| Density | `AppListTile(density: .dense)`; row heights, gutters and item gaps per profile are the density table of [standards/design-craft.md](standards/design-craft.md) §3; the tap target stays ≥ 48 dp; `visualDensity` is set once in `AppTheme`, never per screen |
| Columns | compact: title + 1 secondary line + 1 trailing status; medium: + 1 column; expanded: table layout ≤ 6 columns — more go behind "Columns" |
| Status | `AppBadge(tone:)` from one status→tone map in `core/theme/status_tone.dart` (success · warning · danger · info · neutral), exhaustive `switch` over the status enum |
| Identity | first column names the record (title + secondary), never a raw id; ids render truncated to 8 chars in mono with a copy action that copies the full value |
| Timestamps | < 24 h relative ("3 h ago"), older absolute short date; full value with timezone in a long-press tooltip; one formatter in `core/utils/formatters.dart`; sorting uses the raw instant |
| Sticky headers | grouped lists use `SliverPersistentHeader` groups (date, site, status); max 1 sticky level |

HARD RULE: status colors come from `status_tone.dart`; an ad-hoc `Color` or `colorScheme.error` chosen per screen for a status is a defect.

## 3. Bulk actions

| Element | Rule |
|---|---|
| Enter selection | long-press a row or tap "Select"; the app bar becomes a contextual bar: count, Select all (page), Close |
| Actions | ≤ 4 visible, the rest in overflow; only actions permitted for ALL selected rows are enabled, others show the reason ("2 items are approved") — [standards/role-based-ui.md](standards/role-based-ui.md) |
| Confirmation | destructive or irreversible bulk actions confirm with the count and the verb ("Delete 12 inspections?"); ≥ 50 rows adds type-to-confirm of the count |
| Progress | > 10 rows: `AppProgress` with "7 of 12…" and Cancel; partial failure lists the failed rows with per-row reason and "Retry failed" |
| Offline | bulk mutations queue per row; the contextual bar shows "12 queued" |

HARD RULE: a bulk destructive action without a confirmation that states the exact count never ships; the bulk bar disappears when 0 bulk actions are permitted.

## 4. Audit trail visibility

- Every record detail has an "Activity" section (collapsed on compact) rendering rows of **who / when / what**: actor (avatar + name) · formatted time · one-line change summary; a row expands to a field diff `field · old → new` (old struck through). Raw JSON is never shown.
- Sync facts are part of the trail: "Captured offline 09:12 · synced 09:40" and conflict resolutions ("Kept yours: notes") appear as system rows.
- Exports and downloads are audit events shown in the trail ("Exported PDF") and sent with the record's sync.

## 5. Wipe on logout

`StorageWiper.wipeUserData()` and the hook order are core ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md), [standards/session-and-auth.md](standards/session-and-auth.md)). The enterprise profile ADDS:

| Addition | Rule |
|---|---|
| Image and file caches | `imageCache.clear()`, the `AppImage` cache manager `emptyCache()`, and the attachments directory are part of the wipe — thumbnails of one user never flash for the next |
| Pending work | confirmation names the unsynced count (offline-first) before the wipe |
<!-- IF:mobile.kiosk -->
| Shared devices | the wipe completes before the sign-in screen renders — [standards/kiosk-and-device-modes.md](standards/kiosk-and-device-modes.md) |
<!-- /IF -->
| Recents | sensitive routes stay `FLAG_SECURE`, so the OS recents thumbnail after logout shows no data |

## 6. Accessibility expectations

Baseline (targets, contrast, semantics, tests) is core ([standards/accessibility.md](standards/accessibility.md)). Enterprise ADDS: a high-contrast theme variant (text contrast ≥ 7:1, borders on all inputs) selectable in Settings and auto-enabled by `MediaQuery.highContrastOf`; text scale 2.0 verified on every list and form golden; one-handed reach — primary actions in the bottom 40 % of a phone screen; glove-friendly ≥ 56 dp targets for field profiles behind a "Large controls" toggle.

## 7. Intranet and VPN error surfaces

The failure typing is core ([standards/error-handling.md](standards/error-handling.md)); this table owns the enterprise copy and surface.

| Signal | Surface | Copy (title · body · action) |
|---|---|---|
| transport online, `{{API_BASE_URL}}/health` probe fails | `AppScaffold(banner:)` slot (warning), persistent | "Corporate network unavailable" · "Connect to VPN or the office Wi-Fi to sync." · "Open VPN app" when a VPN package is declared, else "Retry" |
| `407` or TLS interception detected (pin mismatch) | `AppErrorView`, blocks data screens | "Blocked by network security" · "This network alters secure traffic. Switch networks or contact IT." · "Retry"; security event logged ([standards/security-and-privacy.md](standards/security-and-privacy.md)) |
| captive portal (probe redirected to a non-API host) | `AppScaffold(banner:)` | "Sign in to the Wi-Fi network" · — · "Open browser" |
| `503` from the API with `Retry-After` | `AppScaffold(banner:)` | "Service maintenance" · "Back at {time}." · none |
| `403` tenant mismatch / device not enrolled | full screen | "This device isn't enrolled" · "Ask IT to enroll it in device management." · "Sign out" |

- Offline-first apps keep working under the banner; cache-mode apps show the banner plus the core offline empty state.
- Copy never names the VPN vendor unless managed config provides `vpn_display_name`.

HARD RULE: an intranet failure is never rendered as a generic "Something went wrong"; the probe result selects one of the rows above.

## Anti-patterns

- `DateTime.now().difference(` formatted inline in a widget; `DateFormat(` outside `core/utils/formatters.dart`.
- `Colors.green` / `colorScheme.error` picked per screen for a status.
- A copy action that copies the truncated id.
- A bulk "Delete" without the count; a selection column with 0 permitted actions.
- An "Activity" section showing "record updated" with no field diff, or raw JSON.
- Logout that leaves `imageCache` or the attachments directory populated.
- "Something went wrong" for a failed intranet probe.

See also: [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) · [standards/role-based-ui.md](standards/role-based-ui.md) · [standards/notification-and-feedback.md](standards/notification-and-feedback.md) · [standards/accessibility.md](standards/accessibility.md) · [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) · [standards/error-handling.md](standards/error-handling.md)
<!-- IF:mobile.offline=offline-first -->
· [standards/offline-first-sync.md](standards/offline-first-sync.md)
<!-- /IF -->
