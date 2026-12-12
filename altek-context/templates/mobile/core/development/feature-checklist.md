# Feature checklist (definition of done)

The ordered boxes for one change — a feature, a screen, an endpoint, a mutation, a permission, a release — and
the verification that makes it done. The execution contract (reading order, placement, reuse, docs sync) is
[development/ai-rules.md](development/ai-rules.md); every box names an artifact and links the doc that owns its
rule. A box marked *(if applicable)* is skipped only when it does not apply, and the PR description says so.

## New feature (`features/<feature>/`)

- [ ] **1. Scope** — [INDEX.md](INDEX.md) routing row read; the feature folder, entity name and screen types fixed
  ([architecture/project-structure.md](architecture/project-structure.md), [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md)).
- [ ] **2. DTO** — `data/dto/<name>_dto.dart` freezed + json_serializable; nullable or `@Default` for every optional
  field; `build.yaml` options, not per-class ([standards/models-and-serialization.md](standards/models-and-serialization.md)).
- [ ] **3. Entity** *(if DTO ≠ entity)* — `domain/entities/<name>.dart`, no JSON, rich types; `/// DTO == entity`
  comment otherwise ([architecture/project-structure.md](architecture/project-structure.md)).
- [ ] **4. Sources** — `<entity>_remote_source.dart` returning `Result<XxxDto>` from `ApiClient`;
  `<entity>_local_source.dart` over `AppDatabase` *(if cached)* ([standards/repositories-and-caching.md](standards/repositories-and-caching.md),
  [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md)).
- [ ] **5. Repository** — interface in `domain/repositories/`, impl in `data/repositories/`; `Result<T>` / `Stream<T>`;
  mapping only here; cache tier + TTL from the policy table; invalidation per mutation; cursor pagination via
  `PagedResult<T>` ([standards/repositories-and-caching.md](standards/repositories-and-caching.md), [standards/error-handling.md](standards/error-handling.md)).
- [ ] **6. View model** — one `freezed` state; request-id guard or busy-return; liveness after `await`; keep-last-data;
  terminal transition on every path ([architecture/state-management.md](architecture/state-management.md)); refresh, toggle,
  next page and poll go through the pacing guards ([standards/request-pacing.md](standards/request-pacing.md)).
<!-- IF:mobile.state=riverpod -->
  - `@riverpod` notifier + repository provider in `presentation/providers/<feature>_providers.dart`; `keepAlive` only
    for app scope ([architecture/dependency-injection.md](architecture/dependency-injection.md)).
<!-- /IF -->
<!-- IF:mobile.state=bloc -->
  - `<feature>_cubit.dart` + `<feature>_state.dart`; `registerFactory` for the cubit, `registerLazySingleton` for the
    repository in `app/di/` ([architecture/dependency-injection.md](architecture/dependency-injection.md)).
<!-- /IF -->
- [ ] **7. Screens** — the "New screen" list below for each screen.
- [ ] **8. Routes** — typed route classes in `app/router/routes.dart`; guard test extended
  ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)).
<!-- IF:mobile.deep_links -->
  - deep-link path added to the `ExternalRouteResolver` allowlist and to the native filters
    ([operations/platform-config.md](operations/platform-config.md)).
<!-- /IF -->
- [ ] **9. Strings** — ARB keys with `@` metadata in `lib/core/l10n/arb/`; `flutter gen-l10n` clean
  ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)).
<!-- IF:mobile.analytics -->
- [ ] **10. Analytics** — one `AnalyticsEvent` leaf per user action; no PII, no free text
  ([standards/analytics-and-consent.md](standards/analytics-and-consent.md)).
<!-- /IF -->
- [ ] **11. Tests** — repository test with `Fake*` sources; view-model test (stale race + closed-after-`await`);
  screen test via `pumpScreen` × 4 phases + `expectMeetsA11y`; goldens 1.0×/2.0× light + dark; fixtures in
  `test/fixtures/` ([development/testing.md](development/testing.md)).
- [ ] **12. Gates + docs** — PR gate green locally ([development/dev-workflow.md](development/dev-workflow.md));
  context sync table applied ([development/ai-rules.md](development/ai-rules.md) §5).

## New screen

- [ ] Exactly one screen type; `AppScaffold` root; one `CustomScrollView`; `AppRefresh > AppSkeleton > scroll view`
  ([standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md)).
- [ ] Phase helper `phaseOf(state)`; skeleton over the real layout with placeholder entities; `AppEmptyState(variant:)`;
  `AppErrorView` with retry; failure with data on screen keeps the data ([standards/loading-empty-error-states.md](standards/loading-empty-error-states.md)).
