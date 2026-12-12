# Kit pitfalls

> Template note (delete on generation): instantiated as `standards/kit-pitfalls.md`. Each cost a session and passed typecheck, lint, tests and build. Treat each as a checklist item when wiring the named component, and re-test after every upgrade.

## Wiring

| Where | Pitfall |
|---|---|
| `lib/problem.ts` | Mirrors ONE backend's error-code union plus a list of generic filler messages. Another backend's codes fall through to the server's own text: replace the union, keep the mechanism |
| `@theme` | The generated `block-row` utility collides with the kit BlockEditor's `.block-row`: set `--spacing-row: initial`, or `@source not inline(...)` |
| `file:` link | Two React copies, "Ref<HTMLAnchorElement> not assignable": install from the tag |
| Fixed tracks | Use `--spacing(N)`, e.g. `grid-cols-[--spacing(55)_minmax(0,1fr)]`; no px literal in a class |
| ESLint flat config | Does not honour `.git/info/exclude`: stray worktree folders get linted. Ignore them explicitly |
| `grid` on an icon box | `:where(.grid)` sets `grid-auto-columns: minmax(0, 1fr)`, so a `.grid` with no template has a min-content of 0 whatever it holds: in a squeezed row the glyph still draws, and the text beside it pays. An icon box that has to count towards its row's minimum is `flex shrink-0 items-center justify-center`. The rule stays: it is what stops a page sliding sideways. Badge moved at v3.39.0; Button's two icon boxes are still `grid` at this tag |

## Components

| Component | Pitfall |
|---|---|
| TreeSelect in a focus-trapped Drawer | The search input lives in a body-level layer and the trap returns focus to the form: typing does nothing. Use a multi-combobox |
| MoneyField | Emits while typing, not on blur: drive it with a real keyboard in browser tests |
| `toast.error` | Takes an error object; a string prints the generic sentence. Silent for validation errors on purpose: speak when the caller has no field. Printed a support id for every ApiError |
| FieldDiff, table headers, DefinitionList by default | CSS-uppercase labels: wrong for keys under Turkish casing. DefinitionList takes `labels="plain"` |
| SwitchField, SegmentedControl | No error slot: their refusals go to the banner, so list only drawn fields for server-error binding |
| DocumentLinkPicker, ProofReviewDrawer, ObligationLedger, AgingBuckets, PivotTable totals | Fixed copy: when your flow differs, build locally and record the decision |
| Modal over Drawer | A field's `autoFocus` is lost to the drawer's trap: focus a frame later |
| ThemeProvider | No default preference: seed once in the first-paint file with a marker key, so a later "system" choice survives |
| NotificationCenter | Removes the pressed button on a write: focus falls to `<body>` unless a focus keeper catches it |
| DataTable `onRowClick` | Pointer-only: the primary cell must be a link. The kit `<tr>` takes no focus |
| Calendar views | Read the browser's clock: `today` must be passed from the server answer where it matters |
| KanbanBoard | Pointer-drop defect, no `stopPropagation`: flipping drop line, double commit. Bridge in the capture phase with a delete-when; hold what is drawn while a card is in a hand |
| BlockEditor | Undo keys on the array it handed out: keep the document beside the form state |
| Pagination | A list whose state is in the URL passes `onSizeChange`. The two-callback form still calls `onLimitChange(n)` then `onPageChange(1)` in one tick from page 2: the second write starts from a search string the first has not landed in, and the new size is lost. A unit test covers `pageSize=50&page=3` |
| DataTable under width pressure | A table that overflows its box cuts its longest values to one level, with a `title` on each. It cuts no figure, badge, control cell or `meta.fit` column, and nothing below `meta.width`, its header, its total or about ten characters. A table that still cannot fit scrolls with its values whole, and a pinned table is never cut: `meta.pin` is what holds the row menu in view there. The floor is real: a header one pixel too long took a table at 768 from cut to scrolling, and since v3.39.0 a badge's column counts its whole badge. Before building on it, measure 768, 1024 and 1280 with rows inflated to the longest text |

## Accessibility bridges

Read at v3.39.0: the four bridges products wrote over the kit closed upstream at v3.38.0, and one left in place now competes with the kit. A pin below v3.38.0 keeps them until the bump, which deletes them in the same task. A new bridge needs a measured failure, goes upstream first in the release's dated request document, lives only until the tag ships, and carries its delete-when. A restated theme, an own shell or an own navigation never qualifies.

