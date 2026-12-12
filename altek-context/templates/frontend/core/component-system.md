# Component System — Canonical Catalog

Baseline: React + TypeScript + **Radix primitives + Tailwind v4 semantic tokens** with a
**project-owned, catalogued** component set — not a shadcn dump. Radix supplies behavior
(keyboard, focus trap, ARIA); this project supplies the visual and state contracts.
Referencing shadcn patterns is fine; copying a kit wholesale is forbidden — every
component enters through this catalog with a contract row.

HARD RULE: pages and features import components ONLY from the catalog barrels
(`@/components/*`). A component without a catalog row does not exist.
<!-- IF:frontend.ui_kit -->

When an external kit is consumed, the kit's catalog IS this catalog: features import from
the kit's namespaces, project-local additions live in `src/components/local/` and get a row
below, and the kit is never patched locally —
[standards/ui-kit-consumption.md](standards/ui-kit-consumption.md).
<!-- /IF -->

## Placement

| Folder | Contents |
|---|---|
| `src/components/ui/` | primitives & overlays: Button, fields, Drawer, Modal, Sheet, pickers, Tour |
| `src/components/data/` | DataTable, Pagination, KpiTile |
| `src/components/feedback/` | AsyncBoundary, PageSkeleton, EmptyState, ContentDim, Toaster, NotificationCenter |
| `src/components/layout/` | PageShell, app shells, nav |
| `src/components/charts/` | ChartFrame + chart building blocks |

## Canonical catalog (minimum set for every project)

| Component | Contract summary |
|---|---|
| `Button` | `variant`, `size`, `leftIcon/rightIcon`, `loading` (spinner + `aria-disabled="true"` + `aria-busy="true"`; stays focusable; activation is cancelled — `preventDefault()` on click and `onClick` not called; Enter on the button and Enter in a form field arrive as that same click — so nothing resubmits; label stays fixed — text-flip forbidden), `disabledReason` (`aria-disabled` + the reason as text wired by `aria-describedby`; stays focusable) — native `disabled` only behind a `ConfirmDialog` typed-name gate, never for pending: a focused button that turns `disabled` loses focus to `<body>`, so after a failed submit or a Save that keeps the page open, a screen-reader user loses their place and the announced error has no context |
| `IconButton` | icon-only; `aria-label` required; `disabledReason` shows as a tooltip on hover AND keyboard focus |
| `Badge` | `tone: success \| warning \| danger \| info \| neutral` |
| `Card` | surface + padding variants; `header` / `footer` slots |
| `PageShell` | `title`, `subtitle`, `actions`, `breadcrumb`; `isLoading` renders `PageSkeleton` (admin profile: the `PageHeader` slots instead of `actions`/`breadcrumb`) |
| `DataTable` | ONE wrapper over TanStack Table v8 headless; server-side sort/filter/pagination; all table state in searchParams; skeleton = real column widths, 10 ghost rows |
| `Pagination` | `total`, `page`, `onPageChange`, `isLoading` |
| `Drawer` | Radix Dialog; `side (right \| left \| bottom)`, `open`/`onOpenChange`, `resetKey` (keyed remount), `busy` (close-lock while pending); bottom sheet on mobile |
| `Modal` | `open`/`onOpenChange`, `size`, `footer` slot, `resetKey`, `busy`; fullscreen sheet on mobile |
| `Sheet` | gesture-dismissable bottom sheet; snap points; slides from bottom |
| `ConfirmDialog` | confirm/cancel + `destructive`; confirm button takes `loading` |
| `AsyncBoundary` | one contract for query `isLoading` + `error` + empty; `skeleton` + `emptyVariant` props |
| `PageSkeleton` | variants `list \| detail \| dashboard \| drawer \| form \| hub` (`hub`: admin hub pages) + `rows/kpis/fields` props — single skeleton source ([standards/loading-and-skeleton.md](standards/loading-and-skeleton.md)) |
| `EmptyState` | `variant: no-data \| no-results \| no-permission \| error-loading \| onboarding` ([standards/empty-states.md](standards/empty-states.md)) |
| `ContentDim` | mutation-pending body overlay: opacity + `pointer-events-none` + `aria-busy` |
| `CommandPalette` | cmdk; ⌘K / Ctrl+K; groups navigation/actions/search + recents → [standards/widget-catalog.md](standards/widget-catalog.md) |
| `Combobox` | async select: 250ms debounce, min 2 chars, skeleton option rows, create-inline → widget catalog |
| `TagInput` | chip multi-value input; paste-split, dedupe → widget catalog |
| `DatePicker` / `DateRangePicker` | presets column; value encoding → widget catalog |
| `FileUpload` | drag-drop zone, validation BEFORE upload, per-file progress + retry → widget catalog |
| `Stepper` | wizard progress: `steps`, `active`; completed steps clickable ([examples/wizard-flow.md](examples/wizard-flow.md)) |
| `Tour` | spotlight onboarding, max 5 steps, dismiss-forever → widget catalog |
| `NotificationCenter` | bell + unread badge + popover list → widget catalog |
| `KpiTile` | label, count-up value (600ms, once), delta badge, optional sparkline, skeleton, click → filtered list |
| `ChartFrame` | the ONLY Recharts entry point — raw Recharts imports in pages forbidden; skeleton = fixed-height frame + axis ghost + 3 ghost bars |
| `Toaster` | single toast provider (sonner) behind `@/lib/utils/toast` ([standards/notification-and-feedback.md](standards/notification-and-feedback.md)) |
| Form fields (`TextField`, `TextareaField`, `SelectField`, …) | label + hint + error wrapper; raw `<input>` forbidden ([standards/forms-and-validation.md](standards/forms-and-validation.md)) |

