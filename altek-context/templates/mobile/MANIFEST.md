# MANIFEST — mobile template (Flutter)

Single source of file mapping and conditionality (format: META_RULES §9). Assembly =
**core + ONE profile + ONE design style** (`consumer` | `enterprise`, key `mobile.profile`) → flat
`ai-context/` ([../../ORCHESTRATOR.md](../../ORCHESTRATOR.md) §Assembly › Mobile): `core/<dir>/x.md`
and `profiles/<profile>/<dir>/x.md` both land at `<dir>/x.md`; on a path collision the profile file
replaces the core file. Rows are in generated INDEX reading order; heading rows mark INDEX groups.
`Condition` uses [../../DISCOVERY.md](../../DISCOVERY.md) keys; `always` = unconditional (for a profile
row: always when that profile is chosen). Conditional docs with a false condition are skipped entirely
and never leave INDEX gaps.

| Generated path | Template source | Profile | Condition |
|---|---|---|---|
| **— Meta —** | | | |
| INDEX.md | INDEX.md | — | always |
| PROJECT_MAP.md | PROJECT_MAP.md | — | always |
| **— Architecture —** | | | |
| architecture/architecture.md | core/architecture/architecture.md | — | always |
| architecture/project-structure.md | core/architecture/project-structure.md | — | always |
| architecture/app-startup.md | core/architecture/app-startup.md | — | always |
| architecture/state-management.md | core/architecture/state-management.md | — | always |
| architecture/dependency-injection.md | core/architecture/dependency-injection.md | — | always |
| architecture/navigation-and-deep-links.md | core/architecture/navigation-and-deep-links.md | — | always |
| **— Data & contracts —** | | | |
| standards/networking.md | core/standards/networking.md | — | always |
| standards/models-and-serialization.md | core/standards/models-and-serialization.md | — | always |
| standards/repositories-and-caching.md | core/standards/repositories-and-caching.md | — | always |
| standards/local-storage-and-offline.md | core/standards/local-storage-and-offline.md | — | always |
| standards/session-and-auth.md | core/standards/session-and-auth.md | — | auth.enabled |
| standards/realtime.md | core/standards/realtime.md | — | modules.realtime |
| standards/error-handling.md | core/standards/error-handling.md | — | always |
| standards/request-pacing.md | core/standards/request-pacing.md | — | always |
| **— UI & design —** | | | |
| standards/design-tokens.md | core/standards/design-tokens.md | — | always |
| standards/design-language.md | design-styles/&lt;chosen&gt;.md | — | always (exactly one style, instantiated) |
| standards/design-craft.md | core/standards/design-craft.md | — | always |
| standards/component-system.md | core/standards/component-system.md | — | always |
| standards/screen-anatomy-and-patterns.md | core/standards/screen-anatomy-and-patterns.md | — | always |
| standards/loading-empty-error-states.md | core/standards/loading-empty-error-states.md | — | always |
| standards/forms-and-validation.md | core/standards/forms-and-validation.md | — | always |
| standards/motion-and-haptics.md | core/standards/motion-and-haptics.md | — | always |
| standards/responsive-and-adaptive.md | core/standards/responsive-and-adaptive.md | — | always |
| standards/accessibility.md | core/standards/accessibility.md | — | always |
| standards/i18n-and-formatting.md | core/standards/i18n-and-formatting.md | — | always (dual-mode doc; single-language mode included) |
| standards/images-and-assets.md | core/standards/images-and-assets.md | — | always |
| standards/notification-and-feedback.md | core/standards/notification-and-feedback.md | — | always |
| **— Quality & platform —** | | | |
| standards/performance-budgets.md | core/standards/performance-budgets.md | — | always |
| standards/security-and-privacy.md | core/standards/security-and-privacy.md | — | always |
| standards/logging-and-monitoring.md | core/standards/logging-and-monitoring.md | — | always |
| standards/coding-style.md | core/standards/coding-style.md | — | always |
| standards/platform-integration.md | core/standards/platform-integration.md | — | always |
| standards/push-notifications.md | core/standards/push-notifications.md | — | mobile.push |
| standards/analytics-and-consent.md | core/standards/analytics-and-consent.md | — | mobile.analytics |
| standards/background-and-lifecycle.md | core/standards/background-and-lifecycle.md | — | always |
| **— Operations —** | | | |
| operations/build-flavors-and-environments.md | core/operations/build-flavors-and-environments.md | — | always |
| operations/ci-cd-and-release.md | core/operations/ci-cd-and-release.md | — | always |
| operations/store-compliance.md | core/operations/store-compliance.md | — | always |
| operations/platform-config.md | core/operations/platform-config.md | — | always |
| **— Development —** | | | |
| development/ai-rules.md | core/development/ai-rules.md | — | always |
| development/feature-checklist.md | core/development/feature-checklist.md | — | always |
| development/testing.md | core/development/testing.md | — | always |
| development/dev-workflow.md | core/development/dev-workflow.md | — | always |
| development/pitfalls.md | core/development/pitfalls.md | — | always |
| **— Profile: consumer —** | | | |
| standards/onboarding-and-first-run.md | profiles/consumer/standards/onboarding-and-first-run.md | consumer | always |
| standards/growth-and-engagement.md | profiles/consumer/standards/growth-and-engagement.md | consumer | always |
| standards/monetization.md | profiles/consumer/standards/monetization.md | consumer | always (`mobile.iap` / `mobile.ads` blocks resolved in place) |
| standards/store-presence-and-aso.md | profiles/consumer/standards/store-presence-and-aso.md | consumer | always |
| standards/consumer-ux-conventions.md | profiles/consumer/standards/consumer-ux-conventions.md | consumer | always |
| **— Profile: enterprise —** | | | |
| standards/enterprise-auth-and-sso.md | profiles/enterprise/standards/enterprise-auth-and-sso.md | enterprise | auth.enabled |
| standards/mdm-and-managed-config.md | profiles/enterprise/standards/mdm-and-managed-config.md | enterprise | mobile.mdm |
| standards/offline-first-sync.md | profiles/enterprise/standards/offline-first-sync.md | enterprise | mobile.offline=offline-first |
| standards/data-capture-and-forms-at-scale.md | profiles/enterprise/standards/data-capture-and-forms-at-scale.md | enterprise | always |
| standards/role-based-ui.md | profiles/enterprise/standards/role-based-ui.md | enterprise | auth.enabled |
| standards/kiosk-and-device-modes.md | profiles/enterprise/standards/kiosk-and-device-modes.md | enterprise | mobile.kiosk |
| standards/enterprise-ux-conventions.md | profiles/enterprise/standards/enterprise-ux-conventions.md | enterprise | always |
| **— Examples —** | | | |
| examples/README.md | examples/README.md | — | always |
| examples/feature-example.md | examples/feature-example.md | — | always |
| examples/app-bootstrap-and-router.md | examples/app-bootstrap-and-router.md | — | always |
| examples/api-client.md | examples/api-client.md | — | always |
| examples/theme-and-tokens.md | examples/theme-and-tokens.md | — | always |
| examples/list-screen-with-pagination.md | examples/list-screen-with-pagination.md | — | always |
| examples/form-screen.md | examples/form-screen.md | — | always |
| examples/testing-recipes.md | examples/testing-recipes.md | — | always |
| examples/style-pack-swap.md | examples/style-pack-swap.md | — | always |
| examples/push-and-deep-link-routing.md | examples/push-and-deep-link-routing.md | — | mobile.deep_links or mobile.push |
| examples/onboarding-flow.md | profiles/consumer/examples/onboarding-flow.md | consumer | always |
| examples/offline-sync-queue.md | profiles/enterprise/examples/offline-sync-queue.md | enterprise | mobile.offline=offline-first |

