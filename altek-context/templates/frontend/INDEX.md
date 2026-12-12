# {{PROJECT_NAME}} — Frontend AI Context

{{ONE_LINE_DESCRIPTION}} · React + TypeScript + Vite.
<!-- IF:not frontend.ui_kit -->
Assembled as core + **{{FRONTEND_PROFILE}}** profile + **{{DESIGN_STYLE}}** style pack.
<!-- /IF -->
<!-- IF:frontend.ui_kit -->
Assembled as core + **{{FRONTEND_PROFILE}}** profile, on the design language of the **{{DESIGN_STYLE}}** kit.
<!-- /IF -->

## The 8 principles

| # | Principle | In one sentence |
|---|-----------|-----------------|
| 1 | **Instant** | Feedback within 200ms; nothing drawn and space held under 200ms (delay guard). |
| 2 | **Honest** | The UI never lies: skeletons mirror real layout; a failed read is never a zero; optimistic updates always roll back on error. |
| 3 | **Calm Density** | Admin surfaces are dense but calm; ui surfaces are airy — whitespace is a decision, not leftover. |
| 4 | **Brand Discipline** | Every visual value comes from semantic tokens; brand color only on primary/active/focus. |
| 5 | **Motion with Purpose** | Every animation answers a question — with a rich vocabulary, never a timid one. |
| 6 | **Locale-Aware** | {{PRIMARY_LOCALE}}-first copy, `Intl` formatting, translation-ready structure. |
| 7 | **Keyboard First** | Every interaction is reachable by keyboard; Cmd+K palette + shortcut registry. |
| 8 | **Crafted** | Output must read as designed by a human — [standards/design-craft.md](standards/design-craft.md) is normative. |

HARD RULE: on principle conflict the priority is A11y → Instant → Honest → Consistency → Aesthetic → Perf → Novelty.

## How to read this

First task in this repo: the Rules summary, then rows 1 to 8. Every later task: the Task routing table names what to read; read those, not everything. The numbered list is the whole catalogue in reading order.

### Meta
1. [PROJECT_MAP.md](PROJECT_MAP.md) — folder layout, locked stack, entry points.
2. [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) — sync triggers, docs not generated, planned-but-absent, open drift.

### Architecture
3. [architecture/architecture.md](architecture/architecture.md) — layers, data flow, rendering model.
4. [architecture/project-structure.md](architecture/project-structure.md) — feature-first structure, import rules.

### Design system
5. [standards/design-tokens.md](standards/design-tokens.md) — 3-tier tokens, `@theme`, dark mode attribute, theme-init file, z-index ladder.
6. [standards/design-language.md](standards/design-language.md) — the {{DESIGN_STYLE}} style pack, instantiated.
7. [standards/design-craft.md](standards/design-craft.md) — the human-designed bar + shipping checklist.
8. [standards/state-vocabulary.md](standards/state-vocabulary.md) — selected, open, focus, absent, disabled: one signal each; focus ring by control class.
9. [standards/css-and-hydration-traps.md](standards/css-and-hydration-traps.md) — silent failures: bare `[--token]`, undefined tokens, build and hydration traps.
10. [standards/component-system.md](standards/component-system.md) — canonical component catalog + composition rules.
11. [standards/ui-kit-consumption.md](standards/ui-kit-consumption.md) — pinned kit, the four consumer steps, surface file, gap register, upgrade ritual. *(conditional: frontend.ui_kit)*
12. [standards/widget-catalog.md](standards/widget-catalog.md) — CommandPalette, Stepper, Tour, NotificationCenter, …
13. [standards/anchored-layers.md](standards/anchored-layers.md) — which overlay, dismissal, toast over panel, layers inside modals.

