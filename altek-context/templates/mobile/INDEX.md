# {{PROJECT_NAME}} — Mobile AI Context

{{ONE_LINE_DESCRIPTION}} · Flutter {{FLUTTER_VERSION}} / Dart {{DART_VERSION}} · package `{{PACKAGE_NAME}}` · {{PLATFORMS}}.
Profile **{{MOBILE_PROFILE}}** · state {{STATE_MGMT}} · backend {{BACKEND_KIND}} · design style **{{DESIGN_STYLE}}**.

## Reading order

Read in order before coding.

> Template note (delete on generation): other-profile and false-condition entries are pruned; renumber, no gaps; a group heading left without entries is dropped.

1. [PROJECT_MAP.md](PROJECT_MAP.md) — real repo tree, entry points, locked stack with versions, platform folders, commands

### Architecture
2. [architecture/architecture.md](architecture/architecture.md) — MVVM layers, unidirectional data flow, dependency direction, "never does" table
3. [architecture/project-structure.md](architecture/project-structure.md) — the canonical `lib/` tree, naming table, import, barrel and `part` policy
4. [architecture/app-startup.md](architecture/app-startup.md) — `main` → `bootstrap()` order, `authResolved` gate, navigation-ready + pending navigation
5. [architecture/state-management.md](architecture/state-management.md) — one immutable state, request-id guard, liveness after `await`, keep-last-data
6. [architecture/dependency-injection.md](architecture/dependency-injection.md) — composition root, registrations, env/test overrides, dependency lifecycle
7. [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) — one `GoRouter`, typed routes, `RouteGuard`, external links → typed routes

### Data & contracts
8. [standards/networking.md](standards/networking.md) — one `ApiClient`/one `Dio`, interceptor chain, headers, timeouts, retry, `Result<T>`
9. [standards/models-and-serialization.md](standards/models-and-serialization.md) — DTO vs entity, defensive parsing, mapping in repositories, codegen
10. [standards/repositories-and-caching.md](standards/repositories-and-caching.md) — repository contract, TTL table, stale-while-revalidate, invalidation, cursors
11. [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) — storage tiers, `StorageKeys`, Drift migrations, wipe-on-logout, outbox
12. [standards/session-and-auth.md](standards/session-and-auth.md) — tokens, proactive refresh, 401 paths, expiry UX, logout order, guests *(conditional: auth.enabled)*
13. [standards/realtime.md](standards/realtime.md) — one connection following the session, backoff, heartbeat, events as signals *(conditional: modules.realtime)*
14. [standards/error-handling.md](standards/error-handling.md) — nine `Failure` leaves, `Result<T>`, mapping table, global handlers, no hanging spinner
15. [standards/request-pacing.md](standards/request-pacing.md) — refresh throttle, toggle settle, paging back-off, `Retry-After`, polling only while active

### UI & design
16. [standards/design-tokens.md](standards/design-tokens.md) — `ThemeData` as the single token source: `ColorScheme`, `AppTokens`, `AppStyle` slot contract
17. [standards/design-language.md](standards/design-language.md) — the instantiated **{{DESIGN_STYLE}}** pack: concrete `AppStyle` values, type pairing, treatments
18. [standards/design-craft.md](standards/design-craft.md) — AI-tell blocklist, hierarchy, 8-pt rhythm, density per profile, thumb zones, copy, checklist
19. [standards/component-system.md](standards/component-system.md) — the `App*` catalog: one widget per role, wraps `material_ui`, variants not parameters
20. [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) — seven screen types, `AppScaffold` slots, one sliver tree, refresh and pagination
21. [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) — phase → surface, skeleton over real layout, empty variants, error view + retry
22. [standards/forms-and-validation.md](standards/forms-and-validation.md) — view-model-owned forms, validation timing, submit contract, server field errors, drafts
23. [standards/motion-and-haptics.md](standards/motion-and-haptics.md) — `AppMotion` duration/easing tokens, transitions, reduced motion, `AppHaptics` vocabulary
24. [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) — window-size classes, edge-to-edge, keyboard insets, text scaling, `.adaptive`
25. [standards/accessibility.md](standards/accessibility.md) — semantics, 48 dp targets, contrast, focus order, `expectMeetsA11y`, screen-reader matrix
26. [standards/i18n-and-formatting.md](standards/i18n-and-formatting.md) — gen-l10n ARB workflow, `context.l10n`, plurals, `AppFormat`, casing trap, RTL
27. [standards/images-and-assets.md](standards/images-and-assets.md) — `AppImage`, decode at display size, cache budget, Hero reuse, asset folders, fonts
28. [standards/notification-and-feedback.md](standards/notification-and-feedback.md) — `showAppSnackBar`, banners vs dialogs, destructive confirmations, undo

