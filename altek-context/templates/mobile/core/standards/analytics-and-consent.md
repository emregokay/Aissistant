# Analytics and Consent

Product analytics is one facade, one typed tracking plan and one consent gate: `AnalyticsService` in
`lib/core/analytics/` is the only way to emit an event, the sealed `AnalyticsEvent` is the plan, and nothing
leaves the device before consent. firebase_analytics 12.6.0 (~2026-09) is the default sink; vendors swap behind
`AnalyticsSink`, this contract stays. The consent record and ATT policy are owned by
[standards/security-and-privacy.md](standards/security-and-privacy.md); this doc owns the gate in code.

## 1. The facade

```dart
// lib/core/analytics/analytics_service.dart
abstract interface class AnalyticsService {
  void track(AnalyticsEvent event);         // fire-and-forget; silent no-op while the gate is closed; never throws
  void screen(String name);                 // called ONLY by AnalyticsRouteObserver
  Future<void> setUser(String? hashedId);   // SessionManager.hashedUserId; null on logout
  Future<void> setConsent(ConsentState consent);
  Future<void> flush();                     // AppLifecycle.onPause, completes within 2 s
}

// lib/core/analytics/sinks/analytics_sink.dart — implementations under sinks/ are the ONLY files importing a vendor SDK
abstract interface class AnalyticsSink {
  Future<void> setEnabled(bool enabled);
  Future<void> log(String name, Map<String, Object> params);
  Future<void> setUserId(String? id);
  Future<void> setUserProperty(String key, String? value);
  Future<void> reset();                     // consent revoked → resetAnalyticsData()
}
```

HARD RULE: feature, router and service code calls `AnalyticsService` only; `FirebaseAnalytics.instance`,
`logEvent(`, `Mixpanel.`, `Amplitude.` or any vendor import outside `lib/core/analytics/sinks/` is a defect.

- The service never throws and never surfaces: a sink failure is a `fine`-level log, not a snack bar and not a
  crash report ([standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)).
- View models call `track()` after the repository result, not before the request; widgets call it only for pure
  UI intents (tab switch, filter opened) that have no view-model counterpart.

## 2. Event taxonomy

```dart
// lib/core/analytics/analytics_event.dart — the tracking plan; a new event is a new leaf plus a row in docs/tracking-plan.md
sealed class AnalyticsEvent {
  const AnalyticsEvent();
  String get name;                          // snake_case ≤ 40 chars; GA4 recommended names verbatim where one exists
  Map<String, Object> get params;           // ≤ 25 keys, snake_case ≤ 40 chars; String ≤ 100 chars · int · double · bool
}

final class Login extends AnalyticsEvent {  // GA4 recommended
  const Login({required this.method});
  final String method;                      // 'password' · 'apple' · 'google' · 'sso'
  @override String get name => 'login';
  @override Map<String, Object> get params => {'method': method};
}

final class {{RESOURCE_CLASS}}Created extends AnalyticsEvent {  // custom: object_action, past tense
  const {{RESOURCE_CLASS}}Created({required this.source, this.itemCount});
  final String source;                      // an AnalyticsScreen constant, never free text
  final int? itemCount;
  @override String get name => '{{RESOURCE}}_created';
  @override Map<String, Object> get params => {'source': source, if (itemCount != null) 'item_count': itemCount!};
}
```

| Rule | Value |
|---|---|
| Recommended names | `login`, `sign_up`, `search`, `share`, `select_content`, `purchase`, `tutorial_begin`/`tutorial_complete`, `view_item_list` … used verbatim with their documented params |
| Custom names | `object_action`, past tense, ≤ 40 chars, ASCII `[a-z0-9_]`; one event per user intent, not per widget |
| Plan size | ≤ 60 distinct names curated per release (GA4 hard limit 500 per app instance); unused leaves are deleted |
| Params | typed fields on the leaf — no `Map<String, Object?> extra` escape hatch; null and blank values are omitted; `bool` sent as `'true'`/`'false'` by the sink |
| Screen names | `AnalyticsScreen` constants (`'order_list'`, `'order_detail'`), equal to the route `name` |
| List impressions / clicks | `view_item_list` / `select_item` carry `request_id` = `PagedResult.requestId` of the page that rendered the item ([standards/repositories-and-caching.md](standards/repositories-and-caching.md)); the facade drops an impression or click event without it |
| Test | `test/core/analytics/analytics_event_test.dart` asserts the name regex, length caps and param count for every leaf listed in `allEvents` |

