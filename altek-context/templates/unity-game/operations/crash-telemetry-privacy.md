# Crash reporting, telemetry and privacy

How every build captures crashes and hangs, handles debug symbols, gates data collection behind consent and
meets GDPR, COPPA and store privacy duties. Build labels and channels are
[operations/versioning-and-release.md](operations/versioning-and-release.md); the Cloud Diagnostics project
switch is [standards/project-settings.md](standards/project-settings.md).

## 1. One crash reporter

| Reporter | Native crashes | ANR / hangs | Consoles | Requirements | Cost | Pick when |
|---|---|---|---|---|---|---|
| Unity Cloud Diagnostics | yes | ANR on Android 11+ | via the platform vendor | on by default in projects created on 6.2+ | included in Personal, Pro, Enterprise | default for PC and mobile titles |
| Sentry Unity | Windows, macOS, Linux, iOS, Android | app hangs (experimental) | PlayStation, Xbox, Switch | UPM git package; docs cite 4.10.3 (unverified) | SaaS | console builds, IL2CPP line numbers, team already on Sentry |
| Backtrace | iOS, Android, Windows, macOS | mobile hangs, OOM | via vendor servers | Unity 2021.3+, iOS 15+, Android API 21+ | SaaS | mobile OOM tracking is the top need |

HARD RULE: exactly one crash reporter per build. Choosing Sentry or Backtrace switches Cloud Diagnostics crash
and exception reporting off, so two native crash handlers never compete in one process.

- PROJECT_MAP.md records the chosen reporter (row `crash reporter`).
- The reporter starts before `GameBootstrap` builds services: Cloud Diagnostics runs engine-side, Sentry
  initialises itself from its own configuration, and a manually started reporter is the first statement of
  `GameBootstrap.Awake` ([architecture/scene-flow.md](architecture/scene-flow.md) §2).
- Mobile builds capture hangs as well as crashes: Cloud Diagnostics ANR, Sentry app-hang or Backtrace hang
  tracking.
- The Editor never reports. Development-flavour builds report under environment `development`, release
  candidates under `production`; the build label tells candidates apart.
- Triage: a crash group that is new in the current release and reaches 0.1 % of its sessions blocks the next
  promotion (kit heuristic).

## 2. Symbols and release tags

Every release candidate uploads its debug symbols in the CI job that built it; a candidate without uploaded
symbols is not promotable.

| Target | Symbol artifact |
|---|---|
| Android (IL2CPP) | `*.symbols.zip` from the Android build (debug symbols enabled in the Android Build Profile) |
| iOS | `*.dSYM` of `UnityFramework` and the app target, from the Xcode archive |
| Windows, macOS, Linux (IL2CPP) | `<Product>_BackUpThisFolder_ButDontShipItWithYourGame/` beside the player |
| Burst code, any target | `<Product>_BurstDebugInformation_DoNotShip/` beside the player |
| Consoles | the platform SDK symbol package, through the reporter's console integration |

HARD RULE: the `_ButDontShipItWithYourGame` and `_DoNotShip` folders never enter a shipped package, depot or
store upload; they go to the reporter's symbol store and to the CI archive of that build label.

- Symbols stay available for every build label that is live on a channel or still installable from a store.
- The reporter's release field is the build label; Cloud Diagnostics, which has no release field, receives it
  through `CrashReportHandler.SetUserMetadata("build", label)` (API name unverified).

## 3. No personal data in reports

HARD RULE: crash reports, breadcrumbs, log lines and telemetry parameters carry no personal data — no email,
real or account name, platform account id, location, chat or other player-typed text.

- Player identity in reports is a random install id: a GUID created at first launch and kept in the local
  device settings. `SystemInfo.deviceUniqueIdentifier` is never a telemetry id.
- Sentry: `SendDefaultPii` stays off and a before-send hook drops every field listed above. Backtrace and
  Cloud Diagnostics: the rule covers every attribute or metadata key the game adds.
- Release builds never interpolate player-typed text into `Debug.Log*` calls — they log the entity id.

## 4. Consent before collection

| Order (first launch, and again after a privacy-policy version bump) | Rule |
|---|---|
| 1. Crash reporting | runs from boot in the §3 configuration — the only collection before the consent answer (kit rule) |
| 2. Age screen | when the audience can include children under 13: a neutral age question before any other SDK starts |
| 3. Consent screen | one toggle per purpose (analytics, personalised ads); nothing pre-ticked; declining takes one tap |
| 4. ATT prompt (iOS) | only when the game tracks; after the consent screen, before any ads or attribution SDK starts |
| 5. SDK start | each SDK starts for the purposes granted, from the consent handler only |

HARD RULE: no analytics, advertising or attribution SDK initialises and no event is recorded before
`IConsentService` reports that purpose as granted.

- `AppFlow` enters its consent state before the main menu while `IConsentService.HasAnswered` is false.
- Settings shows the same toggles at all times, next to the privacy-policy URL and a "delete my data"
  action; withdrawing a purpose stops its collection immediately.