### Loading, motion, feedback
14. [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) — 5-layer loading model, delay guard, PageSkeleton.
15. [standards/skeleton-frame.md](standards/skeleton-frame.md) — height reserved from measurement; the guard window; refetch is not loading.
16. [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) — isPending, close-then-sync, optimistic 4-step, never-optimistic classes.
17. [standards/write-safety.md](standards/write-safety.md) — one press one write, no press lost, one idempotency key per intent, no refusal unseen, focus after removal.
18. [standards/versioned-writes.md](standards/versioned-writes.md) — frozen drafts, 409 recovery per surface, truthful autosave, unsaved guard.
19. [standards/motion-system.md](standards/motion-system.md) — motion tokens, overlay directions, reduced-motion home.
20. [standards/disclosure-and-exit.md](standards/disclosure-and-exit.md) — one in-place region primitive, hold-then-drop, the review dial.
21. [standards/empty-states.md](standards/empty-states.md) — EmptyState variants and when each fires.
22. [standards/notification-and-feedback.md](standards/notification-and-feedback.md) — toast wrapper, copy rules, announcer, notification rows.

### Data & contracts
23. [standards/data-fetching.md](standards/data-fetching.md) — queryOptions factories, keys, staleTime table, freshness tiers, intent prefetch, keepPreviousPage.
24. [standards/api-client.md](standards/api-client.md) — the single typed HTTP client: header set, envelopes, errors, uploads.
25. [standards/types-dtos-and-codegen.md](standards/types-dtos-and-codegen.md) — openapi-typescript output, envelope and page shapes, DTO boundaries.
26. [standards/state-management.md](standards/state-management.md) — URL state first, narrow stores, the storage ban list.
27. [standards/forms-and-validation.md](standards/forms-and-validation.md) — RHF + Zod, field wrappers, server errors, dependent fields.
28. [standards/field-behaviours.md](standards/field-behaviours.md) — money, phone, secrets, dates, pickers, tags, uploads: what a field does when typed into.
29. [standards/routing-and-navigation.md](standards/routing-and-navigation.md) — data router, lazy routes, URL contracts, link fence.
30. [standards/auth-and-security.md](standards/auth-and-security.md) — cookie-first auth, CSRF, refresh, gates. *(conditional: auth.enabled)*
31. [standards/personal-data-on-screen.md](standards/personal-data-on-screen.md) — no person in URL or storage, masking, reveal, signed links, one-time tokens, console.
32. [standards/realtime.md](standards/realtime.md) — WebSocket hooks, or SSE hints with a `fetch` reader. *(conditional: modules.realtime)*

### Quality
33. [standards/accessibility.md](standards/accessibility.md) — WCAG 2.2 AA, focus contract, composites, announcer.
34. [standards/responsive-and-mobile.md](standards/responsive-and-mobile.md) — breakpoints, touch zoom floor, capability over width, containers.
35. [standards/performance-budgets.md](standards/performance-budgets.md) — Core Web Vitals + bundle caps, CI gate.
36. [standards/errors-and-monitoring.md](standards/errors-and-monitoring.md) — error boundaries, message precedence, 5xx-only support code, version skew, Sentry.
37. [standards/i18n.md](standards/i18n.md) — Mode A labels vs Mode B i18n lib, casing, collation, matching.