<!-- IF:mobile.profile=consumer -->
Consumer-profile leaves in the plan: `TutorialBegin`, `TutorialCompleted{skipped, page_index}`, `SignInPromptShown{trigger}`,
`PermissionPrimed{permission, accepted}` ([standards/onboarding-and-first-run.md](standards/onboarding-and-first-run.md)); GA4 `Share{method, content_type, item_id}`
and user property `exp_<name>` ([standards/growth-and-engagement.md](standards/growth-and-engagement.md)).
<!-- /IF -->
<!-- IF:mobile.ads -->
`AdImpression` from `onPaidEvent` ([standards/monetization.md](standards/monetization.md)) joins the plan.
<!-- /IF -->

## 3. Screen tracking

- `AnalyticsRouteObserver` (owned by [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md))
  is the only caller of `screen()`; it sends `screen_view` with the route `name` or `metadata['screen']`, never
  `state.uri` — paths carry ids and query values.
- Tab switches inside the shell count as screen views; sheets and dialogs do not. The same name within 500 ms
  is deduplicated.
- Vendor automatic screen reporting is off (`FirebaseAutomaticScreenReportingEnabled = false` in `Info.plist`,
  `google_analytics_automatic_screen_reporting_enabled = false` in the manifest): Flutter has one
  Activity/ViewController, so the automatic report is one meaningless screen.

## 4. Consent gate

The `ConsentService` record `{policyVersion, timestamp, choices}` and its storage are owned by
[standards/security-and-privacy.md](standards/security-and-privacy.md). The gate computed from it:

```dart
// lib/core/analytics/collection_gate.dart
bool collectionEnabled({required ConsentState consent, required bool isStaff, required AppEnv env}) =>
    consent.analytics == ConsentDecision.granted && !isStaff && (env.flavor == Flavor.prod || env.analyticsForce);
```

HARD RULE: no analytics event, user property or screen view leaves the device while the gate is closed:
vendor auto-collection is disabled in native config (`FIREBASE_ANALYTICS_COLLECTION_ENABLED = false`,
`firebase_analytics_collection_enabled = false`), `setEnabled(true)` runs only on `granted`, and a `track()` before
the decision is dropped, not queued.

| Transition | Action within 1 s |
|---|---|
| `unknown → granted` | `sink.setEnabled(true)`; Consent Mode `setConsent(analyticsStorageConsentGranted: true, adStorageConsentGranted: false, …)`; `setUser(hashedId)` |
| `granted → denied` | `setEnabled(false)`, `reset()`, purge the offline queue, `setUser(null)` |
| `policyVersion` bump | gate closes; the consent sheet is shown again on the next foreground |
| Auth change, roles hydrated | gate recomputed — it starts **closed** until roles are known, never open by default |

- The consent sheet offers "Accept" and "Decline" as the same `AppButton` variant and size, no pre-checked
  toggles; a "Privacy preferences" row in Settings reopens it forever. Declining gates nothing in the product.
- ATT is a separate, tracking-only prompt; analytics without IDFA never triggers it
  ([standards/security-and-privacy.md](standards/security-and-privacy.md)).
<!-- IF:mobile.profile=consumer -->
- Where the sheet sits in the first run: [standards/onboarding-and-first-run.md](standards/onboarding-and-first-run.md).
  Ads consent (UMP) is a separate flow in [standards/monetization.md](standards/monetization.md).
<!-- /IF -->

## 5. Identity and PII

