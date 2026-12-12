# Onboarding & First Run

Rules for the first 60 seconds of {{APP_DISPLAY_NAME}}: the value pager, the first-run flag, delayed sign-in and
permission priming. The Onboarding screen type (pager anatomy) is owned by
[standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md), the startup decision table by
[architecture/app-startup.md](architecture/app-startup.md), the OS permission state machine by
[standards/platform-integration.md](standards/platform-integration.md). This doc owns what the pager says, when it ends,
and when the user is first asked for an account or a permission.

## First-run contract

| Item | Rule |
|---|---|
| Entry | `StartupGate` routes to `OnboardingRoute` while `StorageKeys.onboardingCompleted` (`PrefsStore`) is `false` |
| Length | ≤ 3 pages in one `PageView`; a fourth page is a feature tour, not onboarding |
| Skip | "Skip" visible on every page (top-end, `AppButton.text`); Skip == completed, same flag, same event |
| Network | zero HTTP requests during onboarding; content = bundled assets + `AppLocalizations` strings |
| Legal | no licence or terms paragraphs; one "By continuing you accept Terms · Privacy" link line under the final CTA only |
| Completion | `OnboardingState.complete()` writes the flag once, before the first navigation away; an app update never re-shows the pager |
| Replay | Settings → Support → "Show introduction" opens the pager in `replay: true` mode, which never writes the flag |
| Budget | first page interactive ≤ 1 s after first frame ([standards/performance-budgets.md](standards/performance-budgets.md)) |
| Data | `const List<OnboardingPageUiModel>` in `lib/features/onboarding/presentation/models/onboarding_page_ui_model.dart` |

```dart
// lib/features/onboarding/domain/onboarding_state.dart — router-guard input (Listenable), one writer
final class OnboardingState extends ChangeNotifier {
  OnboardingState(this._prefs) : _completed = _prefs.getBool(StorageKeys.onboardingCompleted) ?? false;
  final PrefsStore _prefs;
  bool _completed;
  bool get completed => _completed;

  Future<void> complete() async {
    if (_completed) return;                 // idempotent: Skip and the last CTA both land here
    _completed = true;
    notifyListeners();                      // RouteGuard.refresh re-evaluates → HomeRoute allowed
    await _prefs.setBool(StorageKeys.onboardingCompleted, true);
  }
}
```

HARD RULE: the onboarding pager has at most 3 pages and every page shows "Skip"; Skip and the final CTA both call `OnboardingState.complete()`, the only writer of `StorageKeys.onboardingCompleted`.
HARD RULE: no HTTP request, no OS permission prompt and no account form appears before `onboardingCompleted` is `true`.

## Value-first pages

- One page = one benefit: headline ≤ 8 words, body ≤ 2 lines, one illustration. No feature lists, no "Welcome to {{APP_DISPLAY_NAME}}" page, no team story.
- The final CTA names the first real action ("Start scanning", "Browse plans"); "Get started" is the fallback only when no concrete verb exists.
- Illustrations: bundled WebP ≤ 100 KB each (or SVG within the asset doc's size cap), light + dark variants, referenced through `AppAssets` ([standards/images-and-assets.md](standards/images-and-assets.md)).
- Pager motion uses the standard page transition tokens; no auto-advance timer ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)).
- All copy through `AppLocalizations`; the pager passes the text-scale 2.0 golden ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)).

## Delayed sign-in

| Moment | Behaviour |
|---|---|
| Pager finished or skipped | `HomeRoute` as guest; no login screen on the path |
| Browse, read, search, compare | allowed as guest, full navigation shell visible |
| First identity action (save, follow, purchase, comment, sync, notification subscription) | sign-in sheet opened per action; the action replays once after sign-in and the user stays on the same screen |
| Account-only destinations (profile, account settings) | guarded by the router; the tab itself renders an `AppEmptyState` with one "Sign in" CTA, never a wall |

<!-- IF:auth.enabled -->
The per-action gate (`AuthGate.require`), `StorageKeys.guestMode` and the `AuthGuest` state are owned by
[standards/session-and-auth.md](standards/session-and-auth.md).
<!-- /IF -->