### Profile
38. [standards/admin-shell.md](standards/admin-shell.md) — sidebar/topbar shell, nav registry. *(admin profile)*
39. [standards/navigation-ia.md](standards/navigation-ia.md) — sidebar entries, tabs vs section menu, Settings hub, peek-first records. *(admin profile)*
40. [standards/page-types.md](standards/page-types.md) — every screen is ONE page type; anatomy, thresholds, variants. *(admin profile)*
41. [standards/page-anatomy.md](standards/page-anatomy.md) — header slots, one primary action, section cards, save contract, danger zone last. *(admin profile)*
42. [standards/hub-pages.md](standards/hub-pages.md) — the overview page of a work area. *(admin profile)*
43. [standards/home-composition.md](standards/home-composition.md) — one Home of gated blocks, persona order, the owner's view. *(admin profile)*
44. [standards/role-simplification.md](standards/role-simplification.md) — hide / read-only / disabled decision, no empty pages, landing per role. *(admin profile)*
45. [standards/access-on-screen.md](standards/access-on-screen.md) — own against others, routes from the menu, module gates, money by role. *(admin profile)*
46. [standards/simplicity-checklist.md](standards/simplicity-checklist.md) — cognitive-load gates + the per-page PR checklist. *(admin profile)*
47. [standards/small-panel.md](standards/small-panel.md) — what a small panel leaves out, team shortcuts, staff accounts, go-live. *(admin profile)*
48. [standards/honest-data.md](standards/honest-data.md) — failed read is never zero, the number is the list it opens, capability honesty. *(admin profile)*
49. [standards/data-table-standard.md](standards/data-table-standard.md) — the ONE DataTable, URL state, saved views. *(admin profile)*
50. [standards/table-behaviours.md](standards/table-behaviours.md) — widths, rows, row actions, bulk bar, paging, phones. *(admin profile)*
51. [standards/filters-and-search.md](standards/filters-and-search.md) — one toolbar row, first-row budget, filter details. *(admin profile)*
52. [standards/crud-surfaces.md](standards/crud-surfaces.md) — inline/drawer/modal/page decision, `?panel=` contract, long-page outline. *(admin profile)*
53. [standards/drawer-lifecycle.md](standards/drawer-lifecycle.md) — forms mount from a loaded record, closing, peek, quick create. *(admin profile)*
54. [standards/critical-actions.md](standards/critical-actions.md) — the dangerous-action ladder, record action matrix, reversals, transitions, review flows. *(admin profile)*
55. [standards/trash-and-restore.md](standards/trash-and-restore.md) — trash view, restore, visibility before cleanup. *(admin profile)*
56. [standards/records-and-language.md](standards/records-and-language.md) — record chrome, identity, traceability, audit in sentences, one time zone. *(admin profile)*
57. [standards/import-export.md](standards/import-export.md) — decisions on record: scope with a count, column mapping by index. *(admin profile)*
58. [standards/keyboard-and-palette.md](standards/keyboard-and-palette.md) — one listener, palette, composites, topbar and sidebar conventions. *(admin profile)*
59. [standards/panel-motion.md](standards/panel-motion.md) — what moves in a panel, overlay numbers, switching tabs without a page load. *(admin profile)*
60. [standards/resource-screens.md](standards/resource-screens.md) — lists driven by `ResourceConfig`, pinned to OpenAPI. *(admin profile; conditional: frontend.generic_resources)*
61. [standards/content-editor.md](standards/content-editor.md) — CMS editor, reorder mode, registries, blocks, rich text. *(admin profile; conditional: frontend.cms)*
62. [standards/content-languages.md](standards/content-languages.md) — translation tabs, RTL inputs, completeness, UI message overrides. *(admin profile; conditional: frontend.cms)*
63. [standards/media-library.md](standards/media-library.md) — upload queue, picker, focal point, usages. *(admin profile; conditional: frontend.cms)*
64. [standards/dashboard-and-charts.md](standards/dashboard-and-charts.md) — ChartFrame, KpiTile, refetch rules. *(admin profile)*
65. [standards/chart-behaviours.md](standards/chart-behaviours.md) — fit, one entrance, donut, colour validation, KPI rows. *(admin profile)*
66. [standards/admin-ux-conventions.md](standards/admin-ux-conventions.md) — density, bulk actions, undo, export. *(admin profile)*
67. [standards/approval-inbox.md](standards/approval-inbox.md) — enough to decide, no lying counters. *(admin profile; conditional: backend.approvals)*
68. [standards/scope-selector.md](standards/scope-selector.md) — several companies under one sign-in. *(admin profile; conditional: frontend.scope_selector)*
69. [standards/step-up-ux.md](standards/step-up-ux.md) — HIGH and CRITICAL on the client, one controller seam. *(admin profile; conditional: auth.step_up_levels)*
70. [standards/boards-queues-calendars.md](standards/boards-queues-calendars.md) — board moves, non-drag path, queues, calendars. *(admin profile; conditional: frontend.boards)*
71. [standards/document-editor.md](standards/document-editor.md) — a save is a person's act; templates version, documents freeze. *(admin profile; conditional: frontend.document_editor)*
72. [standards/field-screens.md](standards/field-screens.md) — one-handed, outdoors, offline queue. *(admin profile; conditional: frontend.field_screens)*
73. [standards/app-shell-ui.md](standards/app-shell-ui.md) — public app shell, header, footer, one nav model, bottom bar. *(ui profile)*
74. [standards/marketing-and-landing.md](standards/marketing-and-landing.md) — hero, first-screen budget, sections, honesty. *(ui profile)*
75. [standards/marketing-widgets.md](standards/marketing-widgets.md) — hero carousel, count-up, card carousel, showcase, comparison slider. *(ui profile)*
76. [standards/reveal-and-motion.md](standards/reveal-and-motion.md) — reveal failure rules, compositor-only motion. *(ui profile)*
77. [standards/images-and-media.md](standards/images-and-media.md) — one image primitive, embeds, ambient video, icons. *(ui profile)*
78. [standards/feedback-in-place.md](standards/feedback-in-place.md) — no toast library on public pages. *(ui profile)*
79. [standards/public-rendering.md](standards/public-rendering.md) — real status codes, one read boundary, no de-opt. *(ui profile; conditional: frontend.rendering=next)*
80. [standards/seo-meta-and-social.md](standards/seo-meta-and-social.md) — meta, OG, share images, structured data. *(ui profile)*
81. [standards/analytics-and-consent.md](standards/analytics-and-consent.md) — third-party register, consent-gated analytics. *(ui profile)*
82. [standards/conversion-and-onboarding.md](standards/conversion-and-onboarding.md) — signup and first-run funnels, state-aware CTAs. *(ui profile)*
83. [standards/lead-forms.md](standards/lead-forms.md) — anti-spam, phone, error timing, contact channels. *(ui profile; conditional: frontend.lead_capture)*
84. [standards/multilingual.md](standards/multilingual.md) — language at `/`, switcher, fallback content, RTL. *(ui profile; conditional: i18n.multi)*
85. [standards/cms-driven-pages.md](standards/cms-driven-pages.md) — sections, tones, empty data removes, content as data, per-device sections, a client's palette. *(ui profile; conditional: frontend.cms)*
86. [standards/design-source-map.md](standards/design-source-map.md) — a client-approved design export: port, never paste, one row per file and delta. *(ui profile; conditional: frontend.design_export)*

