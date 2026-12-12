# Dev workflow

Coding style, lint/format toolchain, AI agent rules, and the PR quality gate. Every
item here is enforced by tooling or review — nothing is advisory.

## Coding style

- TypeScript strict (`strict: true`, `noUncheckedIndexedAccess: true`).
- HARD RULE: no `any` — use `unknown` + narrowing or a proper generic. Casting to
  `any` to silence an error is a rejected PR.
- Named exports only — a lazy route module exports `Component` (+ `loader`); `export default`
  only for a heavy in-page component loaded with `React.lazy`.
- Every public component declares an explicit `interface <Name>Props`.
- Keep components small; a file over ~200 lines is a split candidate.
- API types come from codegen, never retyped by hand (standards/types-dtos-and-codegen.md).

## ESLint (flat config) baseline

```ts
// eslint.config.ts — key rules only
rules: {
  "no-console": ["error", { allow: ["warn", "error"] }],
  "@typescript-eslint/no-explicit-any": "error",
  "no-restricted-imports": ["error", {
    paths: [
      { name: "recharts", message: "Use ChartFrame from @/components/charts." },
      { name: "sonner",   message: "Use toast from @/lib/utils/toast." },
      { name: "axios",    message: "Use @/lib/api/client." },
    ],
    patterns: [
      { group: ["../../*"],       message: "Use the @/ alias." },
      { group: ["@/features/*/*"], message: "Feature internals are private." },
    ],
  }],
  "tailwindcss/no-arbitrary-value": "error", // no w-[347px] — tokens only
},
```

- Local overrides: `components/charts/` may import `recharts`; `lib/utils/toast.ts`
  may import `sonner`. Nowhere else.
- Import-order rule: react → external → `@/lib` → `@/components` → relative
  (architecture/project-structure.md). Unused imports/vars are errors.

## Format, hooks, commits

| Tool | Rule |
|---|---|
| Prettier | default config + `prettier-plugin-tailwindcss` (class sorting); no debates |
| husky `pre-commit` | `lint-staged`: ESLint `--fix` + Prettier on staged files |
| husky `pre-push` | `npm run typecheck` (`tsc -b`): on a solution tsconfig bare `tsc --noEmit` checks nothing and exits 0. Prove it once by planting an error |
| Commits | Conventional Commits — `feat({{DOMAIN_A}}): add bulk archive`; scope = domain |
| CI | typecheck → lint → vitest → Playwright smoke → `size-limit` → `check:ai-context` |

## AI agent rules

1. Before any code: read `INDEX.md`; use its task-routing table to load only the
   files the task touches.
2. HARD RULE: never bypass the component catalog — a missing component is proposed
   for `components/*` (standards/component-system.md), never hand-rolled as a one-off.
3. HARD RULE: never hardcode a hex/px/ms value — semantic tokens only
   (standards/design-tokens.md).
4. Run the craft pass (standards/design-craft.md) on every new surface before done.
5. A change that alters a contract updates the normative doc in the SAME task.
6. Error boundaries: `errorElement` on the shell route, on the pathless child every screen sits under,
   and on each public route; a test throws inside a screen and asserts the navigation still renders
   (standards/routing-and-navigation.md §Route tree).
7. A chunk-load failure reloads the page once behind the 30 s `sessionStorage` guard; never an
   unguarded `location.reload()` (standards/errors-and-monitoring.md §Deploys and version skew).
8. A new backend error code gets its own sentence in `src/lib/api/error-messages.ts`, spelled exactly as
   emitted; refresh `BACKEND_CODES` with the API types and keep `error-messages.test.ts` green
   (standards/errors-and-monitoring.md).
9. `ApiError.requestId` shows on 5xx/unexpected-error fallbacks only, never under an expected 4xx
   message (standards/errors-and-monitoring.md §Support code).
<!-- IF:frontend.ui_kit -->
10. HARD RULE: a kit capability is reported missing only after reading `reference/ui-kit-surface.md`
   (standards/ui-kit-consumption.md).
<!-- /IF -->

### Feature build order (10 steps)

1. **Discover** — INDEX routing table; existing queries, types, catalog components (standards/widget-catalog.md).
2. **Feature folder** — `features/<domain>/` per architecture/project-structure.md; every name English (localized public URLs only through the route map).
3. **Types** — DTOs from `lib/api/generated/` (standards/types-dtos-and-codegen.md).
4. **Data** — `queryOptions()` factory + staleTime tier + prefetch (standards/data-fetching.md).
5. **Surfaces** — skeleton-first: `AsyncBoundary`/`PageSkeleton`; empty variants (standards/loading-and-skeleton.md, standards/empty-states.md).
6. **Forms** — Zod schema in `forms/*.schema.ts`; server errors via `setError` (standards/forms-and-validation.md).
7. **Mutations** — `isPending` single source; 4 pending effects; close-then-sync; optimistic + rollback (standards/mutation-and-state-contract.md); a press while its data loads holds (standards/write-safety.md).
8. **Motion** — overlay direction contract; `useMotionSafe` (standards/motion-system.md).
9. **A11y, responsive, strings** — focus contract, touch targets, label modules or i18n keys (standards/accessibility.md, standards/responsive-and-mobile.md, standards/i18n.md).
10. **Gate** — tests per development/testing.md, then the PR quality gate below.

