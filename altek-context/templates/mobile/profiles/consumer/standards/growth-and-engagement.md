# Growth & Engagement

Rules for the loops that bring users back to {{APP_DISPLAY_NAME}} without burning trust: the rating prompt, sharing
and share links, referrals, re-engagement push and remote-config flags with experiment hygiene. Push transport, event
taxonomy and deep-link resolution are owned by their core docs (linked below); this doc owns the policy on top.

## In-app review prompt

| Rule | Value |
|---|---|
| Package | in_app_review (version unverified); `isAvailable()` first; the call is a hint — the OS may show nothing |
| Trigger | only `ReviewGate.onSuccessMoment()` after a completed value action (order placed, task finished, 3rd item saved) |
| Eligibility | `sessionCount ≥ 3` AND `installedAt ≥ 7 days ago` AND `lastReviewAskAt ≥ 120 days ago` AND no error surfaced in the last 60 s AND no sheet or dialog open |
| Caps | ≤ 1 ask per 120 days per install (Apple system cap 3 per 365 days; Play quota undisclosed) |
| Never | from a button, after an error, in the first session, during onboarding, behind a pre-question ("Enjoying the app?") |
| User-initiated | Settings → Support → "Rate {{APP_DISPLAY_NAME}}" → `openStoreListing(appStoreId:)` — never `requestReview()` |
| Storage | `StorageKeys.sessionCount`, `StorageKeys.installedAt`, `StorageKeys.lastReviewAskAt` in `PrefsStore` |

```dart
// lib/core/platform/review_gate.dart — the only caller of requestReview()
final class ReviewGate {
  ReviewGate(this._prefs, this._review, this._clock);
  final PrefsStore _prefs; final InAppReview _review; final DateTime Function() _clock;
  static const minSessions = 3, minDaysSinceInstall = 7, minDaysBetweenAsks = 120;

  Future<void> onSuccessMoment() async {
    final now = _clock();
    final lastAsk = _prefs.getDateTime(StorageKeys.lastReviewAskAt);
    if (_prefs.getInt(StorageKeys.sessionCount) < minSessions) return;
    if (now.difference(_prefs.getDateTime(StorageKeys.installedAt)!).inDays < minDaysSinceInstall) return;
    if (lastAsk != null && now.difference(lastAsk).inDays < minDaysBetweenAsks) return;
    if (!await _review.isAvailable()) return;
    await _prefs.setDateTime(StorageKeys.lastReviewAskAt, now);   // count the ask even if the OS shows nothing
    await _review.requestReview();
  }
}
```

HARD RULE: `InAppReview.requestReview()` is called only from `lib/core/platform/review_gate.dart`, never from a button, a dialog or within 60 s of a displayed error.

## Share and share links

| Item | Rule |
|---|---|
| API | share_plus 13.3.1 (2026, date unverified): `SharePlus.instance.share(ShareParams(uri:, subject:, sharePositionOrigin:))`; origin rect always set (iPad popover) |
| URL | `https://{{DEEP_LINK_HOST}}/<resource>/<id>` — a Universal/App Link the router already resolves; the web page serves non-installed users |
| Builder | one `ShareLinkBuilder` in `lib/core/platform/share_links.dart`; features never concatenate URLs |
| Params | `utm_source=app&utm_medium=share&utm_campaign=<surface>`; no user id, token, session key or PII |
| Payload | subject + one sentence + link; preview from the server's Open Graph tags, no attached images except user media |
| Result | `ShareResult.status == success` → `showAppSnackBar(context, l10n.shared, variant: .success)`; `dismissed` is silent |
| Routing | the receiving side is the normal deep-link path ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)) |

HARD RULE: share URLs are built only by `ShareLinkBuilder` and carry no identifier other than the shared resource id.

## Referral

- Referral code: server-issued, 6–8 uppercase letters and digits without `O 0 I 1`; invite link `https://{{DEEP_LINK_HOST}}/invite/<code>` resolves to the sign-in sheet with the code prefilled.
- Deferred deep links (install → first open carries the code) need an attribution SDK (Branch or AppsFlyer OneLink, versions unverified) behind `AttributionService`; Firebase Dynamic Links shut down 2025-08-25 and is never referenced.
- Without an SDK: an "Invite code" field on the sign-in sheet; clipboard is read only after the user taps "Paste".
- Rewards are granted server-side after the referee's qualifying action; the client only renders `ReferralStatus`.
- Contacts are read only after the "Invite friends" tap (priming in [standards/onboarding-and-first-run.md](standards/onboarding-and-first-run.md)); invitations are sent by the OS share sheet, never by the app in bulk.
- No reward for rating, sharing or enabling push (Apple 3.3.10) — [standards/consumer-ux-conventions.md](standards/consumer-ux-conventions.md).

