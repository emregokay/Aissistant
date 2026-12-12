# Monetization

How {{APP_DISPLAY_NAME}} monetizes without failing review or losing trust. Consent storage and ATT are owned by
[standards/security-and-privacy.md](standards/security-and-privacy.md); the store policy table by [operations/store-compliance.md](operations/store-compliance.md).
<!-- IF:mobile.iap -->
Purchases: products and server-issued entitlements, the purchase lifecycle, restore and grace periods, paywall anatomy.
<!-- /IF -->
<!-- IF:mobile.ads -->
Ads: consent-gated placements and frequency caps.
<!-- /IF -->

<!-- IF:mobile.iap -->
## Products and entitlements

| Item | Rule |
|---|---|
| Package | in_app_purchase 3.3.1 (date unverified): StoreKit 2 on iOS, Play Billing ≥ 8 on Android (mandatory since 2026-08-31, extension to 2026-11-01); CI prints the bundled billing version on every release. Alternative: purchases_flutter 10.14.0 (date unverified) when a managed entitlement backend is acceptable — one of the two, never both |
| Catalog | product ids `{{APP_ID}}.<tier>.<period>` (`.pro.monthly`, `.pro.yearly`, `.credits.100`); identical on both stores; mirrored in `ProductIds` (`lib/features/purchases/domain/product_ids.dart`) and in the server catalog |
| Entitlement | sealed `Entitlement` fetched from `GET {{API_VERSION_PREFIX}}/me/entitlements`: `Free` · `Active(tier, renewsAt, willRenew)` · `GracePeriod(tier, until)` · `BillingRetry(tier)` · `Expired(tier)` · `Revoked` |
| Source of truth | the server verifies via App Store Server API (JWS transactions) + App Store Server Notifications v2, Play Developer API + Real-Time Developer Notifications; the client never derives access from `PurchaseDetails.status` |
| Offline | last `Entitlement` cached in `PrefsStore` for 24 h; `GracePeriod` and `BillingRetry` keep access; `Expired`/`Revoked` apply on the next online fetch |
| Listener | `PurchasesRepository` subscribes to `InAppPurchase.instance.purchaseStream` once for the app lifetime, after `authResolved` ([architecture/app-startup.md](architecture/app-startup.md)) |

| Step | Client | Server |
|---|---|---|
| 1 | `queryProductDetails(ProductIds.all)`; render `ProductDetails.price` / `currencyCode` from the store — never a hardcoded price | catalog |
| 2 | `buyNonConsumable` / `buyConsumable(PurchaseParam(applicationUserName: hashedUserId))` | — |
| 3 | `purchased` / `restored` → `POST /purchases/verify {platform, productId, verificationData}` | verifies, grants, returns `Entitlement` |
| 4 | 2xx → `completePurchase(details)`; 5xx or offline → retry 1 s / 2 s / 4 s … ≤ 60 s while `pendingCompletePurchase` stays true | idempotent on transaction id |
| 5 | `pending` (slow payment) → "Payment pending" row, no access | RTDN completes |
| 6 | `error` → `IAPError` mapped to `ServerFailure(code: 'STORE_<IAPError.code>')` — one of the nine core leaves, no `PurchaseFailure` type ([standards/error-handling.md](standards/error-handling.md)); `cancelled` is silent, `paymentInvalid`/`storeUnavailable` → `showAppSnackBar(variant: .error)` | — |

```dart
// lib/features/purchases/data/repositories/purchases_repository_impl.dart — verify, then complete
Future<void> _onUpdates(List<PurchaseDetails> updates) async {
  for (final p in updates) {
    switch (p.status) {
      case PurchaseStatus.purchased || PurchaseStatus.restored:
        final result = await _remote.verify(platform: _platform, productId: p.productID,
            payload: p.verificationData.serverVerificationData);
        switch (result) {
          case Ok(:final value): _entitlement.value = value;            // server-issued Entitlement
            if (p.pendingCompletePurchase) await _iap.completePurchase(p);
          case Err(:final failure): _retryQueue.add(p, failure);          // never complete on failure
        }
      case PurchaseStatus.pending: _pending.add(p.productID);
      case PurchaseStatus.error: _failures.add(ServerFailure(code: 'STORE_${p.error!.code}'));
      case PurchaseStatus.canceled: break;
    }
  }
}
```

