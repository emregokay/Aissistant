# AI rules — agent contract

The contract an agent follows for any task in `{{PACKAGE_NAME}}` ("add X", "fix Y", "make Z faster"): what to
read, what already exists, where the change lives, the per-layer checks, the mistakes that recur and the docs
that move in the same turn. Every rule stays in its linked owner; the definition of done is
[development/feature-checklist.md](development/feature-checklist.md).

## 0. Pre-flight reading (in order)

| Read | When |
|---|---|
| [INDEX.md](INDEX.md) → [PROJECT_MAP.md](PROJECT_MAP.md) → [development/feature-checklist.md](development/feature-checklist.md) | always: the routing row, where things live, the steps about to run |
| [architecture/architecture.md](architecture/architecture.md) · [architecture/project-structure.md](architecture/project-structure.md) | always: layer flow, import direction, file names |
| [examples/feature-example.md](examples/feature-example.md) | any feature work: the end-to-end reference walk |
| [standards/networking.md](standards/networking.md) · [standards/models-and-serialization.md](standards/models-and-serialization.md) · [standards/repositories-and-caching.md](standards/repositories-and-caching.md) · [standards/error-handling.md](standards/error-handling.md) | an endpoint, a DTO, a cache or a failure path |
| [architecture/state-management.md](architecture/state-management.md) · [architecture/dependency-injection.md](architecture/dependency-injection.md) | a view model or a registration |
| [standards/request-pacing.md](standards/request-pacing.md) | a refresh, a toggle, a next page or a poll the user or a timer repeats |
| [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) · [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) · [standards/component-system.md](standards/component-system.md) · [standards/design-craft.md](standards/design-craft.md) | a screen or a widget |
| [standards/forms-and-validation.md](standards/forms-and-validation.md) | any input field |
| [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) · [architecture/app-startup.md](architecture/app-startup.md) | a route, a guard, a deep link, anything before the first frame |
| [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) · [standards/security-and-privacy.md](standards/security-and-privacy.md) | anything persisted or sensitive |
| [standards/platform-integration.md](standards/platform-integration.md) · [operations/platform-config.md](operations/platform-config.md) | a plugin, a permission, native config |
<!-- IF:auth.enabled -->
| [standards/session-and-auth.md](standards/session-and-auth.md) | tokens, 401, sign-in or sign-out |
<!-- /IF -->
<!-- IF:mobile.push -->
| [standards/push-notifications.md](standards/push-notifications.md) | a push payload, token or channel |
<!-- /IF -->
<!-- IF:mobile.analytics -->
| [standards/analytics-and-consent.md](standards/analytics-and-consent.md) | an event, screen name or consent change |
<!-- /IF -->
<!-- IF:modules.realtime -->
| [standards/realtime.md](standards/realtime.md) | a live channel or socket event |
<!-- /IF -->

## 1. Search before you build — what `lib/core/` already provides