### Quality & platform
29. [standards/performance-budgets.md](standards/performance-budgets.md) — frame/start/size budgets, `build()` discipline, lists, isolates, perf gate
30. [standards/security-and-privacy.md](standards/security-and-privacy.md) — MASVS control map, secrets, TLS pinning, hardening, threats, privacy manifests, PII
31. [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md) — `AppLogger`, REQ/RES/ERR, redaction, release policy, `CrashReporter`, breadcrumbs
32. [standards/coding-style.md](standards/coding-style.md) — Dart naming, sealed + exhaustive `switch`, async rules, formatter, lint set, suppression
33. [standards/platform-integration.md](standards/platform-integration.md) — `PermissionService` flow, purpose strings, plugin policy, Pigeon-first channels
34. [standards/push-notifications.md](standards/push-notifications.md) — FCM/APNs setup, permission timing, token lifecycle, handling table *(conditional: mobile.push)*
35. [standards/analytics-and-consent.md](standards/analytics-and-consent.md) — one `AnalyticsService`, typed events, consent gate, no PII *(conditional: mobile.analytics)*
36. [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) — `AppLifecycle` policy, `ConnectivityService` contract, background work, battery

### Operations
37. [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) — flavor matrix, `AppEnv`, `--dart-define-from-file`, config policy
38. [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) — pipeline stages, signing, fastlane lanes, `x.y.z+N`, release flags, rollout
39. [operations/store-compliance.md](operations/store-compliance.md) — App Store / Play policy table, review package, rejection checklist
40. [operations/platform-config.md](operations/platform-config.md) — Android and iOS config tables: SDK levels, manifests, plists, deep-link claims, privacy manifest

### Development
41. [development/ai-rules.md](development/ai-rules.md) — agent contract: search before you build, per-layer checklists, common mistakes
42. [development/feature-checklist.md](development/feature-checklist.md) — definition of done: new feature, screen, endpoint, mutation, permission, release
43. [development/testing.md](development/testing.md) — pyramid, fakes over mocks, time control, goldens, Patrol, coverage gate
44. [development/dev-workflow.md](development/dev-workflow.md) — branch/PR gate, codegen commands, analyze-zero rule, same-turn docs rule
45. [development/pitfalls.md](development/pitfalls.md) — generic Flutter traps as symptom → cause → rule

### Consumer profile
46. [standards/onboarding-and-first-run.md](standards/onboarding-and-first-run.md) — ≤ 3-page pager, first-run flag, delayed sign-in, priming *(consumer profile)*
47. [standards/growth-and-engagement.md](standards/growth-and-engagement.md) — review prompt, share links, referral, push caps, flags *(consumer profile)*
48. [standards/monetization.md](standards/monetization.md) — entitlements, purchase lifecycle, paywall, consent-gated ads *(consumer profile)*
49. [standards/store-presence-and-aso.md](standards/store-presence-and-aso.md) — listing structure, screenshots, release notes, review replies *(consumer profile)*
50. [standards/consumer-ux-conventions.md](standards/consumer-ux-conventions.md) — gestures, thumb zones, dark patterns, deletion entry, Settings *(consumer profile)*

