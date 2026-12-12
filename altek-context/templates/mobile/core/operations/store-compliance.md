# Store Compliance

What App Store Review and Google Play policy demand of `{{APP_DISPLAY_NAME}}` before and at submission, with the
in-app artifact that satisfies each item. This doc owns the policy table, metadata basics, the review package and
the rejection checklist; the controls themselves (deletion flow, consent, privacy manifest, native config) live
with their owners and are linked.

## 1. Policy table

| Obligation | App Store | Google Play | In-app artifact / rule |
|---|---|---|---|
| Account deletion | 5.1.1(v): in-app deletion when accounts can be created | in-app path AND public web deletion URL in Data safety (enforced since 2024-05-31) | Settings → Account → Delete, re-auth + 2-step confirm; backend hard-deletes ≤ 30 days; URL `https://{{DEEP_LINK_HOST}}/account/delete` returns 200 ([standards/security-and-privacy.md](standards/security-and-privacy.md)) |
| Privacy declarations | App Privacy labels + `PrivacyInfo.xcprivacy` (enforced since 2024-05-01) | Data safety form (every type leaving the device, SDKs included) | both generated from `docs/data-inventory.md` in the release PR; manifest config: [operations/platform-config.md](operations/platform-config.md) |
| Tracking | 5.1.2(i): ATT before any cross-app tracking; no gating on the answer | Ads ID declaration in Data safety; EEA consent via certified CMP | ATT policy: [standards/security-and-privacy.md](standards/security-and-privacy.md); consent gate in code: the analytics doc (when present); `NSUserTrackingUsageDescription` only when tracking exists |
| Third-party login | 4.8: Sign in with Apple (or equivalent) whenever a social login sets up the primary account | — | same screen, same prominence; exempt: company-owned auth only, enterprise/education SSO |
| Review access | 2.1: demo credentials in App Review notes; no placeholder content | "App access" instructions in Play Console | §3 review package |
| Toolchain | Xcode 26 + iOS 26 SDK for every upload (since 2026-04-28); UIScene lifecycle before Xcode 27 | `targetSdk` 36 for new apps/updates (since 2026-08-31, extension to 2026-11-01); existing apps ≥ 35 to stay visible | values and manifests: [operations/platform-config.md](operations/platform-config.md) |
| 16 KB page size | — | required for new apps/updates targeting 35+ (since 2025-11-01); every update from 2027-02-01 | `zipalign -P 16` gate: [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) |
| Encryption export | `ITSAppUsesNonExemptEncryption` in `Info.plist`; annual self-classification report when non-exempt | — | `false` when the app uses only HTTPS/OS crypto; `true` + report when it ships its own crypto (SQLCipher counts — legal review) |
| Age rating | questionnaire answers mandatory since 2026-01-31 | IARC questionnaire | re-answered when UGC, chat, purchases or ads are added |
| Permissions | 5.1.1: minimal, purpose explained, no gating | "deceptive permission" and sensitive-permission declarations (SMS, call log, location background, `MANAGE_EXTERNAL_STORAGE`) | just-in-time requests with explainer ([standards/platform-integration.md](standards/platform-integration.md)); background location needs a video + declaration form |
| Completeness | 2.1: no crashes, no dead links, no "coming soon" | broken-functionality policy | support URL and privacy policy URL return 200; feature flags default on for reviewers |
| Minimum functionality | 4.2: no web-clipping/thin wrappers; 2.3.1: no hidden features | repetitive-content policy | WebView only for first-party help/legal pages |
<!-- IF:mobile.iap -->
| Purchases | 3.1.1 IAP for digital goods; 3.1.2 subscription disclosures; restore button | Play Billing Library ≥ 8 (since 2026-08-31); subscription policy | paywall shows price, period, renewal, trial end and cancel path; server-side verification |
<!-- /IF -->
<!-- IF:mobile.profile=enterprise -->
| Private distribution | Custom Apps (Apple Business Manager): full review, free only, Organization ID targeting | managed Google Play private app (≤ 1 000 org IDs); exempt from target-API deadlines; never convertible to public | private edition uses its own `{{APP_ID}}` suffix |
<!-- /IF -->

HARD RULE: a build that lets a user create an account is never submitted without the in-app account deletion
flow, the public deletion URL and matching answers in App Privacy and Data safety.

HARD RULE: adding or removing an SDK, a permission or a collected data type updates `docs/data-inventory.md`,
App Privacy labels, Data safety and `PrivacyInfo.xcprivacy` in the same release PR; a mismatch blocks the tag.

<!-- IF:auth.oauth -->
HARD RULE: when any third-party social login appears on a sign-in screen, Sign in with Apple appears on the same
screen with equal prominence ([standards/session-and-auth.md](standards/session-and-auth.md)).
<!-- /IF -->