## PR quality gate

Tick before requesting review; each line links its normative home.

**Loading** (standards/loading-and-skeleton.md)
- [ ] No "Loading…" text — `PageSkeleton`/`AsyncBoundary` wherever data mounts.
- [ ] 200ms delay guard (`useDelayedLoading`) — no sub-300ms flash.
- [ ] Skeleton mirrors the real layout (columns, KPI placement, row count).
- [ ] Drawer fresh-fetch: `staleTime: 0` + `resetKey` remount — no stale-data flash.

**Mutation** (standards/mutation-and-state-contract.md)
- [ ] `mutation.isPending` only — grep: no `useState` saving/loading flags.
- [ ] 4 pending effects: button spinner · ContentDim · overlay busy lock · settle toast.
- [ ] Close-then-sync: surface closes immediately; invalidate runs in background.
- [ ] A press that can arrive while its data loads holds and fires when it lands; no silent `if (isLoading) return` (standards/write-safety.md).
- [ ] Optimistic patch always paired with snapshot + rollback.
- [ ] Paged lists use `placeholderData: keepPreviousPage(...)`; no `(prev) => prev` / `keepPreviousData` on a key with filters.
- [ ] Row flash (600ms tone fade) on inline edit/toggle success.

**Data & API client** (standards/api-client.md · standards/data-fetching.md · standards/types-dtos-and-codegen.md)
- [ ] Headers come only from `request()`: `x-request-id` (never `x-trace-id`, which is not in the backend CORS `allowedHeaders`), and `content-type` only with a JSON body.
- [ ] A caller-cancelled request rethrows its own `AbortError` untouched: no error toast, no Sentry event; only `TimeoutError` becomes `ApiError` "timeout".
- [ ] No `retry` in `request()`; `enabled:`-gated queries show a reason, not a skeleton; a polling query stops while hidden or idle for 10 minutes.
- [ ] Lists are typed `Page<T>` / `CursorPage<T>` from `src/lib/api/types.ts`; pagination UI reads `page.pagination` and never re-derives `totalPages`.
<!-- IF:auth.enabled -->
- [ ] Cookie mode sends `x-app-platform: WEB` on every request and mirrors the `csrf` cookie (not `csrf_token`) into `x-csrf-token`, re-reading it for the post-refresh replay.
<!-- /IF -->
<!-- IF:modules.uploads -->
- [ ] Files > 5 MB go through `putToStorage` + `waitUntilReady`: `withCredentials = false`, no API headers on the presigned URL, never auto-retried, and referenced only after `READY`.
<!-- /IF -->

**Errors** (standards/errors-and-monitoring.md · standards/routing-and-navigation.md)
- [ ] Shell route, pathless screen child and every public route carry `errorElement`; section boundaries where a section can fail alone; the throw-inside-a-screen test asserts the navigation still renders.
- [ ] Chunk-load errors reload once behind the 30 s `sessionStorage` guard; storage unavailable → error page.
- [ ] Every code in `BACKEND_CODES` has its own sentence; `error-messages.test.ts` passes against the refreshed list.
- [ ] Support code (`ApiError.requestId`) only on 5xx/unexpected fallbacks — none under a 4xx message.

**Motion & overlays** (standards/motion-system.md)
- [ ] Overlays animate via `open` prop — no `{cond && <Modal />}`.
- [ ] Direction contract: drawer from its edge, modal fade+scale 0.98, sheet from bottom.
- [ ] Durations/eases from motion tokens; transform/opacity only.
- [ ] `useMotionSafe` on JS animation; reduced-motion CSS lives only in motion-system.

**Forms & inputs** (standards/forms-and-validation.md)
- [ ] Field wrapper everywhere — no raw `<input>`; 16px min font on mobile inputs.
- [ ] Autofill policy: CRUD/filter/search `autoComplete="off"` + `spellCheck={false}`; auth fields and fields with the user's own details use semantic tokens (`current-password`, `one-time-code`, `given-name`, `email`, `tel`).
- [ ] Server errors mapped via `setError` — never toast-only.
- [ ] One `useBlocker` per screen; a dirty form plus a rail click, Back and the palette each open the question (standards/versioned-writes.md).
- [ ] Dates: a calendar date travels as `YYYY-MM-DD` (range `{ from, to }`, inclusive), an instant as UTC ISO; no `Date` in form state or a request body; today = `todayIso()`, never `toISOString().slice(0, 10)` (standards/i18n.md §Dates).
<!-- IF:frontend.profile=ui -->
- [ ] Conversion-path form: every required field has a justification comment; a marketing opt-in is its own unticked, optional checkbox (standards/conversion-and-onboarding.md §Friction log).
<!-- /IF -->