- [ ] Catalog widgets only; no raw design value, no string literal ([standards/component-system.md](standards/component-system.md),
  [standards/design-tokens.md](standards/design-tokens.md), [standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)).
- [ ] `// FOCAL:` comment; 8-pt rhythm; primary action in the thumb zone; copy = subject + verb
  ([standards/design-craft.md](standards/design-craft.md) §10 shipping checklist run).
- [ ] Renders at text scale 2.0, on compact and ≥ 600 dp, with `SafeArea`; `MediaQuery.*Of` accessors only
  ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).
- [ ] Every tappable has a semantic label; `expectMeetsA11y(tester)` in the screen test ([standards/accessibility.md](standards/accessibility.md)).
- [ ] Durations via `AppMotion.*`; haptics via `AppHaptics`; `Hero` tags unique per navigator ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)).
- [ ] Remote images through `AppImage` with a decode width ([standards/images-and-assets.md](standards/images-and-assets.md)).
- [ ] `PopScope` only with unsaved input; `metadata: {'screen': …}` on the route ([architecture/navigation-and-deep-links.md](architecture/navigation-and-deep-links.md)).
- [ ] Sheets through `showAppSheet` (root navigator), popped with the builder's context ([standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md));
  *(if it polls)* the screen reports `setActive` and the view model polls only while active ([standards/request-pacing.md](standards/request-pacing.md) §3).
<!-- IF:mobile.profile=enterprise -->
- [ ] Checked with the lowest role that can reach it; `noPermission` surface, never an empty page
  ([standards/role-based-ui.md](standards/role-based-ui.md)); two-pane behaviour ≥ 840 dp ([standards/enterprise-ux-conventions.md](standards/enterprise-ux-conventions.md)).
<!-- /IF -->
<!-- IF:mobile.profile=consumer -->
- [ ] Works offline with cached data; every gesture action has a visible equivalent ([standards/consumer-ux-conventions.md](standards/consumer-ux-conventions.md)).
<!-- /IF -->

## New endpoint (read)

- [ ] Envelope and `meta` shape confirmed with the backend; path under `{{API_VERSION_PREFIX}}`; identity headers untouched
  ([standards/networking.md](standards/networking.md)).
<!-- IF:auth.enabled -->
- [ ] Auth mode named: required (default), `authOptional`, `anonymous` (CDN-cached public GET) or `skipAuth` (credential
  submissions, never resent) ([standards/session-and-auth.md](standards/session-and-auth.md) §401 decision table).
<!-- /IF -->
- [ ] DTO with defensive fields; unknown enum fallback; `DateTime` as UTC ([standards/models-and-serialization.md](standards/models-and-serialization.md)).
- [ ] Source method takes a `CancelToken`; repository names the cache tier, TTL and `If-None-Match` use; a list uses
  opaque cursors ([standards/repositories-and-caching.md](standards/repositories-and-caching.md)).
- [ ] Every status code maps to one of the nine `Failure` leaves; new business code → `ServerFailure(code)` + message
  table row + ARB key ([standards/error-handling.md](standards/error-handling.md)).
- [ ] Payloads > 50 KB decode in `Isolate.run` ([standards/performance-budgets.md](standards/performance-budgets.md)).
- [ ] Repository test: success, each failure, cached-then-fresh (SWR) path ([development/testing.md](development/testing.md)).

## New mutation (write)

- [ ] Idempotency decided: `Idempotency-Key` present or the request is never auto-retried
  ([standards/networking.md](standards/networking.md)).
- [ ] Repository invalidates every affected key in the same method ([standards/repositories-and-caching.md](standards/repositories-and-caching.md)).
- [ ] View model: busy-return (`droppable`) for submit; optimistic apply + rollback where the UI shows it; a repeatable
  toggle commits through `ToggleSync`; one terminal transition ([architecture/state-management.md](architecture/state-management.md)).
- [ ] Form: values and submit status in `XxxFormState`; error after first blur; one in-flight submit with `loading: true`;
  every `ValidationFailure.fields` entry rendered; dependent fields hidden ([standards/forms-and-validation.md](standards/forms-and-validation.md)).
- [ ] Feedback: one surface per request; soft-destructive = 5 s undo, hard-destructive = `confirmAppDialog` with the verb
  ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)).
<!-- IF:mobile.offline=offline-first -->
<!-- IF:mobile.profile=enterprise -->
- [ ] Write lands in the outbox first; conflict policy row named; sync status visible
  ([standards/offline-first-sync.md](standards/offline-first-sync.md)).