| Need | Use (file) | Grep before creating | Never |
|---|---|---|---|
| HTTP call | `ApiClient` (`core/network/api_client.dart`) → `Result<T>` ([standards/networking.md](standards/networking.md)) | `grep -rn "Dio(" lib/` | a second `Dio`, `package:http` beside it |
| Expected failure | one of the nine `Failure` leaves (`core/errors/failure.dart`) + `Result<T>` ([standards/error-handling.md](standards/error-handling.md)) | `grep -rn "extends Failure\|sealed class Failure" lib/` | a new exception type, `(bool, String)` tuples |
| Persisted value | `SecureStore` · `PrefsStore` · `AppDatabase` + a `StorageKeys` entry ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)) | `grep -rn "StorageKeys\." lib/core/storage/` | a raw plugin call in a feature |
| UI role | the `App*` catalog in `core/widgets/` ([standards/component-system.md](standards/component-system.md)) | `grep -rn "class App" lib/core/widgets/` | a raw Material widget, a one-off copy |
| Color, space, radius, duration | `context.colors` · `context.tokens` · `context.style` · `AppMotion.*` ([standards/design-tokens.md](standards/design-tokens.md)) | — | a literal `Color(`, `EdgeInsets.all(13)`, `Duration(` |
| User-facing text | an ARB key via `context.l10n` ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)) | `grep -n "<key>" lib/core/l10n/arb/*.arb` | a string literal in `Text(` |
| Date, number, currency, casing | `AppFormat` · `StringCasingX` (`core/utils/`) | `grep -rn "DateFormat(" lib/` | `DateFormat(` or `.toUpperCase()` in a feature |
| Field validation | `Validators` (`core/utils/validators.dart`) + `FieldError` ([standards/forms-and-validation.md](standards/forms-and-validation.md)) | `grep -rn "FieldError\." lib/core/utils/` | an inline `RegExp` in a screen |
| Transient feedback, confirmation | `showAppSnackBar` · `showUndoSnackBar` · `confirmAppDialog` ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)) | — | `ScaffoldMessenger.of(`, `showDialog(` |
| Navigation target | a typed route class in `app/router/routes.dart` ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)) | `grep -n "Route " lib/app/router/routes.dart` | `context.go('/...')` |
| Repeatable request (refresh, toggle, next page) | `RefreshThrottle` · `ToggleSync` · `PagingBackoff` (`core/utils/request_guards.dart`) ([standards/request-pacing.md](standards/request-pacing.md)) | `grep -rn "ToggleSync\|RefreshThrottle\|PagingBackoff" lib/` | one request per tap; a `Timer.periodic` in a screen |
| Connectivity, lifecycle, permission, haptics | `ConnectivityService` · `AppLifecycle` · `PermissionService` · `AppHaptics` (`core/platform/`) ([standards/platform-integration.md](standards/platform-integration.md), [standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)) | `ls lib/core/platform/` | a plugin import in a feature, a second lifecycle observer |
| Diagnostics | `AppLogger` + `CrashReporter` (`core/logging/`) ([standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)) | — | `print(`, `debugPrint(` |
<!-- IF:mobile.analytics -->
| Product event | a leaf of sealed `AnalyticsEvent` + `AnalyticsService.track` ([standards/analytics-and-consent.md](standards/analytics-and-consent.md)) | `grep -n "class .* extends AnalyticsEvent" lib/core/analytics/` | a vendor SDK call |
<!-- /IF -->
| Widget wanted by a second feature | promote to `core/widgets/` at the second consumer ([architecture/project-structure.md](architecture/project-structure.md)) | `grep -rn "<WidgetName>" lib/features/` | a feature importing another feature |

HARD RULE: the app has exactly one `Dio`, one `Failure` family, one logger, one snack-bar channel, one router and one catalog widget per UI role; an agent greps the role first and never introduces a parallel version of any of them.

## 2. Place the change, then work in order

| The change is | Lives in | Owner |
|---|---|---|
| wire shape, request body | `features/<f>/data/dto/` | [standards/models-and-serialization.md](standards/models-and-serialization.md) |
| HTTP or DB access | `features/<f>/data/sources/` | [standards/repositories-and-caching.md](standards/repositories-and-caching.md) |
| merge, cache, mapping, invalidation | `features/<f>/data/repositories/` + interface in `domain/repositories/` | [standards/repositories-and-caching.md](standards/repositories-and-caching.md) |
| screen state and transitions | `presentation/providers/` or `presentation/bloc/` | [architecture/state-management.md](architecture/state-management.md) |
| what the user sees | `presentation/screens/`, `presentation/widgets/` | [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) |
| route, guard, deep link | `app/router/` | [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) |
| infrastructure shared by features | `core/<topic>/` | [architecture/project-structure.md](architecture/project-structure.md) |
| test, fake, fixture | `test/` mirroring `lib/`, `test/fakes/`, `test/fixtures/` | [development/testing.md](development/testing.md) |

Order: DTO → source → repository → view model → screen → route → ARB keys → tests → docs sync. Never start in
`app/` or in a screen; a view model is written and tested before its screen exists.

## 3. Per-layer checks

**Source** — returns `Future<Result<XxxDto>>` from `ApiClient` (remote) or Drift rows (local); no mapping, no
`try`/`catch` that swallows; `CancelToken` passed in ([standards/networking.md](standards/networking.md),
[standards/repositories-and-caching.md](standards/repositories-and-caching.md)).

**DTO / entity** — every optional server field nullable or `@Default`; no hard casts; entity has no JSON;
generated files regenerated and committed ([standards/models-and-serialization.md](standards/models-and-serialization.md)).

**Repository** — interface returns `Future<Result<T>>` / `Stream<T>`, never throws; mapping only in `*_impl`;
cache tier and TTL named; every mutation invalidates its keys; cursors opaque ([standards/repositories-and-caching.md](standards/repositories-and-caching.md),
[standards/error-handling.md](standards/error-handling.md)).

