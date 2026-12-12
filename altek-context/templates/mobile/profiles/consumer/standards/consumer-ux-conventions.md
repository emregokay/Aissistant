# Consumer UX Conventions

Conventions that make {{APP_DISPLAY_NAME}} feel native to store users: gestures, thumb-zone placement, bottom
navigation, offline tolerance, guest mode, the dark patterns Apple and Google reject, the account-deletion entry
point and the Settings screen. Screen anatomy, the bottom-nav limit, async-state UI, accessibility and motion are
owned by their core docs; this doc adds the consumer layer and links to the owners.

## Gestures

| Gesture | Behaviour | Rule |
|---|---|---|
| Edge swipe back (iOS) / predictive back (Android) | pops the route | never disabled; `PopScope` only with unsaved state ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)) |
| Pull to refresh | `AppRefresh` on List and Detail screens | not on Form, Settings or Onboarding |
| Swipe actions on tiles | ≤ 2 actions per side; a destructive swipe needs a full swipe and an undo snackbar of 5 s | the same action exists in the tile's long-press menu or detail screen |
| Long-press | `showAppSheet` context menu, ≤ 6 actions | `AppHaptics.confirm()` once ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)) |
| Horizontal paging | content carousels and onboarding only | never for switching shell tabs (conflicts with back swipe) |
| Pinch | images and maps only | — |
| Double-tap | like or zoom, always with a visible button twin | — |

HARD RULE: no action is reachable only by gesture; every swipe, long-press or double-tap action has a visible button or menu equivalent.

## Thumb zone and placement

| Zone (portrait phone) | Place here | Keep out |
|---|---|---|
| Bottom third | primary CTA, `NavigationBar`, FAB (end), composer, sheet actions | unconfirmed destructive actions |
| Middle | content, list items, secondary actions | — |
| Top | title, back, Skip, search and filter, overflow menu | primary CTA, frequently used toggles |

- Form and ModalFlow screens use a sticky full-width bottom CTA inside `SafeArea` bottom padding that rises with the keyboard.
- Destructive actions (delete, sign out, cancel subscription) sit last in a list or menu and confirm with an explicit verb ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)).
- Reach test: the 3 most frequent actions of a screen lie within the bottom 60 % of a 6.1-inch display.
- Choices with more than 2 options open a bottom sheet with a drag handle, not a dialog ([standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md)).

## Bottom navigation (adds to the core limit)

- Destination order follows frequency of use: Home first, Profile or Settings last; order never changes by flag or experiment.
- Badges: numeric ≤ 99 then "99+", cleared when the tab opens; a dot for non-countable news.
- Tab switch restores scroll position; re-tapping the current tab scrolls to top, then pops to the branch root.
- No navigation drawer on phones; rail or drawer only ≥ 600 dp ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).
- Limit and labels: [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md).

## Offline tolerance

| Situation | Behaviour |
|---|---|
| Cold start offline | last cached state renders ≤ 1 s; offline banner; no blocking dialog |
| Reading | cached data with an "Updated 3 min ago" subtitle when stale > 5 min |
| Writing | queued with a visible "Pending" chip on the item and sent on reconnect; non-queueable writes (payment, sign-in) show "You're offline" inline and keep the input |
| Failure | `AppErrorView` with retry and auto-retry on reconnect ([standards/loading-empty-error-states.md](standards/loading-empty-error-states.md)) |
| Media | images from cache; downloads pause and resume |

Cache tiers and the outbox contract: [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md);
connectivity and resume refresh: [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md).

HARD RULE: a screen that has ever loaded data renders that data offline; a blank screen or a full-screen error covering cached content is a defect.

## Guest mode and delayed sign-in

- Guests see the full shell; account-only tabs render `AppEmptyState` with one "Sign in" CTA, never a login wall or a modal on cold start.
- Each identity action states its reason on the sheet title ("Sign in to save this"); no "3 free views left" counters.
- Guest-created rows (favourites, drafts) are stored locally, uploaded once after sign-in and then marked user-scoped; the current screen stays.
- When sign-in is first asked and the sheet's method order: [standards/onboarding-and-first-run.md](standards/onboarding-and-first-run.md).
<!-- IF:auth.enabled -->
- `AuthGate.require`, `StorageKeys.guestMode` and the `AuthGuest` state: [standards/session-and-auth.md](standards/session-and-auth.md).
<!-- /IF -->