<!-- IF:frontend.profile=admin -->
`DataTable`'s full contract (saved views, bulk bar, export, density) is normative in
[standards/data-table-standard.md](standards/data-table-standard.md). Admin page chrome lives in
`src/components/layout/`; `PageShell` renders it from the route's `handle.pageType`
([standards/page-types.md](standards/page-types.md)):

| Component | Contract summary |
|---|---|
| `PageHeader` | slots `title` (never truncated), `primaryAction` (max ONE), `secondaryActions` (≤ 2), `overflow` (one menu), `summary` (≤ 4 facts); no breadcrumb slot — the Topbar renders it ([standards/page-anatomy.md](standards/page-anatomy.md) §Page header) |
| `SectionCard` | `id`, `heading` (h2), `description` (one line), `actions` (≤ 2, inside the card), `footer`, `tone` (`danger` on the Danger zone only), `layout` (`annotated` on Settings), `children`; the ONLY body container on Record/Editor/Settings pages ([standards/page-anatomy.md](standards/page-anatomy.md)) |
| `FooterBar` | sticky end bar of Editor/Settings (Cancel · Save) and Wizard (Back · Next) pages; `status` = the inline "Saved · 14:02" ([standards/page-anatomy.md](standards/page-anatomy.md) §Save contract) |
| `PageOutline` | "On this page": `sections` (`{ id, label, hasError? }[]`), `variant` `rail \| row` ([standards/crud-surfaces.md](standards/crud-surfaces.md) §Long edit pages) |
| `SectionMenu` | grouped section menu of one filtered `NavItem` (`useNavEntry`, [standards/admin-shell.md](standards/admin-shell.md)); a native grouped `<select>` below a 52rem container ([standards/navigation-ia.md](standards/navigation-ia.md) §3) |
| `AttentionQueue` | list of `{ label, count, href, tone }` rows linking to filtered lists; first block of every hub page ([standards/hub-pages.md](standards/hub-pages.md)) |
<!-- /IF -->

## Decision tree (run in order, stop at first hit)

1. **In the catalog?** Use it. Do not write a new component.
2. **Variant enough?** Extend the existing component with a cva-style class-map variant —
   never a switch-case, never a fork.
3. **Genuinely new?** Give it a domain-specific name (`SponsorPreviewCard`;
   `GenericCard` / `Wrapper2` forbidden), add a catalog row, ship its skeleton counterpart.
4. **Needs an interactive primitive** (dialog, dropdown, popover, select, tabs, tooltip,
   switch)? Never hand-roll — wrap Radix.

## Mandatory rules — every catalog row

Hard parts are primitives, never re-solved per screen: [standards/skeleton-frame.md](standards/skeleton-frame.md), [standards/anchored-layers.md](standards/anchored-layers.md), [standards/disclosure-and-exit.md](standards/disclosure-and-exit.md). A prop that carries an error treats `null` and `undefined` alike (`error != null`): `error={err ?? null}` otherwise paints a permanent "could not load".

