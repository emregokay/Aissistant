# Lane: `@altek/ui`

> Template note (delete on generation): instantiated as `standards/kit-lane.md` when `frontend.ui_kit=@altek/ui`. The generic mechanics (pinning, the four consumer steps, cascade, surface file, upgrade ritual) stay in [standards/ui-kit-consumption.md](standards/ui-kit-consumption.md); this doc is what is true of this kit. Values read at v3.39.0.

The house component kit for back-office and operations products. First stop before writing anything: the catalogue's component index.

## Fact sheet

- Ships SOURCE (TS, TSX, CSS), no build. `files` = `src` + `ai-context`: its standards travel inside the package.
- Deep imports only. The `exports` namespaces are the resolver, not a naming style: `components/*` → `.tsx`, `models/*` → `.ts` (DOM-free rules beside each component), `lib/*`, `hooks/*`, `styles/*` (`tokens.css`, `style-pack.css`), `catalog/*`, `catalog-models/*`, `components/*.css`. A wrong namespace fails with "module not found".
- The root export is tiny on purpose: `ThemeProvider`, `useTheme`, and the types `ShellIdentity`, `ShellLegalEntity`, `ShellPermissions`.
- Needs Tailwind v4, React 19, `moduleResolution` bundler or node16, Node ≥ 22.22.1: Node 20 segfaults this toolchain.
- `react-router` is a peer: `Sidebar` and `Header` read router context, and links go through `renderLink`. `SensitiveFieldReveal` needs a `QueryClientProvider`. A panel on Next App Router follows `standards/kit-next-consumption.md`.
- Tailwind CSS-first, Radix primitives, TanStack Table and Virtual, Recharts 3, zod 4, lucide, cva.

## Locale gate

HARD RULE: the kit's built-in copy is Turkish, and its formatters are fixed to `tr-TR` (dates dd.MM.yyyy, decimal comma, TL, +90 phone default, national-id and IBAN masks). Do not choose this lane for a non-Turkish product until upstream has locale support. Only a handful of components take `words` or `labels` overrides.

## Suitability

| Product kind | Take | Notes |
|---|---|---|
| Back office, ERP, admin console | layout (AppNavbar + AppSidebar), form, DataTable family, KpiCard, chart, feedback, AuditTrail, MaskedValue, ReasonDialog, ApprovalsPanel, NotificationCenter, PermissionMatrix, ImportWizard, template | Home ground |
| Operator or infrastructure console | OpsNavbar, RailSplitNav, EntityTreeNav, `ops`, `code`, QueueHealthBoard, KanbanBoard, AssistantPanel | Dense, keyboard-first |
| Money and account products | LedgerNavbar, `finance` | Amounts as strings or integer minor units |
| Field service, helpdesk | `work`, `estate`, AppointmentBook, MapCanvas, SignaturePad | Touch-first variants |
| Workforce, time, stock | TimesheetGrid, ShiftCard, CountReconcile, StockWidgets | Whole-minute time model, injected clock |
| Logged-in property or listing catalog | RecordCard family, MediaGallery, MapCanvas, FilterBar | Fixed slots: a missing value is an em dash |
| In-product collaboration | `chat`, `files`, `notebook`, `notes`, `media` | Records surfaces first |
| NOT suited | Public marketing, landing, storefront, checkout; non-Turkish markets; native apps | Use the `ui` profile and your own components |

## Non-negotiables

| Rule | Enforcement |
|---|---|
| No hover on new components: no `:hover`, `hover:`, guarded `@media (hover:hover)` or `can-hover:`. `:focus-visible`, `:active`, `aria-selected`, `aria-current` stay. Older kit components use `can-hover:` only | Fence `hover-free.test.ts` |
| No hex literal; no bare `[--token]`; no direct `fetch` (app side); no `useState(saving\|loading\|submitting)` | Lint |
| No CSS override of a kit component: class names are not API, and the bundler decides final order. A visual need is a prop, a slot or a token. A measured accessibility failure may take a bridge with a delete-when while its upstream request is open: [standards/kit-pitfalls.md](standards/kit-pitfalls.md) §Accessibility bridges | Review |
| No `dark:`. The base layer draws the focus ring, a 2 px opaque outline. A local control with its own focus treatment writes `outline-color: transparent` beside it, never `outline: none`: forced-colours mode paints the transparent outline and drops a shadow | Review |
| Money and quantity are decimal STRINGS: bigint helper, totals in integer minor units, one rounding per line | Review |
| No `dangerouslySetInnerHTML` | Fence |
| Streams capped inside the component: 2,000 lines | Fence |
| One disclosure implementation; durations carry the dial; no fill on open rows | Fence |
| 16 px touch-zoom floor, unlayered, `pointer: coarse` | Fence |
| 44 px touch floor under `pointer: coarse`: a local control reads `--touch-floor` as a minimum beside its own height (`min-h-(--touch-floor)`); a chip × or an in-line adornment keeps its picture and reaches 44 through `.touch-hit`. Exempt: an inline link, a checkbox or radio (24, its row is the target), a control whose geometry is its meaning | Fence for the kit's wiring; a browser probe for the size |
| A box that scrolls is reachable without a pointer. A local box whose overflow depends on the width takes `useScrollStop(label)`: it becomes a named stop only while it scrolls and holds nothing drawn that Tab lands on. A listing that is always read through may carry a fixed `tabIndex={0}` | A browser probe, axe `scrollable-region-focusable`: jsdom lays nothing out |