| Sign-in method (sheet order) | Package | Rule |
|---|---|---|
| Passkey | credential_manager 5.1.0 (maturity unverified) | first when the backend exposes WebAuthn; after the first OTP/password login offer "Create a passkey" exactly once |
| Sign in with Apple | sign_in_with_apple (version unverified) | present on the same sheet whenever any third-party login exists (Guideline 4.8) — policy owned by [operations/store-compliance.md](operations/store-compliance.md) |
| Google | google_sign_in (version unverified) | provider mark, full width, same height as the Apple button |
| Email one-time code | own backend | fallback; 6 digits, 10 min validity, resend cooldown 60 s; no password field on the first sheet |

The sheet is one screen: provider buttons, "or" divider, email field. Name, birth date and preferences are collected
later, in context, never on the sheet ([standards/forms-and-validation.md](standards/forms-and-validation.md)).

HARD RULE: no account is required to reach the core value; the first sign-in prompt appears at the first action that needs identity, never on first launch or at the end of the pager.
HARD RULE: when a Google or other third-party login button renders on iOS, Sign in with Apple renders on the same sheet.

## Permission priming order

Permissions are requested in context, once, after one in-app explainer. The pager itself never prompts.

| Permission | Request moment | Priming |
|---|---|---|
| Notifications | after the user opts into a notification-producing feature (follow, reminder, order placed); never in the pager, never at launch | `PermissionPrimingSheet` ≤ 2 sentences, "Turn on" / "Not now"; iOS `provisional: true` is the first option when quiet delivery fits |
| Location | tap on "Use my location" on the screen that needs it | inline explainer row |
| Camera / Photos | tap on scan or upload | the tap is the prime; no extra sheet |
| Contacts | tap on "Invite friends" | sheet with what is read and that nothing is uploaded without a second confirmation |
| Tracking (ATT) | only if an SDK tracks; after first frame; pre-prompt explainer — owned by [standards/security-and-privacy.md](standards/security-and-privacy.md) | — |

- One priming per permission per install; "Not now" is recorded by `PermissionService.markDeclined` and the sheet is not shown again while `declinedWithin(p, 30 days)` holds; the feature keeps working in its degraded form.
- Max 1 OS prompt per screen visit; two prompts never chain.
- A pager page about a permission is allowed only for the single permission the core value depends on (a navigation app and location); its CTA calls `complete()` first and requests second.
<!-- IF:mobile.push -->
- Push token registration and the `provisional` option: [standards/push-notifications.md](standards/push-notifications.md).
<!-- /IF -->

HARD RULE: a permission is requested only from the screen that uses it, after at most one explainer; the `Blocked` outcome (permanently denied / restricted) leads to an in-app "Open settings" row, never to a re-prompt loop.

<!-- IF:mobile.analytics -->
## Measurement

`tutorial_begin` on the first page shown, `tutorial_complete` on `complete()` with `{skipped: bool, page_index}`,
`sign_in_prompt_shown{trigger}` when the sheet opens, `permission_primed{permission, accepted}` on the priming sheet.
Names and the consent gate: [standards/analytics-and-consent.md](standards/analytics-and-consent.md).
<!-- /IF -->

## Tests

- Widget: every page shows "Skip"; no overflow at text scale 2.0; golden light + dark ([development/testing.md](development/testing.md)).
- Guard: `onboardingCompleted == false` redirects every deep link to `OnboardingRoute` and the link is queued until completion ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)).
- Patrol smoke: fresh install → pager → Skip → Home as guest with a fake `ApiClient` asserting 0 requests.

## Anti-patterns

- `PageView` with more than 3 children in `OnboardingScreen`; a page titled "Welcome".
- `LoginRoute` as the destination after the pager; "Create account" as the first-page CTA.
- `.request()` / `requestPermission(` anywhere under `lib/features/onboarding/`.
- `Future.delayed` as a minimum display time for splash or pager.
- Terms paragraph or a pre-checked consent checkbox on a pager page.
- `onboardingCompleted_v2` — versioning the flag to re-show onboarding after an update.
- A Google button on iOS without Sign in with Apple beside it.
- Collecting name, phone or birth date on the sign-in sheet.

See also: [standards/consumer-ux-conventions.md](standards/consumer-ux-conventions.md) · [standards/growth-and-engagement.md](standards/growth-and-engagement.md) · [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) · [architecture/app-startup.md](architecture/app-startup.md) · [standards/platform-integration.md](standards/platform-integration.md) · [examples/onboarding-flow.md](examples/onboarding-flow.md)