## Dark patterns to avoid (Apple / Google)

| Pattern | Example | Source |
|---|---|---|
| Hidden or dormant features | server-switched UI absent from the review build | Apple 2.3.1(a) |
| Forced actions to unlock | "Rate, share or enable push to continue" | Apple 3.3.10, Play |
| Consent or permission gating | content depends on the ATT or notification answer | Apple 5.1.2, Google EU User Consent Policy |
| Roach motel | sign-up in 1 tap, deletion only by e-mail | Apple 5.1.1(v), Play account deletion |
| Nagging | the same prompt again after "Not now" | Apple HIG, Play In-App Review guidelines |
| Fake urgency | a resetting "Offer ends in 09:59" countdown | Play Subscriptions policy |
| Pre-checked opt-ins | marketing or consent boxes checked by default | GDPR / KVKK consent rules |
| Misdirection | filled "Accept all", ghost "Reject" | GDPR consent: reject in one tap, equal prominence |
| Confirmshaming | "No, I don't want to save money" | Apple HIG, consumer-protection law |
| Disguised ads | ad card styled as content without an "Ad" label | Play Ads policy |

Monetization-specific patterns (pricing, paywall dismiss, ads placement): [standards/monetization.md](standards/monetization.md).

HARD RULE: "Not now" on any prompt (sign-in, push, rating, paywall, consent) holds for the rest of the session and the prompt returns no sooner than 7 days (paywall) or 30 days (sign-in, push, permission priming) later.

## Account deletion entry point

- Settings → Account → "Delete account": the last row, error colour, reachable in ≤ 2 taps from the Settings root; visible only to signed-in users.
- Flow: what is deleted and what is retained with the legal reason → re-authentication → explicit confirmation → success screen → full logout.
- Never behind support chat or e-mail alone; the public web deletion URL, re-auth and the ≤ 30-day backend window are owned by [standards/security-and-privacy.md](standards/security-and-privacy.md) and [operations/store-compliance.md](operations/store-compliance.md).

## Settings anatomy

| Section (in order) | Rows |
|---|---|
| Sign-in card (guest only) | avatar placeholder + "Sign in" |
| Account (signed-in only) | profile, e-mail, passkeys / password, linked sign-ins, subscription (when purchases exist), devices and sessions |
| Notifications | master toggle aware of the OS state ("Open settings" row when denied), categories: transactional (fixed on), engagement, marketing |
| Appearance | theme (`{{THEME_MODE}}` default; system / light / dark), language, haptics toggle, "Text size" pointer to OS settings |
| Privacy | analytics consent, personalised ads and "Privacy options" (when ads exist), tracking status, data export, consent history |
| Support | help centre, contact (app version + OS prefilled, logs only when the user attaches them), "Rate {{APP_DISPLAY_NAME}}", share, "Show introduction" |
| About | version + build, open-source licences (`showLicensePage`), terms, privacy policy, imprint |
| Danger (last) | sign out, delete account |

- `SettingsScreen` is the Settings type ([standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md)): grouped `AppListTile` rows with a trailing switch or chevron.
- Toggles apply immediately with optimistic update and rollback plus `showAppSnackBar(variant: .error)` on failure; there is no "Save" button.
- Guests see Sign-in card, Appearance, Privacy, Support and About only.

## Anti-patterns

- `PageView` switching shell tabs; `Drawer` on a phone layout.
- `Dismissible` delete without undo; an action only in a long-press menu.
- Primary CTA in the `AppBar`; a destructive row first in a menu.
- Full-screen `AppErrorView` over previously loaded rows; a spinner on offline cold start.
- A login wall on a tab; "Sign in to continue" dialog on first launch.
- Countdown timers on paywalls; pre-checked checkboxes; "Accept all" styled stronger than "Reject".
- "Delete account" only via `mailto:`.
- A Settings "Save" button; a toggle that fails silently.

See also: [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) · [standards/onboarding-and-first-run.md](standards/onboarding-and-first-run.md) · [standards/monetization.md](standards/monetization.md) · [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) · [standards/accessibility.md](standards/accessibility.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md)