Copy the kit's two invented lint rules into the consumer: the bare custom-property ban and the `useState(saving…)` ban, plus the hex-literal ban.

## Extending

1. In the index? Use it.
2. A variant, prop or slot? Propose it upstream: the kit owner cuts a tag, same day in practice. Batch requests per release, as one dated document: wanted props, the local bridge, the condition that deletes it.
3. Genuinely new? A domain-named component in `src/components/local/` with a catalog row, a skeleton and a link to the upstream proposal.
4. An interactive primitive? Wrap Radix, never hand-roll.

Extension points the kit expects: slots and render props (`renderLink`, navbar panels, DocumentTemplateEditor's field picker and clause library), host contract types, application-owned catalogues (nav), the brand seed, `--field-font-size`.

A bridge COMPOSES: a node through a string-typed prop with ONE cast pinned by a test that fails the day the kit stops drawing it; a capture-phase handler. It never copies or restyles, except an accessibility bridge under the rule of [standards/kit-pitfalls.md](standards/kit-pitfalls.md) §Accessibility bridges, and it carries `delete when kit X ships`.

## Versions

Patch = fix. Minor = new component or prop, and it can change a default: v3.38.0 and v3.39.0 both did, and the body's «Varsayılanı değişenler» list is what a bump re-tests. Major = exports or contract break: 3.0.0 moved the nav catalogue out of the kit and made `aboutOthers` required. There is no CHANGELOG file: release notes are the tag's commit body (`git show vX.Y.Z`).

Before building on a pinned tag, diff it against the kit's HEAD and re-read every "gap at vX" row. A kit upgrade is done by one session while others are idle: an install breaks their running tests. Do not run the kit's own gate with the catalogue open: idle demos push `userEvent` menu tests over the timeout, and the error points at the wrong test.

## Brand

One seed, OKLCH-derived nine members; store the seed, not the ramp; apply before first paint. `--brand` is a fill. Words in the brand colour are `--brand-ink`, at least 4.5:1 on `--surface`, `--bg-app`, `--surface-2`, `--brand-soft` and the light theme's icon tile `--brand-tint`; the dark tile carries a glyph only and is owed 3:1. `text-brand` paints the ink and `bg-brand` keeps the fill. A product that declares only `--brand` gets three things from `tokens.css`: the ink and the tile from formulas, and the filled button's shadow `--control-lift-brand`, the brand at 28 % alpha in light and black in dark. A browser without relative colour falls back to `--brand` for the ink and the kit's hex for the tile. Every other member stays the kit's until it is declared too. `deriveBrandRamp` solves the ink and the ring (3:1) against the kit's grounds, or a pack's through `env`, and `brandContrastReport` prints all twelve pairs. A kit-derived member that misses a floor is hand-tuned, only as far as the floor needs, and held by a contrast test. Surfaces, tones, chart order and logo stay untouched. `text-brand-mark` is the kit vendor's own mark: never on a client's name, whose identity goes in `brandMark`. The label on a brand fill, `--brand-fg`, is whichever of white or a dark shade passes.

The pack follows the kit: do not instantiate a catalog style pack over it. The project's pack file sets ONLY the type stack, its `--sp-*` extras and one bounded zone. Acceptance is a LOOK: open the product beside the kit's catalogue and see one family.

See also: [standards/kit-components.md](standards/kit-components.md) · [standards/kit-shell.md](standards/kit-shell.md) · [standards/kit-easy-to-miss.md](standards/kit-easy-to-miss.md) · [standards/kit-pitfalls.md](standards/kit-pitfalls.md) · [standards/kit-design-values.md](standards/kit-design-values.md)