### Development
87. [development/testing.md](development/testing.md) — Vitest + RTL + MSW + Playwright + vitest-axe.
88. [development/browser-proof.md](development/browser-proof.md) — defects a green suite cannot see, source fences, widths, timings under load, lean tier.
89. [development/dev-workflow.md](development/dev-workflow.md) — lint, CI, definition of done.
90. [development/sample-data-mode.md](development/sample-data-mode.md) — the whole panel on synthetic data: fake transport, role and scenario strip, never in a build. *(admin profile)*
91. [development/preview-bench.md](development/preview-bench.md) — screens behind a login: widths, themes, roles, held reads, CSP check. *(admin profile)*
92. [development/state-scan.md](development/state-scan.md) — every key in its loading state: asserted, in a real browser. *(admin profile)*
93. [development/scenario-matrix.md](development/scenario-matrix.md) — every page type in every state, proof per cell. *(admin profile)*
94. [development/contract-tests.md](development/contract-tests.md) — fences over what the client mirrors from the backend. *(admin profile)*
95. [development/browser-audit-sweep.md](development/browser-audit-sweep.md) — every role × route, measured. *(admin profile)*
96. [development/site-audit-sweep.md](development/site-audit-sweep.md) — every page at 15 widths before launch, measured. *(ui profile)*

### Examples
97. [examples/README.md](examples/README.md) — how to use the examples; grow them with real features.
98. [examples/motion-recipes.md](examples/motion-recipes.md) — copy-paste motion patterns. *(conditional: not frontend.ui_kit)*
99. [examples/skeleton-gallery.md](examples/skeleton-gallery.md) — every PageSkeleton variant rendered. *(conditional: not frontend.ui_kit)*
100. [examples/style-pack-swap.md](examples/style-pack-swap.md) — swapping the style pack, slots only. *(conditional: not frontend.ui_kit)*
101. [examples/wizard-flow.md](examples/wizard-flow.md) — multi-step form with Stepper.
102. [examples/admin-users-page.md](examples/admin-users-page.md) — full list page reference. *(admin profile)*
103. [examples/admin-dashboard.md](examples/admin-dashboard.md) — KPI + chart dashboard reference. *(admin profile)*
104. [examples/admin-hub-page.md](examples/admin-hub-page.md) — work-area overview page reference. *(admin profile)*
105. [examples/admin-settings-hub.md](examples/admin-settings-hub.md) — Settings hub with section menu and annotated sections. *(admin profile)*
106. [examples/admin-record-page.md](examples/admin-record-page.md) — sectioned record page reference. *(admin profile)*
107. [examples/ui-landing-page.md](examples/ui-landing-page.md) — landing page reference. *(ui profile)*
108. [examples/ui-settings-form.md](examples/ui-settings-form.md) — settings form reference. *(ui profile)*