- `forwardRef` on every atomic component; Radix wrappers support `asChild`.
- A11y baseline: focus trap (Radix), `aria-modal` + `aria-labelledby`, Esc closes, focus
  returns to trigger; icon-only → `aria-label` ([standards/accessibility.md](standards/accessibility.md)).
- Tokens only: no hard-coded color / radius / shadow / duration — semantic tokens per
  [standards/design-tokens.md](standards/design-tokens.md). Components never branch on style-pack name.
- Icons: lucide-react is the single icon source; sizes 14 / 16 / 18 only. No second icon
  library, no ad-hoc sizes.
- Motion: overlays animate via the `open` prop (`{open && <Modal/>}` forbidden — exit
  animations need mounted state); direction contract + reduced-motion handling per
  [standards/motion-system.md](standards/motion-system.md).
- Loading: `Button loading`, table skeleton rows, `PageSkeleton` — the string "Loading…"
  appears in no component ([standards/loading-and-skeleton.md](standards/loading-and-skeleton.md)).
- Scroll lock while any overlay is open (Radix default).
<!-- IF:theme.dark -->
- Theme: dark/light via `data-theme` on the root; first-paint flash prevented by
  `public/theme-init.js` (normative home: design-tokens doc).
<!-- /IF -->

HARD RULE: every catalog component ships a skeleton counterpart AND documents its
reduced-motion behavior in its contract.

HARD RULE: max 2 boolean props per component — a third boolean becomes a variant value or a slot.

HARD RULE: `forwardRef` + a11y baseline + semantic tokens are mandatory per catalog row;
a component missing any of the three is rejected in review.

## Variants: cva-style class maps

```tsx
// src/components/ui/badge.tsx
import { cva, type VariantProps } from "class-variance-authority";

const badge = cva(
  "inline-flex items-center gap-1 rounded-sm px-2 py-0.5 text-xs font-medium",
  {
    variants: {
      tone: {
        neutral: "bg-surface-2 text-muted",
        success: "bg-success-subtle text-success",
        danger: "bg-danger-subtle text-danger",
      },
    },
    defaultVariants: { tone: "neutral" },
  },
);
type BadgeProps = React.ComponentPropsWithoutRef<"span"> & VariantProps<typeof badge>;
```

## Slots over boolean props

```tsx
<Card header={<CardTitle />} footer={<SaveBar />} />   // slots compose
<Card showHeader hasFooter footerAlign="right" />       // boolean explosion — forbidden
```

## Factory patterns (kill repetition)

- **`ResourceDialog`** — Modal + RHF + Zod + mutation in one factory: `schema`,
  `defaultValues`, `mutationFn`, `renderFields` slot; `ContentDim` + `busy` close-lock automatic.
- **`ResourceDrawer`** — Drawer + drawer query (`staleTime: 0`) + stale-data guard +
  header/body skeleton automatic: `queryOptions`, `renderHeader`, `renderContent`, `footer` slots.

## Adding a new component

1. Write `src/components/<folder>/<Name>.tsx` **plus its skeleton counterpart**.
2. Add to the barrel export.
3. Add a catalog row here; update `PROJECT_MAP.md`.
4. Verify light + dark themes, full keyboard pass, reduced-motion pass.

## Anti-patterns

| Violation | Greppable signal |
|---|---|
| shadcn/kit dump without catalog rows | bulk files in `components/ui/` with no doc row |
| Variant styling via conditionals | `switch (variant)` in a component |
| Boolean-prop explosion | 3+ `is*/has*/show*` props on one component |
| Conditional overlay mount | `{open && <Modal` / `{isOpen && <Drawer` |
| Raw form element in a page | `<input`, `<select` outside field wrappers |
| Native disable for pending | `disabled={isPending}` / `disabled={mutation.isPending}` on a `type="submit"` `Button` or a `ConfirmDialog` confirm |
| Second icon source / odd sizes | any non-`lucide-react` icon import; `size={20}` |
| Hard-coded visual values | hex colors, `px`/`ms` literals in TSX |
| Generic naming | `GenericCard`, `Wrapper2`, `Container3` |

See also: [standards/widget-catalog.md](standards/widget-catalog.md) ·
[standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) ·
[standards/motion-system.md](standards/motion-system.md) ·
[standards/design-tokens.md](standards/design-tokens.md) ·
[standards/design-craft.md](standards/design-craft.md)