HARD RULE: access to paid content is granted only from a server-issued `Entitlement`; `PurchaseDetails.status == purchased` alone unlocks nothing.
HARD RULE: `completePurchase()` runs only after the verify call returns 2xx, and every `purchased` / `restored` detail is completed in the same session (Android auto-refunds unacknowledged purchases after 3 days).

## Restore, grace and cancellation

- "Restore purchases" appears on the paywall footer and in Settings → Account → Subscription; `restorePurchases()` feeds each `restored` detail through step 3. Consumables are ledgered server-side because restore never returns them.
- `GracePeriod` / `BillingRetry`: a non-blocking in-app banner "Update your payment method" ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)) with `url_launcher` to `https://apps.apple.com/account/subscriptions` or `https://play.google.com/store/account/subscriptions`; access continues.
- Cancel and manage open the store subscription page; the app never implements its own cancel, pause or downgrade dialog.
- Upgrade / downgrade go through store proration (`changeSubscriptionParam` on Android, subscription groups on iOS); the server decides the effective date and the client re-fetches.
- Refund or chargeback → RTDN / Notifications v2 → `Revoked`; the UI drops access on the next fetch with neutral copy.

## Paywall anatomy

| Element | Rule |
|---|---|
| Dismiss | visible "X" ≥ 44 pt in the top corner from the first frame; system back and swipe also close |
| Plans | ≤ 3 cards; full price per billing period from the store ("€39.99 / year"); a per-month equivalent only as smaller secondary text |
| Disclosure | trial length, conversion date and post-trial price, "renews automatically until cancelled", cancel path — all on the plan card, above the fold |
| Default | the plan most users pick is preselected and labelled; never the most expensive by default |
| Footer | Terms · Privacy · Restore purchases |
| Depth | ≤ 1 screen between tap-to-subscribe and the store sheet |
| Benefits | ≤ 5 concrete lines; no "unlock everything" |
| Trigger | a value moment (an attempt at a gated action); ≤ 1 auto-shown paywall per session; never at cold start of the first session; "Not now" honoured for 7 days |
| Testing | StoreKit configuration file + Play licence testers; Patrol flow purchase → verify (fake server) → unlock ([development/testing.md](development/testing.md)) |

HARD RULE: the paywall shows price, billing period, auto-renewal statement, trial length with conversion date and a dismiss control ≥ 44 pt before any purchase button is enabled.
<!-- /IF -->

<!-- IF:mobile.ads -->
## Ads

| Item | Rule |
|---|---|
| SDK | google_mobile_ads (version unverified) behind `AdsService` in `lib/core/platform/ads_service.dart`; features render `AppAdSlot` (catalog row: [standards/component-system.md](standards/component-system.md)) and never import the SDK |
| Consent order | `ConsentInformation.instance.requestConsentInfoUpdate()` → `ConsentForm.loadAndShowConsentFormIfRequired()` → `canRequestAds()` is `true` → `MobileAds.instance.initialize()`; UMP is the Google-certified CMP required for EEA/UK/CH since 2024-01-16 |
| Privacy options | Settings → Privacy → "Privacy options" row whenever `privacyOptionsRequirementStatus == required` → `showPrivacyOptionsForm` |
| Tracking | iOS ATT before the first ad request, after the explainer; denied → non-personalised requests only |
| Minors | age gate says minor → `tagForUnderAgeOfConsent(true)` and no personalised ads |
| Ad unit ids | debug and staging use Google sample ids with `RequestConfiguration(testDeviceIds:)`; production ids come from `config/prod.json` ([operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md)) |
| Paid users | `Entitlement` other than `Free` → `AdsService.enabled = false`, zero requests |