HARD RULE: `AnalyticsEvent` leaves expose typed fields only — no `Map<String, Object?>` escape hatch — and
`setUser` accepts only `SessionManager.hashedUserId`; a leaf field that carries free text, a URL or query
string, a raw device id (`identifierForVendor`, `ANDROID_ID`, advertising id) or a coordinate finer than
2 decimals fails review.

- Search terms are sent as `sha256` hashes; a server-side k-anonymity job owns the raw query if the product needs it.
- Content ids are the server's opaque ids; ids that are sequential integers are acceptable, slugs that embed names are not.
- Every new leaf is reviewed against `docs/data-inventory.md` in the same PR (Data safety / privacy labels).

## 6. Offline queue and batching

The Firebase sink batches natively (flush on background, ~1 h cadence). A first-party or warehouse sink
(`HttpAnalyticsSink`) follows this contract:

| Setting | Value |
|---|---|
| Store | Drift table `analytics_events (id, name, params_json, occurred_at, event_id)`; cap 1000 rows, oldest dropped |
| Flush trigger | 25 queued rows · 30 s timer while foregrounded · `AppLifecycle.onPause` · `onlineRestored` |
| Batch | ≤ 50 rows per `POST`, single-flight; `event_id` UUID v7 for server idempotency; `occurred_at` UTC |
| Backoff | 1 · 2 · 4 · 8 · 16 · 32 · 60 s, `Retry-After` honored and capped at 60 s |
| Permanent rejection | any 4xx except 401 · 403 · 429 drops the batch (a poison row never blocks the queue); 403 `consent_required` → `setConsent(denied)` |
| Revocation | queue purged within 1 s of `denied` |

Transport, retries and redaction belong to the `ApiClient` ([standards/networking.md](standards/networking.md));
the sink never builds its own `Dio`.

## 7. Environment and staff exclusion

- Collection is enabled only in the `prod` flavor; `dev` and `staging` builds collect when `--dart-define
  ANALYTICS_FORCE=true` is set for DebugView sessions ([operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md)).
<!-- IF:auth.enabled -->
- Staff (`SessionManager.isStaff`) closes the gate and sets `user_kind = staff`; the check re-runs on every auth
  change, never once at startup. `isStaff` and `hashedUserId` are defined by [standards/session-and-auth.md](standards/session-and-auth.md).
<!-- /IF -->
- Integration and golden tests inject `NoopAnalyticsSink`; a test that reaches a vendor SDK fails CI.

## 8. Provider notes

| Provider | Role | Rule |
|---|---|---|
| Firebase Analytics 12.6.0 (~2026-09) | default product sink | GA4 recommended events; ≤ 25 params; BigQuery export for raw data |
| Mixpanel · Amplitude · PostHog | alternative sink | same `AnalyticsSink`; dual-write only during a migration ≤ 30 days |
| Crash reporter | errors, breadcrumbs | product events never go there and errors never come here; the modules do not import each other ([standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)) |
| Ads / attribution SDKs | marketing | separate `marketing` consent + ATT; initialised only after both ([standards/security-and-privacy.md](standards/security-and-privacy.md)) |

## Anti-patterns

- `FirebaseAnalytics.instance.logEvent(` outside `lib/core/analytics/sinks/`; `analytics.track('order_created', {...})` with a string name.
- `Firebase.initializeApp()` followed by analytics collection in `main()` before consent; "disabling later".
- `screen_view` built from `state.uri.toString()`; a second `NavigatorObserver` for analytics.
- `setUserId(user.email)`, `'query': rawSearchText`, `'url': uri.toString()` in params.
- A gate that defaults to open while roles or consent are still loading; staff exclusion evaluated once in `bootstrap()`.
- An analytics event inside a repository or interceptor; `track()` called before the mutation's result is known.
- `analytics_events` queue kept after consent revocation; a sink with its own `Dio()`.

See also: [standards/security-and-privacy.md](standards/security-and-privacy.md) · [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) · [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md) · [standards/networking.md](standards/networking.md)