### Enterprise profile
51. [standards/enterprise-auth-and-sso.md](standards/enterprise-auth-and-sso.md) — OIDC via system browser, app lock, device binding, logout everywhere *(enterprise profile · conditional: auth.enabled)*
52. [standards/mdm-and-managed-config.md](standards/mdm-and-managed-config.md) — ABM / managed Play distribution, managed app config *(enterprise profile · conditional: mobile.mdm)*
53. [standards/offline-first-sync.md](standards/offline-first-sync.md) — local-first store, sync engine, conflict policy, status UI *(enterprise profile · conditional: mobile.offline=offline-first)*
54. [standards/data-capture-and-forms-at-scale.md](standards/data-capture-and-forms-at-scale.md) — sectioned forms, autosave, attachment queue, capture *(enterprise profile)*
55. [standards/role-based-ui.md](standards/role-based-ui.md) — hide / read-only / disabled rules on top of `can(Permission)`, lowest-role test *(enterprise profile · conditional: auth.enabled)*
56. [standards/kiosk-and-device-modes.md](standards/kiosk-and-device-modes.md) — lock task / Single App Mode, shared login, auto-logout *(enterprise profile · conditional: mobile.kiosk)*
57. [standards/enterprise-ux-conventions.md](standards/enterprise-ux-conventions.md) — two-pane tablets, dense lists, bulk actions, audit trail *(enterprise profile)*

### Examples
58. [examples/README.md](examples/README.md) — how examples are copied and renamed; the standard wins over the example
59. [examples/feature-example.md](examples/feature-example.md) — one feature through every layer with tests
60. [examples/app-bootstrap-and-router.md](examples/app-bootstrap-and-router.md) — `bootstrap()`, `App`, the router with shell and guard, DI wiring
61. [examples/api-client.md](examples/api-client.md) — `ApiClient`, interceptors, envelope, `Failure` mapping, tests
62. [examples/theme-and-tokens.md](examples/theme-and-tokens.md) — `AppTokens`, `AppStyle`, `AppTheme.build()`, component themes
63. [examples/list-screen-with-pagination.md](examples/list-screen-with-pagination.md) — sliver list, skeleton, cursor pagination, empty/error/offline slivers
64. [examples/form-screen.md](examples/form-screen.md) — form view model, dependent field, submit contract, server validation errors
65. [examples/testing-recipes.md](examples/testing-recipes.md) — helpers, repository, view-model, screen, golden and Patrol tests
66. [examples/style-pack-swap.md](examples/style-pack-swap.md) — one composition under four packs; zero widget diffs
67. [examples/push-and-deep-link-routing.md](examples/push-and-deep-link-routing.md) — resolver → `PendingNavigation` → router *(conditional: mobile.deep_links or mobile.push)*
68. [examples/onboarding-flow.md](examples/onboarding-flow.md) — pager, priming sheet, delayed sign-in *(consumer profile)*
69. [examples/offline-sync-queue.md](examples/offline-sync-queue.md) — outbox tables, `SyncEngine`, 3-way merge *(enterprise profile · conditional: mobile.offline=offline-first)*

## Rules (summary)

- **Layers:** a widget never imports `package:dio`, `package:drift`, a `*Source` or a `*Repository`; feature → feature imports are forbidden, shared code moves to `core/` ([architecture/architecture.md](architecture/architecture.md)).
- **State:** one immutable state per view model; a response is applied only when its request id is current; liveness is checked after every `await`; an error never drops loaded data ([architecture/state-management.md](architecture/state-management.md)).
- **Navigation:** typed route classes only — no `context.go('/...')` outside `lib/app/router/`; every external location passes `ExternalRouteResolver` and `PendingNavigation` ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)).
- **Data:** exactly one `Dio` in `api_client.dart`; `ApiClient` returns `Result<T>`; repositories never throw and map DTOs only in `*_repository_impl.dart`; no hard cast on server data ([standards/networking.md](standards/networking.md), [standards/repositories-and-caching.md](standards/repositories-and-caching.md)).
- **Errors:** `Failure` has exactly nine leaves; presentation renders `messageKey` → `AppLocalizations`, never `toString()`; every loading state has a terminal transition ([standards/error-handling.md](standards/error-handling.md)).
- **Tokens:** no `Color(0x…)`, literal `EdgeInsets`, `Duration(` or `fontSize:` outside `lib/core/theme/`; a style pack edits only `style_pack.dart`; widgets never branch on a style name ([standards/design-tokens.md](standards/design-tokens.md)).
- **Widgets:** features never instantiate a raw widget for a catalog role (`Scaffold(`, `TextField(`, `showDialog(`…); a catalog widget takes no `Color`/`TextStyle` parameter ([standards/component-system.md](standards/component-system.md)).
- **Screens:** one `CustomScrollView` per screen; `AppRefresh > AppSkeleton > scroll view`; the skeleton waits 200 ms; an error is never rendered as an empty state ([standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md), [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md)).
- **Strings & a11y:** no user-facing literal in `lib/features/` or `lib/core/widgets/`; every tappable has a semantic label; every screen test calls `expectMeetsA11y` ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md), [standards/accessibility.md](standards/accessibility.md)).
- **Security & logs:** tokens live only in `SecureStore`; no secret in the bundle; `print(` is forbidden outside `lib/core/logging/`; PII never enters logs, crash reports or analytics ([standards/security-and-privacy.md](standards/security-and-privacy.md), [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)).

