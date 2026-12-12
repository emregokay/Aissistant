# MANIFEST — frontend template

Single source of file mapping and conditionality (format: META_RULES §9). Assembly =
**core + ONE profile + ONE design style** → flat `ai-context/`
([../../ORCHESTRATOR.md](../../ORCHESTRATOR.md) §Assembly). Collision rule: profile
replaces core. Rows are in generated INDEX reading order. `Condition` uses
[../../DISCOVERY.md](../../DISCOVERY.md) keys; `always` = unconditional.

| Generated path | Template source | Profile | Condition |
|---|---|---|---|
| **— Meta —** | | | |
| INDEX.md | INDEX.md | — | always |
| PROJECT_MAP.md | PROJECT_MAP.md | — | always |
| MAINTENANCE_NOTES.md | MAINTENANCE_NOTES.md | — | always |
| **— Architecture —** | | | |
| architecture/architecture.md | core/architecture.md | — | always |
| architecture/project-structure.md | core/project-structure.md | — | always |
| **— Design system —** | | | |
| standards/design-tokens.md | core/design-tokens.md | — | always |
| standards/design-language.md | design-styles/&lt;chosen&gt;.md | — | always (exactly one style, instantiated) |
| standards/design-craft.md | core/design-craft.md | — | always |
| standards/state-vocabulary.md | core/state-vocabulary.md | — | always |
| standards/css-and-hydration-traps.md | core/css-and-hydration-traps.md | — | always |
| standards/component-system.md | core/component-system.md | — | always |
| standards/ui-kit-consumption.md | core/ui-kit-consumption.md | — | frontend.ui_kit |
| standards/widget-catalog.md | core/widget-catalog.md | — | always |
| standards/anchored-layers.md | core/anchored-layers.md | — | always |
| **— Loading, motion, feedback —** | | | |
| standards/loading-and-skeleton.md | core/loading-and-skeleton.md | — | always |
| standards/skeleton-frame.md | core/skeleton-frame.md | — | always |
| standards/mutation-and-state-contract.md | core/mutation-and-state-contract.md | — | always |
| standards/write-safety.md | core/write-safety.md | — | always |
| standards/versioned-writes.md | core/versioned-writes.md | — | always |
| standards/motion-system.md | core/motion-system.md | — | always |
| standards/disclosure-and-exit.md | core/disclosure-and-exit.md | — | always |
| standards/empty-states.md | core/empty-states.md | — | always |
| standards/notification-and-feedback.md | core/notification-and-feedback.md | — | always |
| **— Data & contracts —** | | | |
| standards/data-fetching.md | core/data-fetching.md | — | always |
| standards/api-client.md | core/api-client.md | — | always |
| standards/types-dtos-and-codegen.md | core/types-dtos-and-codegen.md | — | always |
| standards/state-management.md | core/state-management.md | — | always |
| standards/forms-and-validation.md | core/forms-and-validation.md | — | always |
| standards/field-behaviours.md | core/field-behaviours.md | — | always |
| standards/routing-and-navigation.md | core/routing-and-navigation.md | — | always |
| standards/auth-and-security.md | core/auth-and-security.md | — | auth.enabled |
| standards/personal-data-on-screen.md | core/personal-data-on-screen.md | — | always |
| standards/realtime.md | core/realtime-websocket.md | — | modules.realtime=ws |
| standards/realtime.md | core/realtime-sse.md | — | modules.realtime=sse |
| **— Quality —** | | | |
| standards/accessibility.md | core/accessibility.md | — | always |
| standards/responsive-and-mobile.md | core/responsive-and-mobile.md | — | always |
| standards/performance-budgets.md | core/performance-budgets.md | — | always |
| standards/errors-and-monitoring.md | core/errors-and-monitoring.md | — | always |
| standards/i18n.md | core/i18n.md | — | always (dual-mode doc; single-locale mode included) |
| **— Profile: admin —** | | | |
| standards/admin-shell.md | profiles/admin/admin-shell.md | admin | always |
| standards/navigation-ia.md | profiles/admin/navigation-ia.md | admin | always |
| standards/page-types.md | profiles/admin/page-types.md | admin | always |
| standards/page-anatomy.md | profiles/admin/page-anatomy.md | admin | always |
| standards/hub-pages.md | profiles/admin/hub-pages.md | admin | always |
| standards/home-composition.md | profiles/admin/home-composition.md | admin | always |
| standards/role-simplification.md | profiles/admin/role-simplification.md | admin | always |
| standards/access-on-screen.md | profiles/admin/access-on-screen.md | admin | always |
| standards/simplicity-checklist.md | profiles/admin/simplicity-checklist.md | admin | always |
| standards/small-panel.md | profiles/admin/small-panel.md | admin | always |
| standards/honest-data.md | profiles/admin/honest-data.md | admin | always |
| standards/data-table-standard.md | profiles/admin/data-table-standard.md | admin | always |
| standards/table-behaviours.md | profiles/admin/table-behaviours.md | admin | always |
| standards/filters-and-search.md | profiles/admin/filters-and-search.md | admin | always |
| standards/crud-surfaces.md | profiles/admin/crud-surfaces.md | admin | always |
| standards/drawer-lifecycle.md | profiles/admin/drawer-lifecycle.md | admin | always |
| standards/critical-actions.md | profiles/admin/critical-actions.md | admin | always |
| standards/trash-and-restore.md | profiles/admin/trash-and-restore.md | admin | always |
| standards/records-and-language.md | profiles/admin/records-and-language.md | admin | always |
| standards/import-export.md | profiles/admin/import-export.md | admin | always |
| standards/keyboard-and-palette.md | profiles/admin/keyboard-and-palette.md | admin | always |
| standards/panel-motion.md | profiles/admin/panel-motion.md | admin | always |
| standards/resource-screens.md | profiles/admin/resource-screens.md | admin | frontend.generic_resources |
| standards/content-editor.md | profiles/admin/content-editor.md | admin | frontend.cms |
| standards/content-languages.md | profiles/admin/content-languages.md | admin | frontend.cms |
| standards/media-library.md | profiles/admin/media-library.md | admin | frontend.cms |
| standards/dashboard-and-charts.md | profiles/admin/dashboard-and-charts.md | admin | always |
| standards/chart-behaviours.md | profiles/admin/chart-behaviours.md | admin | always |
| standards/admin-ux-conventions.md | profiles/admin/admin-ux-conventions.md | admin | always |
| standards/approval-inbox.md | profiles/admin/approval-inbox.md | admin | backend.approvals |
| standards/scope-selector.md | profiles/admin/scope-selector.md | admin | frontend.scope_selector |
| standards/step-up-ux.md | profiles/admin/step-up-ux.md | admin | auth.step_up_levels |
| standards/boards-queues-calendars.md | profiles/admin/boards-queues-calendars.md | admin | frontend.boards |
| standards/document-editor.md | profiles/admin/document-editor.md | admin | frontend.document_editor |
| standards/field-screens.md | profiles/admin/field-screens.md | admin | frontend.field_screens |
| **— Profile: ui —** | | | |
| standards/app-shell-ui.md | profiles/ui/app-shell-ui.md | ui | always |
| standards/marketing-and-landing.md | profiles/ui/marketing-and-landing.md | ui | always |
| standards/marketing-widgets.md | profiles/ui/marketing-widgets.md | ui | always |
| standards/reveal-and-motion.md | profiles/ui/reveal-and-motion.md | ui | always |
| standards/images-and-media.md | profiles/ui/images-and-media.md | ui | always |
| standards/feedback-in-place.md | profiles/ui/feedback-in-place.md | ui | always |
| standards/public-rendering.md | profiles/ui/public-rendering.md | ui | frontend.rendering=next |
| standards/seo-meta-and-social.md | profiles/ui/seo-meta-and-social.md | ui | always |
| standards/analytics-and-consent.md | profiles/ui/analytics-and-consent.md | ui | always |
| standards/conversion-and-onboarding.md | profiles/ui/conversion-and-onboarding.md | ui | always |
| standards/lead-forms.md | profiles/ui/lead-forms.md | ui | frontend.lead_capture |
| standards/multilingual.md | profiles/ui/multilingual.md | ui | i18n.multi |
| standards/cms-driven-pages.md | profiles/ui/cms-driven-pages.md | ui | frontend.cms |
| standards/design-source-map.md | profiles/ui/design-source-map.md | ui | frontend.design_export |
| **— Development —** | | | |
| development/testing.md | core/testing.md | — | always |
| development/browser-proof.md | core/browser-proof.md | — | always |
| development/dev-workflow.md | core/dev-workflow.md | — | always |
| development/sample-data-mode.md | profiles/admin/sample-data-mode.md | admin | always |
| development/preview-bench.md | profiles/admin/preview-bench.md | admin | always |
| development/state-scan.md | profiles/admin/state-scan.md | admin | always |
| development/scenario-matrix.md | profiles/admin/scenario-matrix.md | admin | always |
| development/contract-tests.md | profiles/admin/contract-tests.md | admin | always |
| development/browser-audit-sweep.md | profiles/admin/browser-audit-sweep.md | admin | always |
| development/site-audit-sweep.md | profiles/ui/site-audit-sweep.md | ui | always |
| **— Examples —** | | | |
| examples/README.md | examples/README.md | — | always |
| examples/motion-recipes.md | examples/motion-recipes.md | — | not frontend.ui_kit |
| examples/skeleton-gallery.md | examples/skeleton-gallery.md | — | not frontend.ui_kit |
| examples/style-pack-swap.md | examples/style-pack-swap.md | — | not frontend.ui_kit |
| examples/wizard-flow.md | examples/wizard-flow.md | — | always |
| examples/admin-users-page.md | examples/admin-users-page.md | admin | always |
| examples/admin-dashboard.md | examples/admin-dashboard.md | admin | always |
| examples/admin-hub-page.md | examples/admin-hub-page.md | admin | always |
| examples/admin-settings-hub.md | examples/admin-settings-hub.md | admin | always |
| examples/admin-record-page.md | examples/admin-record-page.md | admin | always |
| examples/ui-landing-page.md | examples/ui-landing-page.md | ui | always |
| examples/ui-settings-form.md | examples/ui-settings-form.md | ui | always |

Notes:

- `design-styles/_catalog.md` (template-only) drives style selection; it is NOT
  emitted. Exactly one `design-styles/<style>.md` is instantiated as
  `standards/design-language.md` with `{{BRAND_COLOR}}`, `{{THEME_MODE}}` and concrete
  token values filled.
- "Both profiles" (fullstack with two frontends) = two separate `ai-context/` trees;
  profiles are never merged into one tree.
- `templates/frontend/README.md` is kit documentation — never emitted.
- Lane and family overlays add rows beyond this table: `catalog/README.md` in the kit.
- `design-styles/editorial-soft.md` joined the catalog in 3.3.0. `core/realtime-websocket.md` and `core/realtime-sse.md` are two sources of one generated path.