<!-- IF:mobile.push -->
## Re-engagement push

| Rule | Value |
|---|---|
| Categories | `transactional` (order, security, reply) · engagement = the `reminders` + `social` channels (digest, reminders, new content) · `marketing` — channel ids are owned by the push doc; separate server opt-ins |
| Opt-in | `reminders` / `social` on after the priming sheet; `marketing` OFF by default, toggled in Settings → Notifications; all enforced server-side |
| Frequency cap | engagement + marketing ≤ 1 per day and ≤ 3 per week per user; transactional uncapped |
| Quiet hours | 22:00–08:00 in the user's local time for engagement + marketing; delayed, not dropped |
| Churn nudges | ≤ 1 "we miss you" per 30 days; stop after 2 unopened |
| Content | every push deep-links to the exact content (`data['route']`); generic "open the app" pushes are forbidden |
| Measurement | delivered / opened / converted via the push analytics contract |

Token lifecycle, permission timing and payload → route: [standards/push-notifications.md](standards/push-notifications.md).

HARD RULE: `engagement` and `marketing` pushes go only to users with the matching opt-in and never exceed 1 per day or 3 per week; `transactional` is the only category without a cap.
<!-- /IF -->

## Remote-config flags and A/B hygiene

| Rule | Value |
|---|---|
| Facade | `FeatureFlags` in `lib/core/platform/feature_flags.dart` (firebase_remote_config, version unverified, or own `GET /config`); features call `flags.isEnabled(Flag.newCheckout)`, never the SDK |
| Keys | `Flag` enum; remote key snake_case ≤ 40 chars `<area>_<feature>`; bool or a ≤ 5-value enum; one compiled-in default per flag = current shipped behaviour |
| Fetch | cached values at startup; minimum fetch interval 12 h in prod, 0 in dev; activation on next cold start, except kill switches which activate immediately |
| Kill switches | `<area>_enabled` for every network-dependent feature and every third-party SDK |
| Experiments | ≤ 1 per surface at a time; sticky assignment by hashed install id; variant logged as user property `exp_<name>`; primary metric, sample size and stop date (≤ 90 days) written in `docs/experiments/<name>.md` before launch |
| Cleanup | a flag at 100 % for ≥ 90 days is removed in the next release; its enum member is `@Deprecated('remove in <version>')` meanwhile |
| Out of scope | consent, legal copy, pricing disclosures, permission flows, the account-deletion path and store-review builds are never behind a flag or experiment |

```dart
// lib/core/platform/feature_flags.dart — contract
enum Flag { newCheckout('checkout_v2', false), referralsEnabled('referrals_enabled', true);
  const Flag(this.key, this.defaultValue); final String key; final bool defaultValue; }

abstract interface class FeatureFlags {
  bool isEnabled(Flag flag);                       // remote value if activated, else flag.defaultValue
  String variant(String experiment);               // 'control' when unassigned or offline
  Future<void> fetchAndActivateKillSwitches();     // called on resume, ≤ once per 15 min
}
```

HARD RULE: every `Flag` has a compiled-in default and the app behaves correctly with remote config unreachable; no flag or experiment changes consent, legal text, a paywall disclosure or the account-deletion path.

## Anti-patterns

- `requestReview()` outside `review_gate.dart`; `showAppDialog(... "Do you like the app?")`.
- `Share.share('https://...' + id)` string concatenation; a share URL containing `userId=` or `token=`.
- `firebase_dynamic_links` or `uni_links` in `pubspec.yaml`.
- `FirebaseRemoteConfig.instance.getBool(` inside `lib/features/`.
- A `Flag` without `defaultValue`; `Flag.consentBanner`, `Flag.deleteAccountEnabled`.
- A push payload without `data['route']`; a marketing push to a user whose toggle is off.
- "Share to unlock", "Rate us to continue", "Enable notifications to get your reward".

See also: [standards/onboarding-and-first-run.md](standards/onboarding-and-first-run.md) · [standards/consumer-ux-conventions.md](standards/consumer-ux-conventions.md) · [standards/store-presence-and-aso.md](standards/store-presence-and-aso.md) · [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) ·
<!-- IF:mobile.push -->
[standards/push-notifications.md](standards/push-notifications.md) ·
<!-- /IF -->
<!-- IF:mobile.analytics -->
[standards/analytics-and-consent.md](standards/analytics-and-consent.md) ·
<!-- /IF -->
[standards/security-and-privacy.md](standards/security-and-privacy.md)