## 2. Metadata basics (`fastlane/metadata`, versioned)

| Field | App Store | Google Play | Rule |
|---|---|---|---|
| Name | ≤ 30 chars | ≤ 30 chars | `{{APP_DISPLAY_NAME}}`; no keyword stuffing, no "free", no competitor names |
| Subtitle / short description | subtitle ≤ 30 | short description ≤ 80 | one benefit sentence |
| Description | ≤ 4 000 | ≤ 4 000 | first 3 lines carry the value; no pricing promises, no OS-specific words on the other store |
| Keywords | ≤ 100 chars, comma-separated | (indexed from description) | no app name repetition |
| Release notes | ≤ 4 000 | ≤ 500 | from `CHANGELOG.md` ([operations/ci-cd-and-release.md](operations/ci-cd-and-release.md)); user-facing, every supported locale |
| Screenshots | every device class the app runs on (iPhone, iPad when `TARGETED_DEVICE_FAMILY` includes 2) | phone, 7" and 10" tablet when tablets are supported; large-screen and foldable (unfolded) shots for the Play large-screen quality tier | regenerated when UI changed (2.3); real content, no placeholder data; same locale as the listing; tablet/foldable layouts per [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) |
| URLs | support, privacy policy, marketing | privacy policy, deletion URL | each returns HTTP 200 on the release day; checked by `tool/release_links.sh` |
| Category / rating | primary + secondary; age questionnaire | category; IARC; target audience | changes re-reviewed by legal when the audience includes children |
<!-- IF:mobile.profile=consumer -->
Listing copy, localization and review replies: [standards/store-presence-and-aso.md](standards/store-presence-and-aso.md);
paywall and purchase rules: [standards/monetization.md](standards/monetization.md).
<!-- /IF -->

## 3. Review package (`docs/release/review-notes.md`, pasted into App Review notes and Play "App access")

| Item | Rule |
|---|---|
| Demo account | prod-flavor account per role, password rotated per release, never a real customer; works without SMS/email access |
| Gated features | how to reach every role-gated or location-gated screen; test coordinates when location matters |
| Hardware / codes | sample barcode/NFC payload images, test card numbers for sandbox purchases |
| Back-end state | reviewers hit production: seed demo data before submission; no "staging-only" features |
| Attachments | video when a flow needs a physical device, MDM or a second user |
| Contact | engineer on call during review with a 2 h response target |

HARD RULE: every submission carries working review credentials for a prod-flavor account covering every role,
and the reviewed build contains no placeholder text, lorem ipsum, "coming soon" screen or dead link.

## 4. Rejection checklist (run before every tag)

| Guideline / policy | Symptom | Check |
|---|---|---|
| App Store 2.1 (> 40 % of unresolved rejections) | crash on launch, demo login fails, config missing | Patrol smoke on the release build; review-notes credentials verified on the day |
| App Store 2.3 | screenshots or description differ from the app | screenshot set regenerated after UI changes |
| App Store 5.1.1 / Play Data safety | privacy policy missing a data type; label mismatch | inventory diff against `PrivacyInfo.xcprivacy` and Data safety export |
| App Store 5.1.2 | tracking without ATT; ATT prompt without a reason | `NSUserTrackingUsageDescription` present iff ATT is called |
| App Store 4.8 | social login without Sign in with Apple | sign-in screen audit |
| App Store 4.2 / 2.3.1 | thin WebView app; hidden feature flags | feature flags documented in review notes |
| ITMS-90725 / ITMS-91053 | wrong SDK; missing privacy manifest or required-reason entries | release job on Xcode 26; privacy report in `xcodebuild -exportArchive` |
| Play target API / 16 KB | upload rejected or blocked for new users | `targetSdk` and `zipalign -P 16` gates |
| Play permissions | sensitive permission without declaration form | manifest diff on every release PR |
| Play Billing | library < 8 | plugin version check in the release PR |
| Both: broken links | support/privacy URL 404 | `tool/release_links.sh` |

## Anti-patterns

- Account deletion that only deactivates, or that is "email support@…".
- `NSUserTrackingUsageDescription` present while no SDK tracks; ATT requested at launch.
- Social login buttons without Sign in with Apple; Sign in with Apple hidden behind "More options".
- Review notes without credentials; demo account on staging while reviewers run the prod build.
- Screenshots from the previous design; "beta", "test" or "lorem ipsum" visible in a submitted build.
- `ITSAppUsesNonExemptEncryption = false` while shipping SQLCipher without a legal decision.
- Privacy label updated "next release" after adding an analytics SDK.

See also: [standards/security-and-privacy.md](standards/security-and-privacy.md) · [standards/platform-integration.md](standards/platform-integration.md) · [operations/platform-config.md](operations/platform-config.md) · [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) · [development/feature-checklist.md](development/feature-checklist.md)