| Format | Allowed placement | Forbidden |
|---|---|---|
| Anchored adaptive banner | bottom of List screens, outside the scroll tree, above the `NavigationBar`, slot height reserved | Form, Settings, Onboarding, paywall, empty and error states |
| Native | inside feeds every ≥ 8 items, rendered with `AppCard` and an "Ad" label, ≤ 1 per viewport | first list position; unlabeled |
| Interstitial | natural breaks (task completed, return to list); ≥ 90 s apart; ≤ 1 per 3 screen transitions; never in the first 60 s of a session | on launch, on back, on resume, mid-form, on exit |
| Rewarded | explicit "Watch an ad for X" button; reward granted by the server-side verification callback | auto-play; a reward required for core functionality |
| App open | ≤ 1 per cold start, only after `onboardingCompleted`, never when a deep link or push opened the app | first session |

- Preload the next interstitial after showing one; dispose every `BannerAd` in `dispose()`; load retries back off 1 s / 2 s / 4 s … ≤ 60 s.
- Placeholder = an `AppStyle.surface2` box of the reserved size, so a failed load never shifts layout.
- `onPaidEvent` → GA4 `ad_impression` with `ad_platform`, `ad_format`, `value`, `currency`; no user data.

HARD RULE: `MobileAds.instance.initialize()` runs only after `ConsentInformation.instance.canRequestAds()` returns `true`, and `package:google_mobile_ads` is imported only inside `lib/core/platform/ads_service.dart` and `lib/core/widgets/app_ad_slot.dart`.
HARD RULE: an interstitial never shows on launch, on back navigation, on resume, inside a Form or within the first 60 s of a session; two interstitials are ≥ 90 s apart.
<!-- /IF -->

## Forbidden monetization patterns (store policy)

| Pattern | Policy |
|---|---|
| A per-month figure as the primary price of an annual plan | Play Subscriptions policy, Apple 3.1.2 |
| Hidden, delayed or sub-44 pt dismiss on a paywall | Play Subscriptions policy, Apple 3.1.2 |
| Removing previously paid functionality behind a new subscription | Apple 3.1.2 |
| SKU name or CTA implying "free" for a recurring product; a trial that converts without the date shown | Play Subscriptions policy |
| Pre-checked add-ons; a reward for rating, sharing or enabling push | Apple 3.3.10, Play |

<!-- IF:mobile.ads -->
- Ads styled as content without an "Ad" label, or placed under a control during a tap — Play Ads policy.
- Content or rewards gated on the ATT or consent answer — Apple 5.1.2, Google EU User Consent Policy.
<!-- /IF -->

General UX dark patterns are catalogued in [standards/consumer-ux-conventions.md](standards/consumer-ux-conventions.md).

## Anti-patterns

<!-- IF:mobile.iap -->
- `if (purchase.status == PurchaseStatus.purchased) unlock()` with no server response.
- `completePurchase(` before the verify call; `pendingCompletePurchase` ignored.
- `'$4.99'` or any literal price string instead of `ProductDetails.price`.
- Both `in_app_purchase` and `purchases_flutter` in `pubspec.yaml`.
- A paywall `Scaffold` whose close button appears after a delay or only on the last card.
<!-- /IF -->
<!-- IF:mobile.ads -->
- `MobileAds.instance.initialize()` in `main()` or `bootstrap()` before `canRequestAds()`.
- `InterstitialAd.show()` in `initState`, `onPopInvokedWithResult` or `AppLifecycleListener.onResume`.
- `import 'package:google_mobile_ads/...'` under `lib/features/`.
- A `BannerAd` inside a `CustomScrollView` sliver without a reserved height.
<!-- /IF -->

See also: [operations/store-compliance.md](operations/store-compliance.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md) · [standards/consumer-ux-conventions.md](standards/consumer-ux-conventions.md) · [standards/growth-and-engagement.md](standards/growth-and-engagement.md) · [standards/error-handling.md](standards/error-handling.md) ·
<!-- IF:mobile.analytics -->
[standards/analytics-and-consent.md](standards/analytics-and-consent.md) ·
<!-- /IF -->
[standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)