| Gap before v3.38.0 | The kit now | The bump deletes | Stays yours |
|---|---|---|---|
| Touch floor: `Button` md 36, sm 32; 76 of 77 pages had controls under 44 px at 360 | `--touch-floor` is `0px` until `pointer: coarse`, then 44, and controls read it as a minimum; `--control-h`, `--control-h-sm` and `--row-h` rise with it. A fine pointer stays as it was. On the catalogue at 360, targets under 44 fell from 1,303 to 554: inline links and stated exemptions, bar 6 narrow word buttons and a demo field | The local `pointer: coarse` block and `data-touch="compact"` | Local controls read the floor ([standards/kit-lane.md](standards/kit-lane.md)). A browser probe at 360, 390 and 768: the kit's fence pins the wiring, not the size |
| Word colour: `text-brand` painted words with the fill. A light seed read 3.69:1 on white; axe `color-contrast` serious × 142 on 18 screens | `--brand-ink`, computed from `--brand`, ≥ 4.5:1 on `--surface`, `--bg-app`, `--surface-2` and `--brand-soft`. `text-brand` paints it, and the kit's own CSS moved its 50 `color: var(--brand)` to it | The local `.text-brand` rule | Links in running text underlined. The contrast test of a re-seed |
| Focus ring: the `--brand-ring-soft` halo read 1.28:1 on white, and as a `box-shadow` it lost to every `shadow-*`: 402 of 3,169 focusable catalogue elements drew no indicator | `:focus-visible` is a 2 px `--brand-ring` outline, 2 px off the control; 29 elements are left, their indicator on a child or the enclosing box. `--brand-ring` moved from `#17A2C3` to `#0788A5`: 2.45:1 to 3.38:1 on `--surface-2`, its worst ground | The unlayered contour rule | A local control with its own focus treatment writes `outline-color: transparent`. If a client reads the ring as selection, tune `--brand-ring`; never lower its alpha or go back to a shadow |
| DataTable card: a card was 219 px with 7 labelled rows, 110 px with a local list | `meta.card` per column: `title`, `compact`, `corner`, `hidden`. A table at 768 px and up never reads it | The local card list, and with it the exception to one table per data set | `meta.card` is opt-in: a column without it still prints as a labelled row |

Measured on the kit's catalogue, in Chromium only: no consumer had upgraded at this reading, and Firefox and WebKit were not tried. A product used on an iPad runs its probe in WebKit. Left out on purpose at v3.38.0 and still out at v3.39.0, so a product that needs one keeps its own layer: dropping a table column by priority (`meta.priority`) and a pointer-input mode.

## Closed at v3.39.0

Not bridges. A pin below v3.39.0 re-declares `--brand-tint` and `--control-lift-brand` after a re-seed; the bump deletes both, because a literal left in place competes with the formula and the ink is no longer held against it. Where a test names one of the old shapes below, it breaks on the bump.

| Was | Now |
|---|---|
| `--brand-tint`, a literal outside the ramp: a re-seeded product kept the kit's teal plate under the KpiCard icon | The ramp's ninth member: `deriveBrandRamp` writes it, and `tokens.css` computes it from a hand-declared `--brand`. The teal moves under a tone, `#BEEDFF` to `#BDEEFE` and dark `#014759` to `#004859`. A browser without relative colour keeps the old hex |
| `--control-lift-brand`, a teal literal under every primary button, its dark value dead: the light one reached the near-black page | `--brand` at 28 % alpha, the teal's value unchanged, and black in dark |
| `deriveBrandRamp` solved the light ink against the grounds and `--brand-soft` | Against the tile too: on a sweep of 735 seeds 490 inks darkened, by 1.07:1 at most, and the teal and every dark ink stayed. `brandContrastReport` prints a twelfth row, `brand-ink-tint`, and `BrandRamp.brandTint` is required, so a hand-built ramp object stops type-checking until it has one. A product that wrote its members into CSS re-runs the helper and its contrast test |
| Badge, StatusBadge: a `.grid` icon box, so a squeezed column gave the badge 12 px less than it takes, and a status was cut mid-word in a cell that promises never to cut one | Its minimum is its whole content: neighbours give way first, and the word is cut only in a box narrower than the badge. Cut badges on the catalogue at 360, 768, 1280 and 1440 went from 20, 19, 10, 8 to 2, 0, 0, 0. A table's fit threshold moves 12 px, and one at the edge may now scroll instead of cutting |
| A box that scrolled with nothing Tab lands on had no way in without a pointer: axe `scrollable-region-focusable`, 15 boxes at 360. Safari does not make one focusable on its own | `useScrollStop`, on DataTable (named after `caption`), PopoverBody, RailSplitNav's content, CohortGrid, QueryConsole, DerivationChain, CalculationSnapshot, BatchExpiryList, WarehouseMatrix, StockMovementStrip and the mail preview. Asked at run time: such a box gets `tabindex="0"`, `role="group"` and a name, with the ring drawn inside it, and a box with a link or a drawn sort button stays a plain `div`. A Tab walk over a read-only table that scrolls gains one press. jsdom sees none of it: every box measures 0 |
| CodeBlock's marked line: `--brand` at 22 % left a keyword 4.32:1 on the kit's teal, 3.7 under a bronze | `--brand-ink` at 14 %: every syntax run at least 4.5:1 under any brand, on a fainter fill. The bar keeps `--brand` |
| AssistantPanel's diff header: `--fg-subtle`, 4.29:1 on the dark `--warning-bg` | `--fg-muted` |
| ChatPanel: `role="log"` on an `<ol>`, axe `aria-allowed-role`, and every `<li>` a `listitem` with no list. ChatComposer: `aria-expanded` on a textarea, critical `aria-allowed-attr` on every screen with a chat | A `role="log"` box round the `<ol>`: `getByRole("log")` holds, `ol[role=log]` breaks. The composer says an open list through `aria-controls` and `aria-activedescendant`, and a test on its `aria-expanded` breaks |
| FieldWorkOrder's AppointmentBlock: `aria-selected` on a button, `aria-allowed-attr`. RecordDetail's pin: a button loose in a `dl` row, `definition-list` | `aria-current="true"`, and a test on `aria-selected` breaks. The pin has a `dd` of its own, `.rd__pin-cell`, and the row keeps its geometry |