<!-- /IF -->
<!-- /IF -->
- [ ] Tests: optimistic rollback, validation mapping, double-tap dropped ([development/testing.md](development/testing.md)).

## New permission or capability

- [ ] `AppPermission` value + `PermissionService` flow: check → prime → request → `Blocked` (permanently denied) → settings row;
  prompt only from the feature's tap ([standards/platform-integration.md](standards/platform-integration.md)).
- [ ] Manifest `<uses-permission>` / `<uses-feature required="false">`; localized `NS…UsageDescription`; `tool/check_plist.sh`
  passes ([operations/platform-config.md](operations/platform-config.md)).
- [ ] `docs/data-inventory.md`, `PrivacyInfo.xcprivacy`, App Privacy labels and Data safety updated in the same PR
  ([operations/store-compliance.md](operations/store-compliance.md), [standards/security-and-privacy.md](standards/security-and-privacy.md)).
- [ ] Plugin passes the selection policy; native code via Pigeon ([standards/platform-integration.md](standards/platform-integration.md)).
- [ ] Patrol flow covers grant and deny on both OSes ([development/testing.md](development/testing.md)).
<!-- IF:mobile.push -->
- [ ] Push permission only from the priming screen or a settings toggle; token registered after sign-in
  ([standards/push-notifications.md](standards/push-notifications.md)).
<!-- /IF -->

## Release

- [ ] Stages 1–11 green on the release commit; version bumped per the rules; `CHANGELOG.md` section + store notes
  ([operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) §8 release checklist is the full list).
- [ ] Perf gate and `--analyze-size` diff within budget on a physical device ([standards/performance-budgets.md](standards/performance-budgets.md)).
- [ ] TalkBack + VoiceOver pass recorded ([standards/accessibility.md](standards/accessibility.md)).
- [ ] Store compliance table re-checked; review credentials present ([operations/store-compliance.md](operations/store-compliance.md)).
- [ ] Release-signed deep links verified on both OSes; `tool/check_manifest.sh` passes ([operations/platform-config.md](operations/platform-config.md)).
- [ ] Symbols uploaded; crash-free alert live; rollout owner named ([standards/logging-and-monitoring.md](standards/logging-and-monitoring.md)).
- [ ] No debug tooling, `features/debug/` import or `// TODO remove` block in the release build ([development/dev-workflow.md](development/dev-workflow.md)).

HARD RULE: a change is not done without its tests — a diff that touches `lib/` and no `test/` carries a "no behaviour change" justification in the PR description; a new repository method, view-model transition, screen or route without a test is rejected.

HARD RULE: a skipped *(if applicable)* box is named in the PR description with the reason; an unexplained skip fails review.

## Final verification

| Check | Pass condition |
|---|---|
| PR gate ([development/dev-workflow.md](development/dev-workflow.md) §3) | every row green locally before the PR is opened |
| Owner greps | design-value, string-literal, raw-widget, `print(`, `Dio(`, `../` greps return 0 lines in touched files |
| File placement | per [architecture/project-structure.md](architecture/project-structure.md); test path mirrors `lib/` |
| Generated files | `*.g.dart` / `*.freezed.dart` regenerated in the same commit; `--only-check` clean |
| Secrets | `git diff \| grep -iE 'token\|secret\|password\|apikey'` shows names only, never values |
| Docs | [development/ai-rules.md](development/ai-rules.md) §5 table applied; every `HARD RULE` read for the task holds |
| PR description | layers touched, new `Failure` codes, storage keys, permissions, ARB keys, skipped boxes |

## Anti-patterns

- "Tests in a follow-up PR"; `skip: 'later'` on a new test; a view model merged without the stale-race test.
- CI as the first run of the gates — [development/dev-workflow.md](development/dev-workflow.md) §3 never ran locally.
- A lowered coverage threshold, a `// ignore:` without `why:` or a raised `redirectLimit` to turn the PR green.
- A permission added to the manifest without the `PermissionService` flow and the privacy forms.
- A feature folder without an [INDEX.md](INDEX.md) routing row or a PROJECT_MAP entry for a new tool script.

See also: [development/ai-rules.md](development/ai-rules.md) · [development/dev-workflow.md](development/dev-workflow.md) · [development/testing.md](development/testing.md) · [examples/feature-example.md](examples/feature-example.md) · [operations/ci-cd-and-release.md](operations/ci-cd-and-release.md) · [INDEX.md](INDEX.md)