- The consent record lives in the local device settings with the policy version and UTC time.

```csharp
using System;

namespace {{ROOT_NAMESPACE}}.Core
{
    public enum ConsentPurpose { Analytics, PersonalizedAds }

    public readonly struct ConsentRecord
    {
        public readonly int PolicyVersion;    // bumped policy version => the consent screen shows again
        public readonly bool Analytics;
        public readonly bool PersonalizedAds;
        public readonly bool IsUnder13;       // age-screen answer; the COPPA row of §5 applies
        public readonly DateTime DecidedUtc;

        public ConsentRecord(int policyVersion, bool analytics, bool personalizedAds, bool isUnder13,
                             DateTime decidedUtc)
            => (PolicyVersion, Analytics, PersonalizedAds, IsUnder13, DecidedUtc)
               = (policyVersion, analytics, personalizedAds, isUnder13, decidedUtc);
    }

    public interface IConsentService
    {
        bool HasAnswered { get; }                  // false => AppFlow shows the consent screen
        bool IsGranted(ConsentPurpose purpose);
        void Record(ConsentRecord record);         // persists locally, then raises Changed
        event Action<ConsentRecord> Changed;       // the only place SDK adapters start or stop collection
    }
}
```

<!-- IF:unity.ugs.analytics -->
- Unity Analytics 6.3 (`com.unity.services.analytics`) collects nothing until `StartDataCollection()`, which
  only the consent adapter calls; withdrawal calls `StopDataCollection()` and "delete my data" calls
  `RequestDataDeletion()`. The developer is the data controller; Unity retains analytics data for 13 months.
- Unity does not treat custom event parameters as personal data, so §3 is enforced by the event catalog of
  [operations/live-ops.md](operations/live-ops.md).
<!-- /IF -->

## 5. Regulations and store declarations

| Regime | Applies when | Duty |
|---|---|---|
| GDPR | any player in the EU/EEA | opt-in before analytics and personalised ads (§4); privacy-policy URL in game and on the store page; a working deletion path |
| COPPA | the audience can include children under 13 | verifiable parental consent before any collection from under-13 players; without it every purpose stays off for them |

<!-- IF:unity.platform.mobile -->
| Store duty | Rule |
|---|---|
| Apple ATT (iOS 14.5+) | `NSUserTrackingUsageDescription` and the prompt before any tracking or IDFA read; no gating, no incentive, no fingerprinting |
| Apple privacy manifest | `PrivacyInfo.xcprivacy` for the app and every SDK, re-checked in each release |
| Google Play Data safety | form updated in the release that adds an SDK or a collected data type |

HARD RULE: on iOS the IDFA is never read and no tracking SDK starts before `ATTrackingManager` returns
`authorized`; declining changes nothing in gameplay or rewards.

- A third-party SDK's collection counts as the game's own: its data use is declared before the SDK ships.
- Store rules beyond privacy: target API and 16 KB pages [platforms/mobile.md](platforms/mobile.md) §5;
  app size limits [standards/build-size-and-startup.md](standards/build-size-and-startup.md) §1.
<!-- /IF -->

## Anti-patterns

- `StartDataCollection()` in `Awake`, `Start` or bootstrap code — call it from the consent handler only.
- Two crash-reporter packages in `Packages/manifest.json`, or Sentry/Backtrace with Cloud Diagnostics crash
  reporting still on — keep exactly one reporter.
- `SystemInfo.deviceUniqueIdentifier` as a user id in any SDK — use the random install id.
- `Debug.Log($"…{playerName}…")` or chat text in a log line — log the entity id.
- A release job without a symbol-upload step, or `_DoNotShip` / `_ButDontShipItWithYourGame` inside a depot
  or store upload — archive them, never ship them.
- An ads or attribution SDK initialised before the ATT answer; a reward for allowing tracking.
- Pre-ticked consent toggles, or consent offered only in a first-launch dialog with no Settings entry.

## Sources

- Unity — Cloud Diagnostics — https://docs.unity.com/en-us/cloud/developer-data/diagnostics
- Sentry — Unity SDK — https://docs.sentry.io/platforms/unity/
- Sauce Labs Backtrace — Unity SDK setup — https://docs.saucelabs.com/error-reporting/platform-integrations/unity/setup/
- Unity — Analytics privacy overview — https://docs.unity.com/ugs/en-us/manual/analytics/manual/privacy-overview
- Apple — User privacy and data use (ATT) — https://developer.apple.com/app-store/user-privacy-and-data-use/
- Unity — Gaming Services pricing — https://unity.com/products/gaming-services/pricing

See also: [operations/versioning-and-release.md](operations/versioning-and-release.md) ·
[operations/ci-pipeline.md](operations/ci-pipeline.md) ·
[standards/project-settings.md](standards/project-settings.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md) · [development/ai-rules.md](development/ai-rules.md)