axe on the kit's catalogue, both themes, at 360, 768 and 1440: `aria-allowed-attr` 14 to 0, `listitem` 13 to 0, `definition-list` 1 to 0, `aria-allowed-role` 1 to 0, `color-contrast` 3 to 0, `scrollable-region-focusable` 15 to 0; no other rule's count moved. In Chromium only, and no consumer had run this tag at this reading.

## Closed at v3.38.0

Not bridges. Where a local answer exists, the bump deletes it and re-tests.

| Was | Now |
|---|---|
| DateRangeField: `aria-expanded` on a plain text input, critical axe `aria-allowed-attr` on any page using it | The input is `role="combobox"`. A test that finds it with `getByRole("textbox")` breaks on the bump |
| SelectControl: a `role="combobox"` trigger with no name, `button-name`, axe critical | `ariaLabel` names it |
| Toaster: its role on an `<ol>`, `aria-allowed-role` on every screen | The role is on a box round the list |
| DataTable: an empty header, axe `empty-table-header` | `meta.label` names it for a screen reader |
| CommandPalette: returned no focus | It calls `useReturnFocusToOpener(open)` itself; a host's own call is harmless |
| `generateSecret`: about 8 % of draws held no digit, so a product's own form refused a generated password | Every draw from length 4 carries all four character classes |
| EmptyState `no-data`: its default sentence promised a create button on a queue, a log or a read-only list, at 51 sites | The sentence prints only beside an `action` |
| SensitiveFieldReveal: never re-masked, and its toasts could not be replaced | `revealSeconds`, `onRevealed`, `onRevealError` ([standards/kit-easy-to-miss.md](standards/kit-easy-to-miss.md)) |
| KanbanBoard: `card.meta` nowrap with no `title` | It carries a `title`, and wraps to two lines under a coarse pointer |

## Measured at v3.39.0, still open upstream

Run while writing the example pages. Each is a gap to raise on the kit, and each example works around it the way this row says.

| Where | What happens | Until it closes |
|---|---|---|
| `selectColumn()` | No `meta.card`: at 375 px it prints "Seçim", and its checkbox sits under the `corner` menu | Spread it with `meta: { ..., card: "hidden" }` |
| `Drawer title` | `<DrawerHeaderSkeleton />` with no `subtitle` is a React nesting error (`<div>` in `<p>`) | Give the skeleton state a `subtitle` too |
| `ChartFrame` | The error state has no retry; `interactive` with an axis chart draws nothing; `summary` hides a body holding Recharts' focusable svg (axe `aria-hidden-focus`) | Retry in `actions`; no `interactive` on an axis chart; the axe finding stays until upstream |
| `PageShell isLoading` | Skips the 200 ms guard and hides the breadcrumb | Skeletons per section, not on the shell |
| `Pagination` | A one-page list keeps the size picker and the arrows | Not worked around |
| Column `meta` | Unchecked: `filterVariant` and `pinnable` compile and nothing reads them | Read the prop in the source before trusting it |
| `PeriodPreset` | Ids are Turkish slugs | Map them to English URL values in one table |
| `SearchInput` | The debounce fires a callback from an older render; React Router's functional setter starts from that render's params, so a removed filter comes back | Write from `window.location.search` ([standards/kit-list-params.md](standards/kit-list-params.md)) |

## Docs inside the package

The kit's own `ai-context` in `node_modules` was written for one ERP: where it describes ERP-only concerns, the project context wins. Parts have drifted: a doc says `Drawer resetKey/busy` while the shipped Drawer has `loading`, `skeleton`, `reserveKey`. The source and the catalogue are the truth, and a project's standard that names kit parts is checked against the surface file.

## Keep an upgrade table

`Gap (kit vX, read from source) | local bridge | delete when`. On every bump re-read each row with `git diff vOLD vNEW` of the components it names, and delete the bridges that closed in the same task. Measured contrast tables are re-run after the bump.

## Proof after a bump

Verify in a COLD browser: a chart page renders, the page is styled, the new prop is honoured. A dev server that failed to bind leaves the OLD instance answering. Lazy catalogue demos mount on `IntersectionObserver`: a hidden or 0×0 pane never mounts them, and an empty skeleton gets measured as "clean".

See also: [standards/kit-lane.md](standards/kit-lane.md) · [standards/ui-kit-consumption.md](standards/ui-kit-consumption.md) · [development/browser-proof.md](development/browser-proof.md)