**View model** — one `freezed` state; keep-last-data on error; request-id guard or busy-return chosen and named;
liveness check after every `await`; terminal transition on every path; Flutter-free; repeatable refresh, toggle,
next page and poll paced ([architecture/state-management.md](architecture/state-management.md), [standards/request-pacing.md](standards/request-pacing.md)).
<!-- IF:mobile.state=riverpod -->
- `@riverpod` class beside its providers; `autoDispose` default, `keepAlive` only for app scope; `ref.watch` in `build`,
  `ref.read` in callbacks, `ref.listen` for effects; `ref.onDispose` cancels tokens and subscriptions.
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
- `Cubit` first; every `on<Event>` names a `transformer:`; `if (isClosed) return;` after every `await`; `buildWhen`
  on wide states; `BlocProvider(create:)` only in the router or composition root.
<!-- /IF -->

**Screen** — exactly one screen type; `AppScaffold` root; one sliver tree; `AppRefresh > AppSkeleton > scroll view`;
phase → surface derived in one helper; catalog widgets only; `// FOCAL:` comment; thumb-zone primary action;
sheets through `showAppSheet` (root navigator), popped with the builder's context
([standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md),
[standards/loading-empty-error-states.md](standards/loading-empty-error-states.md),
[standards/design-craft.md](standards/design-craft.md)).

**Route** — typed route class, kebab-case path, ids in the URL not `extra`; guard inputs covered by the guard
test; `PopScope` only with unsaved state; `metadata: {'screen': …}` ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)).

**i18n** — every string an ARB key with `@` metadata and placeholder types; plurals via ICU; formatting through
`AppFormat`; casing through `StringCasingX` ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)).
<!-- IF:mobile.analytics -->

**Analytics** — one typed `AnalyticsEvent` leaf per user action (`object_action`, past tense, ≤ 40 chars); no PII,
no free text; screen tracking left to `AnalyticsRouteObserver` ([standards/analytics-and-consent.md](standards/analytics-and-consent.md)).
<!-- /IF -->

**Tests** — repository test with `Fake*` sources; view-model test covering the stale-response race and the
closed-after-`await` case; screen test through `pumpScreen` in all four phases with `expectMeetsA11y`; goldens at
text scale 1.0 and 2.0; no wall-clock waits ([development/testing.md](development/testing.md), [standards/accessibility.md](standards/accessibility.md)).

**DI** — repository bound to its interface; view models short-lived, infrastructure app-lifetime; environment
differences injected, never branched on in `features/` ([architecture/dependency-injection.md](architecture/dependency-injection.md)).

## 4. Common mistakes

| Mistake | Do instead | Owner |
|---|---|---|
| `try`/`catch` or `DioException` in `presentation/` | switch on `Result` / `Failure` | [standards/error-handling.md](standards/error-handling.md) |
| `fromJson` or a `*Dto` import above `data/` | map in `*_repository_impl.dart`, pass entities | [standards/models-and-serialization.md](standards/models-and-serialization.md) |
| `setState` holding server data | one view-model state object | [architecture/state-management.md](architecture/state-management.md) |
| state written after `await` without a liveness check | `context.mounted` in widgets; the view-model liveness check first | [architecture/state-management.md](architecture/state-management.md) |
| `Scaffold(`, `TextField(`, `showDialog(` in a feature | the `App*` catalog widget for that role | [standards/component-system.md](standards/component-system.md) |
| `Navigator.of(context).pop()` with the screen's context inside a sheet | pop with the builder's context; `showAppSheet` opens on the root navigator | [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) |
<!-- IF:auth.enabled -->
| a sign-in, sign-up or password-reset call marked `authOptional` | `skipAuth`, never resent — a resend spends a lockout attempt | [standards/session-and-auth.md](standards/session-and-auth.md) |
<!-- /IF -->
| `Color(0x…)`, `EdgeInsets.all(13)`, `fontSize:` in a feature | `context.colors` / `context.tokens` / `TextTheme` role | [standards/design-tokens.md](standards/design-tokens.md) |
| `Text('Save')` | `Text(context.l10n.save)` | [standards/i18n-and-formatting.md](standards/i18n-and-formatting.md) |
| `context.go('/orders/$id')` | `OrderDetailRoute(id: id).go(context)` | [architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md) |
| `router.go(…)` from `bootstrap()` or a plugin callback | `PendingNavigation.enqueue` after `navigationReady` | [architecture/app-startup.md](architecture/app-startup.md) |
| a token in `PrefsStore`, a `Timer` in a widget, `print(` | `SecureStore`; view-model timer with disposer; `AppLogger` | [standards/security-and-privacy.md](standards/security-and-privacy.md), [standards/coding-style.md](standards/coding-style.md) |
| `FutureBuilder(future: repo.load())` in `build` | a view model or a stored future | [standards/coding-style.md](standards/coding-style.md) |
| `default:` on a sealed `switch` | exhaustive arms | [standards/coding-style.md](standards/coding-style.md) |
| `Platform.isIOS` or `Orientation` driving layout | window class + `.adaptive` constructors | [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) |
| `CircularProgressIndicator` as a screen's loading state | `AppSkeleton` over the real layout | [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) |
| permission prompt at launch or in onboarding | prime → request from the feature's tap | [standards/platform-integration.md](standards/platform-integration.md) |
| `Image.network(` without a decode size | `AppImage` with `decodeWidthFor` | [standards/images-and-assets.md](standards/images-and-assets.md) |
| `import '../../core/…'`; a feature importing another feature | `package:{{PACKAGE_NAME}}/…`; promote to `core/` | [architecture/project-structure.md](architecture/project-structure.md) |
| `pumpAndSettle()` with a shimmer; `Future.delayed` in a test; mockito | `pump(duration)`; `fakeAsync`; `Fake*` + mocktail | [development/testing.md](development/testing.md) |
| hand-edited `*.g.dart`; lowered coverage threshold; `// ignore:` without `why:` | regenerate; raise the test; fix the diagnostic | [development/dev-workflow.md](development/dev-workflow.md) |