## Rules summary (most violated)

- **Loading:** 200ms delay guard with the space held; the frame reserves measured height; no surface ever renders with undefined data ([standards/skeleton-frame.md](standards/skeleton-frame.md)).
- **Writes:** one press is one write through the single-flight wrapper, a press while its data loads waits and is never dropped, `isPending` is the only pending source, close-then-sync; money, stock, order state and hosts are never optimistic ([standards/write-safety.md](standards/write-safety.md)).
- **No refusal unseen:** every server refusal lands where the person is looking, typed words kept; a draft is never replaced by incoming data ([standards/versioned-writes.md](standards/versioned-writes.md)).
- **State signals:** a fill means selected and nothing else; focus indicator by control class ([standards/state-vocabulary.md](standards/state-vocabulary.md)).
- **Tokens only:** no hard-coded hex/px/ms; dark mode via `[data-theme="dark"]`, no `dark:`; no bare `[--token]`; the style pack fills ONLY its slots ([standards/design-tokens.md](standards/design-tokens.md)).
- **Empty states:** `<EmptyState variant>` mandatory; `hasActiveFilters ? "no-results" : "no-data"` ([standards/empty-states.md](standards/empty-states.md)).
- **Data:** server state lives in TanStack Query only; `queryOptions()` factory per domain; prefetch on intent, never on hover ([standards/data-fetching.md](standards/data-fetching.md)).
- **Personal data:** a term that can identify a person never reaches a URL, storage, log or toast ([standards/personal-data-on-screen.md](standards/personal-data-on-screen.md)).
- **Proof:** open it in a browser and click the flow; green tests say the code agrees with itself ([development/browser-proof.md](development/browser-proof.md)).
- **Honest panels:** a failed read is never 0; own-record grants never open a panel about others ([standards/honest-data.md](standards/honest-data.md), [standards/access-on-screen.md](standards/access-on-screen.md)). *(admin profile)*
- **Simplicity:** one page type per screen, one primary action, tested with the lowest role ([standards/simplicity-checklist.md](standards/simplicity-checklist.md)). *(admin profile)*

## Task routing