## Task routing (read-what-when)

| Task | Read first (in order) |
|---|---|
| First task in this repo | [PROJECT_MAP.md](PROJECT_MAP.md) → [architecture/architecture.md](architecture/architecture.md) → [development/ai-rules.md](development/ai-rules.md) → [examples/feature-example.md](examples/feature-example.md) |
| New feature | [development/ai-rules.md](development/ai-rules.md) → [architecture/project-structure.md](architecture/project-structure.md) → [examples/feature-example.md](examples/feature-example.md) → [development/feature-checklist.md](development/feature-checklist.md) |
| New screen or route | [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) → [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) → [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) → [examples/list-screen-with-pagination.md](examples/list-screen-with-pagination.md) |
| New endpoint or DTO | [standards/networking.md](standards/networking.md) → [standards/models-and-serialization.md](standards/models-and-serialization.md) → [standards/repositories-and-caching.md](standards/repositories-and-caching.md) → [examples/api-client.md](examples/api-client.md) |
| New form or mutation | [standards/forms-and-validation.md](standards/forms-and-validation.md) → [architecture/state-management.md](architecture/state-management.md) → [standards/notification-and-feedback.md](standards/notification-and-feedback.md) → [examples/form-screen.md](examples/form-screen.md) |
| Refresh, toggle, pagination or polling | [standards/request-pacing.md](standards/request-pacing.md) → [architecture/state-management.md](architecture/state-management.md) → [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) → [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md) |
| Auth or permission change *(conditional: auth.enabled)* | [standards/session-and-auth.md](standards/session-and-auth.md) → [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) → [standards/security-and-privacy.md](standards/security-and-privacy.md) · *(enterprise profile)* [standards/enterprise-auth-and-sso.md](standards/enterprise-auth-and-sso.md) → [standards/role-based-ui.md](standards/role-based-ui.md) |
| Style or theme change | [standards/design-tokens.md](standards/design-tokens.md) → [standards/design-language.md](standards/design-language.md) → [standards/component-system.md](standards/component-system.md) → [examples/style-pack-swap.md](examples/style-pack-swap.md) |
| New push or deep link *(conditional: mobile.deep_links or mobile.push)* | [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) → [architecture/app-startup.md](architecture/app-startup.md) → *(conditional: mobile.push)* [standards/push-notifications.md](standards/push-notifications.md) → [operations/platform-config.md](operations/platform-config.md) → [examples/push-and-deep-link-routing.md](examples/push-and-deep-link-routing.md) |
| New OS permission or native capability | [standards/platform-integration.md](standards/platform-integration.md) → [operations/platform-config.md](operations/platform-config.md) → [standards/security-and-privacy.md](standards/security-and-privacy.md) → [operations/store-compliance.md](operations/store-compliance.md) |
| Storage, cache or offline change | [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) → [standards/repositories-and-caching.md](standards/repositories-and-caching.md) · *(enterprise profile · conditional: mobile.offline=offline-first)* [standards/offline-first-sync.md](standards/offline-first-sync.md) → [examples/offline-sync-queue.md](examples/offline-sync-queue.md) |
| Performance issue | [standards/performance-budgets.md](standards/performance-budgets.md) → [standards/images-and-assets.md](standards/images-and-assets.md) → [architecture/app-startup.md](architecture/app-startup.md) → [standards/logging-and-monitoring.md](standards/logging-and-monitoring.md) |
| Test gap | [development/testing.md](development/testing.md) → [examples/testing-recipes.md](examples/testing-recipes.md) → [standards/accessibility.md](standards/accessibility.md) |
| Release | [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) → [operations/store-compliance.md](operations/store-compliance.md) → [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md) → [development/feature-checklist.md](development/feature-checklist.md) |

---

Generated with altek-context v{{KIT_VERSION}} on {{GENERATED_DATE}}