Symptom-first versions of the runtime traps: [development/pitfalls.md](development/pitfalls.md).

## 5. Context sync (same turn)

| Change | Update |
|---|---|
| new doc | [INDEX.md](INDEX.md) numbering + routing row |
| new folder, entry point, tool script, run command | [PROJECT_MAP.md](PROJECT_MAP.md) |
| new `ServerFailure(code)` | message table in [standards/error-handling.md](standards/error-handling.md) |
| new storage key, permission, env field | the registry in its owner ([standards/local-storage-and-offline.md](standards/local-storage-and-offline.md), [standards/platform-integration.md](standards/platform-integration.md), [operations/build-flavors-and-environments.md](operations/build-flavors-and-environments.md)) |
| new catalog widget | catalog table in [standards/component-system.md](standards/component-system.md) |
| new SDK, permission or collected data type | `docs/data-inventory.md`, privacy manifest and store forms ([operations/store-compliance.md](operations/store-compliance.md)) |
| a rule added or changed | owner doc → this file → [development/feature-checklist.md](development/feature-checklist.md) → INDEX summary, in that order |

HARD RULE: a task that changes a contract described in these docs updates the owning doc in the same turn; "docs later" is a defect ([development/dev-workflow.md](development/dev-workflow.md)).

## 6. Stop and ask

| Situation | Action |
|---|---|
| the task needs a forbidden import edge or breaks a `HARD RULE` | stop; propose the `core/` type or the slot extension |
| a secret, key or credential is needed | stop; name the config key; never paste a value ([standards/security-and-privacy.md](standards/security-and-privacy.md)) |
| a new package or plugin | stop unless the plugin policy check, licence and `pubspec.lock` land in the same PR ([standards/platform-integration.md](standards/platform-integration.md)) |
| a new permission, SDK or data type | stop; the store-compliance row and `docs/data-inventory.md` come with it |
| a design need the `AppStyle` slots cannot express | stop; extend the slot set for every pack first ([standards/design-tokens.md](standards/design-tokens.md)) |
| the docs contradict the code | stop; report file and line; the code is reality until the doc is fixed |

## Anti-patterns

- Starting in `app/` or in a screen; a screen built before its view-model test exists.
- A second `Dio`, `Failure` family, logger, snack-bar helper or `GoRouter`.
- `// TODO: update docs`, `// TODO: add tests`, `// ignore:` to make a gate pass.
- Pattern-matching from an older screen that predates a rule instead of reading the owner doc.
- A feature folder created without a row in [INDEX.md](INDEX.md) task routing being read first.

See also: [development/feature-checklist.md](development/feature-checklist.md) · [development/dev-workflow.md](development/dev-workflow.md) · [development/pitfalls.md](development/pitfalls.md) · [development/testing.md](development/testing.md) · [examples/feature-example.md](examples/feature-example.md) · [INDEX.md](INDEX.md)