| Task | Read first (in order) |
|---|---|
| First task in this repo | [PROJECT_MAP.md](PROJECT_MAP.md) → [standards/design-tokens.md](standards/design-tokens.md) → [standards/component-system.md](standards/component-system.md) → [standards/design-craft.md](standards/design-craft.md) |
| New page / route | [standards/routing-and-navigation.md](standards/routing-and-navigation.md) → [standards/skeleton-frame.md](standards/skeleton-frame.md) → [standards/design-craft.md](standards/design-craft.md) |
| New form | [standards/forms-and-validation.md](standards/forms-and-validation.md) → [standards/field-behaviours.md](standards/field-behaviours.md) → [standards/write-safety.md](standards/write-safety.md) |
| New mutation | [standards/write-safety.md](standards/write-safety.md) → [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) → [standards/versioned-writes.md](standards/versioned-writes.md) |
| Overlay, select in a drawer | [standards/anchored-layers.md](standards/anchored-layers.md) → [standards/motion-system.md](standards/motion-system.md) |
| Expand or collapse in place | [standards/disclosure-and-exit.md](standards/disclosure-and-exit.md) → [standards/state-vocabulary.md](standards/state-vocabulary.md) |
| Personal or sensitive data on screen | [standards/personal-data-on-screen.md](standards/personal-data-on-screen.md) → [standards/auth-and-security.md](standards/auth-and-security.md) *(conditional: auth.enabled)* |
| New screen / menu entry | [standards/navigation-ia.md](standards/navigation-ia.md) *(admin profile)* → [standards/admin-shell.md](standards/admin-shell.md) → [standards/access-on-screen.md](standards/access-on-screen.md) |
| New admin page / section layout | [standards/page-types.md](standards/page-types.md) *(admin profile)* → [standards/page-anatomy.md](standards/page-anatomy.md) → [standards/simplicity-checklist.md](standards/simplicity-checklist.md) |
| Home or work-area overview | [standards/home-composition.md](standards/home-composition.md) *(admin profile)* → [standards/hub-pages.md](standards/hub-pages.md) → [standards/honest-data.md](standards/honest-data.md) |
| Permission-dependent UI | [standards/access-on-screen.md](standards/access-on-screen.md) *(admin profile)* → [standards/role-simplification.md](standards/role-simplification.md) → [standards/auth-and-security.md](standards/auth-and-security.md) |
| New table / list | [standards/table-behaviours.md](standards/table-behaviours.md) *(admin profile)* → [standards/data-table-standard.md](standards/data-table-standard.md) → [standards/filters-and-search.md](standards/filters-and-search.md) |
| Dangerous action, delete, confirm | [standards/critical-actions.md](standards/critical-actions.md) *(admin profile)* → [standards/trash-and-restore.md](standards/trash-and-restore.md) → [standards/step-up-ux.md](standards/step-up-ux.md) *(conditional: auth.step_up_levels)* |
| Drawer or quick create | [standards/drawer-lifecycle.md](standards/drawer-lifecycle.md) *(admin profile)* → [standards/crud-surfaces.md](standards/crud-surfaces.md) |
| KPI, chart, dashboard | [standards/honest-data.md](standards/honest-data.md) *(admin profile)* → [standards/chart-behaviours.md](standards/chart-behaviours.md) → [standards/dashboard-and-charts.md](standards/dashboard-and-charts.md) |
| Style / theme change | [standards/design-tokens.md](standards/design-tokens.md) → [standards/design-language.md](standards/design-language.md) → [examples/style-pack-swap.md](examples/style-pack-swap.md) *(conditional: not frontend.ui_kit)* |
| New widget / component | [standards/component-system.md](standards/component-system.md) → [standards/widget-catalog.md](standards/widget-catalog.md) → [standards/motion-system.md](standards/motion-system.md) |
| Performance issue | [standards/performance-budgets.md](standards/performance-budgets.md) → [standards/data-fetching.md](standards/data-fetching.md) |
| Kit upgrade, or "the kit cannot do X" | [standards/ui-kit-consumption.md](standards/ui-kit-consumption.md) *(conditional: frontend.ui_kit)* → [standards/component-system.md](standards/component-system.md) |
| Before calling a screen done | [development/browser-proof.md](development/browser-proof.md) → [development/site-audit-sweep.md](development/site-audit-sweep.md) *(ui profile)* → [development/sample-data-mode.md](development/sample-data-mode.md) *(admin profile)* → [development/preview-bench.md](development/preview-bench.md) *(admin profile)* → [development/scenario-matrix.md](development/scenario-matrix.md) *(admin profile)* |
| Catalog-like resource or CMS content | [standards/resource-screens.md](standards/resource-screens.md) *(admin profile; conditional: frontend.generic_resources)* → [standards/content-editor.md](standards/content-editor.md) *(admin profile; conditional: frontend.cms)* |
| Public page, reveal, SEO | [standards/public-rendering.md](standards/public-rendering.md) *(ui profile; conditional: frontend.rendering=next)* → [standards/reveal-and-motion.md](standards/reveal-and-motion.md) *(ui profile)* → [standards/seo-meta-and-social.md](standards/seo-meta-and-social.md) *(ui profile)* |
| Lead form, CTA or contact link | [standards/lead-forms.md](standards/lead-forms.md) *(ui profile; conditional: frontend.lead_capture)* → [standards/conversion-and-onboarding.md](standards/conversion-and-onboarding.md) *(ui profile)* → [standards/analytics-and-consent.md](standards/analytics-and-consent.md) *(ui profile)* |

---

Generated with altek-context v{{KIT_VERSION}} on {{GENERATED_DATE}}