Notes:

- Template-only (never emitted, no row): `design-styles/_catalog.md` — the selection questionnaire
  and suitability matrix read at interview M3; `templates/mobile/README.md` — kit documentation.
  The twelve `design-styles/<pack>.md` files are covered by the single `standards/design-language.md`
  row: exactly one pack is instantiated with `{{BRAND_COLOR}}`, `{{THEME_MODE}}`, one type pairing and
  concrete `AppStyle` values; the other eleven never leave the kit.
- Assembly: copy `core/*`, then `profiles/<mobile.profile>/*` into the same flat tree; the other
  profile's rows are skipped whatever their condition. No core file is overridden today — profile docs
  only ADD rules and link to the core owner. "Both profiles" is never one tree: a consumer edition and
  an enterprise edition of the same product are two generated `ai-context/` trees.
- Profile-implied keys: `mobile.iap` and `mobile.ads` are read only for `consumer`; `mobile.mdm`,
  `mobile.kiosk` and `mobile.offline=offline-first` only for `enterprise`. A consumer project that
  answers `offline-first` is recorded as `mobile.offline=cache` with a dated TODO — the core docs link
  `standards/offline-first-sync.md` under `mobile.offline=offline-first`, and that owner exists only in
  the enterprise profile, so the combination would leave dead links.
- Block-level variants are resolved in place, never as rows: `mobile.state=riverpod|bloc`,
  `mobile.backend=rest|graphql|firebase|supabase`, `mobile.local_db=drift|isar|hive|sqflite|none`,
  `mobile.offline=cache|offline-first` (core outbox contract), `mobile.crash_reporter=sentry|crashlytics|none`,
  `mobile.ci=github-actions|codemagic|bitrise|none`, `mobile.code_push=shorebird`, `mobile.tablet`,
  `mobile.background`, `mobile.native_code`, `mobile.device.<cap>`, `mobile.platform.<p>`,
  `mobile.profile=consumer|enterprise` (profile-specific links inside core docs), `auth.oauth`,
  `auth.two_factor`, `auth.biometric`, `auth.sso`, `auth.rbac`, `i18n.multi`, `theme.dark`.
- A link to a row whose condition can be false sits inside a matching `<!-- IF:key -->` block in every
  doc emitted under a weaker condition, so pruning never leaves a dead link. The generator supports one
  level of IF nesting (`mobile.profile=enterprise` inside `mobile.tablet` / `mobile.offline=offline-first`)
  and the two-term `a or b` form; a three-term condition is split into two blocks.
- INDEX rows are pruned by this table and renumbered; the generated INDEX marks profile and
  conditional entries in italics instead of wrapping them in IF blocks (same shape as the other
  templates).