<!-- IF:frontend.lead_capture -->
**Lead capture** (standards/conversion-and-onboarding.md)
- [ ] One lead-form component; every lead CTA scrolls to it (`#contact`) or opens its page — never a modal, pop-up, per-CTA route or copy.
- [ ] Lead success replaces the form in place (focus to the panel heading, next step, direct contact link) — no toast; expected response time beside submit; entity CTAs prefill the form and `lead_submitted`.
- [ ] `tel:` / `mailto:` / chat only through the channel link components — real `<a href>`, `contact_clicked` tracked without delaying navigation.
<!-- /IF -->

**A11y** (standards/accessibility.md)
- [ ] Keyboard path complete (Tab/Enter/Esc); visible focus; `aria-label` on icon-only buttons.
- [ ] Focus contract: overlay open/close returns focus; route change focuses h1; submit keeps focus while pending/after a non-field failure.
- [ ] Contrast AA; a new or retuned colour token or surface re-measures its rows in standards/design-language.md §Measured contrast; color alone never encodes state.
- [ ] Empty states use shared variants; `no-data` vs `no-results` distinguished; every `no-data` says what lands there (standards/empty-states.md).

<!-- IF:frontend.profile=admin -->
**Navigation** (standards/navigation-ia.md)
- [ ] New screen is an entry or a section of one in the nav config — no third level, no row per table.
- [ ] The section has its own URL and is reachable from the sidebar and ⌘K ("Entry › Section").
- [ ] Two-column pages: side columns use `useSmartSticky` — checked at 1024×768 and 1440×900.

**Page structure** (standards/page-types.md · standards/page-anatomy.md · standards/simplicity-checklist.md)
- [ ] Route `handle.pageType` declared — ESLint `admin/require-page-type` and `tests/router.contract.test.ts`
  green; header has ONE primary action; ≤ 6 visible sections, each a `SectionCard` with an h2.
- [ ] One Save per page (never disabled) or autosave only on imperative controls; danger zone last.
- [ ] The entry's hub page reflects the new screen (shortcut card or attention row) — standards/hub-pages.md.
- [ ] Screen checked with the LOWEST role that can reach it — no empty page, hidden vs read-only vs disabled per standards/role-simplification.md.
- [ ] Screen looked at in the preview bench at 375 / 1024 / 1440, light and dark (development/preview-bench.md).
- [ ] Screen walked in the sample-data mode through the scenario matrix's rows, as each role that reaches it (development/sample-data-mode.md).
<!-- /IF -->

**Perf** (standards/performance-budgets.md)
- [ ] Lazy routes; heavy components split; initial JS (entry + modulepreload list) within `size-limit`; preload list read in the built `index.html` after any `manualChunks`/dependency change.
- [ ] Virtualize >100 rows; pickers with >50 options use the virtualized Combobox.
- [ ] Lookups cached 10min; prefetch on intent or idle on hot paths, never on hover (standards/data-fetching.md).

**Security**
- [ ] No secrets in the bundle; env access via `lib/env.ts` only.
- [ ] `dangerouslySetInnerHTML` only sanitized; `target="_blank"` pairs with `rel="noopener noreferrer"`.
<!-- IF:theme.dark -->
- [ ] No inline `<script>` in HTML entry files — `tests/csp-policy.test.ts` (standards/design-tokens.md).
<!-- /IF -->

**Craft** (standards/design-craft.md)
- [ ] No hardcoded hex/px/ms; no Tailwind arbitrary values; no `dark:` variants.
- [ ] Brand color only on primary action / active state / focus ring.
- [ ] Toast copy = subject + verb ("Invoice saved") — no bare "Success!".
- [ ] New nav registered in `src/app/nav.config.ts`; reachable via CommandPalette; `?` shortcut cheatsheet updated if a shortcut was added.

## Anti-patterns

- Greppable rejections: `useState` pending flags, `dark:` variants, raw
  `recharts`/`sonner`/`axios` imports, Tailwind arbitrary values, `console.log`,
  `Envelope<` / `Paginated<` in feature or page files (the client owns the unwrap — standards/api-client.md).
- Skipping INDEX and pattern-matching from a page that predates a rule.

See also: development/testing.md · standards/design-craft.md ·
architecture/project-structure.md · standards/performance-budgets.md
