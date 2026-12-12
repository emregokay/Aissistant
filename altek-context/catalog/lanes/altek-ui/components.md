# Kit components: what exists

> Template note (delete on generation): instantiated as `standards/kit-components.md`. Read this before creating any component. A second date picker is written in the first two minutes of a task, before anyone scrolls. Full list with props: `reference/ui-kit-surface.md` and the catalogue's component index (205 rows at v3.39.0).

Folder under `@altek/ui/components/`.

| Family | What exists |
|---|---|
| `ui` | Button (primary, secondary, ghost, quiet, destructive, destructive-outline; sm, md, touch; `iconOnly`, `block`, `loading`, `disabledReason`), SplitButton, Badge, CountBadge, StatusBadge (the ONE status → tone → icon → word map), Card, Avatar, AvatarGroup, PresenceDot, BrandMark, Popover, Menu, Tooltip, Tabs (`onIntent`; the caller holds the value in the URL), Stepper (width-aware), CommandPalette, CopyButton, Disclosure, DisclosureRegion, DisclosureChevron, NotificationCenter, ApprovalsPanel, Carousel |
| `form` | FieldFrame, TextField, TextareaField, CheckboxField, MoneyField, QuantityField, MaskedField (national id, IBAN, plate), SelectField, SelectControl, Combobox (`allowCustom`), MultiCombobox, MemberPicker (people AND roles), TreeSelect, TagInput, DateField, DateRangeField, Calendar, SegmentedControl, SwitchField, RadioCardGroup, Slider, RangeSlider, FileUploadField, PhoneField (E.164), SecretField, SignaturePad |
| `data` | DataTable (+ useRowFlash), Grid (editable), Pagination, CursorPagination, FilterBar, FilterChips, SearchInput, FilterBuilder, SavedViewBar, KpiCard, MetricGrid, WidgetCard, PeriodPicker, TrendPill, CalendarView, Timeline, AuditTrail, FieldDiff, BulkActionBar, InlineEditCell, KanbanBoard, ActivityHeatmap, AssigneeChipFilter, AppointmentBook, AgendaList, TimeGrid, PivotTable, DefinitionList, MaskedValue, SensitiveFieldReveal, ImportWizard, ExportDialog, TimesheetGrid, ShiftCard, TimesheetApproval, CountReconcile, LineCollector, Finance and Stock widget packs, CohortGrid, InstallmentPlan, DueSoonList, OccupancyMeter, HotspotDiagram, ResourceTimeline |
| `chart` | ChartFrame (the only Recharts entry), BarSeriesChart, StackedBarChart, LineSeriesChart, AreaSeriesChart, ComboChart, DonutChart, Sparkline, SparklineSvg (no Recharts), FunnelChart, WaterfallChart, ParetoChart, TreemapChart, RadarCompare, ScatterPlot, NpsGauge, GeoMap, TurkeyMap, WorldMap, `chart-theme`, `chart-motion` |
| `feedback` | `SkLine`, `SkBlock`, `SkCircle`, the `PageSkeleton` module (no component of that name: `HeaderSkeleton`, `TableSkeleton`, `KpiRowSkeleton`, `ChartSkeleton`, `FieldListSkeleton`, `RecordListSkeleton`, `TimelineSkeleton`, `DetailPageSkeleton`, `CardGridSkeleton`, `RouteFallback`), SkeletonFrame, EmptyState (5 variants), AsyncBoundary, ContentSection, StatCompare, Banner, Modal, Drawer, ConfirmDialog, ReasonDialog, ContentDim, `toast` (`lib/utils/toast`) |
| `layout` | AppNavbar + ProfileMenu, AppSidebar, PageShell, Header and Sidebar primitives, OpsNavbar, LedgerNavbar, RailSplitNav, EntityTreeNav, `nav-catalog`, `shell-contracts` |
| `chat`, `files` | ChatPanel, List, Composer, Attachment, Launcher; FileBrowser, FilePreview, StorageMeter, FileScanNote |
| `notebook`, `notes` | BlockEditor (no editor library, per-block textarea), BlockReader, MarkedText, NoteOutline, NotebookTree, SaveIndicator; StickyNote, NoteBoard, NotePad, NoteCard, NoteGrid |
| `media` | MediaGallery, MediaViewer, VideoPlayer, EmbedPlayer (click-to-load, nocookie), Watermark |
| `template` | TemplateLibrary, DocumentTemplateEditor, SmartFieldPicker, DocumentPreview (A4, no PDF library), MailTemplateEditor, ClauseLibrary |
| `finance` | MoneyText, DerivationChain, TieredCalculation, DocMatch, PaymentSummary, ProofReview, ObligationLedger, PayoutBalance, ShareAllocation |
| `work`, `estate` | RecordDetail, WorkQueue, RequestPortal; RecordCard family, RequestJourney, FieldWorkOrder |
| `ops`, `code`, `map`, `ai` | ServerCard, ServiceList, UptimeBar, SchemaDiagram, DbHealth, QueryConsole, ErCanvas, PlanCanvas, StatusFlow, QueueHealthBoard; CodeBlock, TerminalView, LogStream, PipelineGraph; MapCanvas; AssistantPanel, AgentRun |
| `survey`, `quiz`, `admin`, `theme` | SurveyForm, Builder, Results; QuizRunner, Builder, Result; PermissionMatrix, InviteQueue; ThemeProvider, BrandPicker, LogoBuilder |
| `dev` | SampleDataBar: the development server's sample-data strip (role, scenario and theme pickers), with `models/dev/sample-data` (the session-kept store, `SAMPLE_SCENARIOS`, `withAllRoles`) and `models/dev/sample-transport` (`createSampleTransport`), from 3.58.0. Imported only from the project's `src/dev/`, behind the entry's development-only dynamic import (`development/sample-data-mode.md`) |
| Infra | `lib/utils` (cn, fold, disambiguate, motion, toast, use-count-up), `lib/format` (date, number), `lib/decimal` (bigint), `lib/time-model` (whole minutes), `lib/problem` (ApiError + code → sentence), hooks (useAnchoredLayer, useDelayedLoading, useRowFlash, useVisualViewport, useActiveTabInView, useBoxWidth, useOverflowEdges, useReturnFocusToOpener, useScrollStop) |

## Not in the package

The component index prints three paths the package does NOT ship: `hooks/useListParams`, `hooks/useScope`, `lib/permissions/Can` and `usePermissions`. They are application-owned: write them in the app.

Requested and not yet in the kit, built locally by consumers: FreshnessLabel, GaugeBar with an unknown state, ProductCard, CronSchedule, JobRunList, DeployTimeline, EnvironmentBand, typed-confirm dialog, TOTP and signature step-up dialogs, an SSE stream layer. `ServerState` has no `unknown`. Re-check at each upgrade.

## Do not hand-assemble

| Instead of | Use |
|---|---|
| Selects and chips beside a table | FilterBar: it already brings chips, count, clear-all, saved views, debounce and the phone sheet |
| A bulk bar under a table | DataTable `bulkActions` (and mount NO separate BulkActionBar) |
| A local card list for a table on a phone | DataTable `meta.card` on its columns |
| Hand-computed popup position | `useAnchoredLayer` |
| A padded `max-height` collapse | DisclosureRegion |
| A fixed `tabIndex={0}` on a box that scrolls only at some widths | `useScrollStop` |
| A loading `useState` around a skeleton | SkeletonFrame with `reserveKey` |
| A Recharts import | ChartFrame and `chart-*` |

## Names in the template standards

The template's standards are kit-neutral: read their names through this table. Worked code: [examples/admin-users-page.md](examples/admin-users-page.md).

| Standards say | On this kit |
|---|---|
| `AppShell` | `AppNavbar` + `AppSidebar` in the application's own layout ([standards/kit-shell.md](standards/kit-shell.md)) |
| `PageHeader`; `PageShell` with `primaryAction`, `secondaryActions`, `overflow`, `summary` | `PageShell`: `title`, `description`, `actions`, `breadcrumb`, `isLoading`. It reads no route handle. A summary strip is `DefinitionList` in a `Card` |
| `SectionCard` | `ContentSection` on a page, `WidgetCard` for a hub or dashboard block (it owns the block's states). Neither has `tone`: a Danger zone is `className="border-danger/60"` |
| `SectionCard layout="annotated"`, `FooterBar`, `SaveBar`, `SectionMenu`, `PageOutline`, `AttentionQueue` | application-owned: write it in `src/components/local/` |
| `ResourceDrawer`, `ResourceDialog` | application-owned: write it in `src/components/local/`, over `Drawer` and `Modal` |
| `ReauthDialog`, `ShortcutHelpModal`, a typed-name confirm | application-owned: write it in `src/components/local/`, over `Modal` |
| `RouteErrorPage`, `NotFoundPage`, `ProtectedRoute`, `AppErrorBoundary` | application-owned: not kit parts; `src/app/` |
| `PageSkeleton variant=` | no such component. `TableSkeleton` or the table's own ghost (list), `DetailPageSkeleton` (detail), `KpiRowSkeleton` + `ChartSkeleton` (dashboard), `FieldListSkeleton` (form, drawer), `RecordListSkeleton`, `TimelineSkeleton`, `RouteFallback` (route). A hub composes them |
| `DrawerHeaderSkeleton kind=` | takes no `kind`, and with no `subtitle` it lands in the kit's `<p>` description: keep a loading title a string |
| `AsyncBoundary query=` | `data`, `isPending`, `error`, `onRetry`, `isEmpty`, `skeleton` and a required `emptyVariant` |
| `EmptyState dense`, `onRetry`, `onClearFilters`, `variant="all-clear"` | `size="sm"`; `action`; `no-data` with its own `title` |
| `Drawer resetKey`, `busy`, `side`, `DrawerFooter` | key the session yourself; refuse `onOpenChange` while pending; always the side; `footer` |
| `Modal busy` | `isPending` |
| `Sheet` | `Drawer`: a bottom sheet below 768 px |
| `ConfirmDialog body`, `tone`, `busy`, `typeToConfirm` | `impact`, `destructive`, `isPending`; no typed gate |
| `DataTable data`, `pagination`, `bulkBar`, `emptyState`, `onRowHover`, `tableId`, `sort` | `rows`; `footer` + `Pagination`; `bulkActions`; `emptyTitle`, `emptyAction`; `onRowIntent`; `reserveKey`; `sorting` + `onSortingChange` |
| `meta.filterVariant`, `pinnable`, `editable`, a number `width` | none of them is read, and all compile: `meta` reaches the kit through a cast. It reads `label`, `numeric`, `width` (a CSS length), `pin`, `alwaysVisible`, `lines`, `fit`, `card` |
| `rowActionsColumn` | a `Menu` in a last column: `meta: { label, fit: "content", card: "corner" }` |
| `FacetFilter`, `SavedViewChips`, a filter-bar component | `FilterBar`: `fields`, `views` |
| `DateRangePicker`, `DatePicker` | `PeriodPicker` in a report header, `DateRangeField` in a form, `type: "dateRange"` in `FilterBar`; `DateField` |
| `RelativeDate` | `formatRelative` (`lib/format/date`), with the absolute value in a `title` |
| `KpiTile`, `KpiTile.Skeleton` | `KpiCard` (`value` is a formatted string, `delta`, `trend`) in `MetricGrid` (`count`, `isLoading`) |
| `LineChartBasic`, `BarChartBasic`, `RevenueAreaChart`, `ChartTooltip` | `LineSeriesChart`, `BarSeriesChart`, `AreaSeriesChart` in `ChartFrame`; they draw their own tooltip |
| `ChartFrame query`, `empty` | `isLoading`, `error`, `isEmpty`, `emptyMessage`; it draws no retry, so a retry goes in `actions` |
| `BreakdownTable`, `ExportMenu` | `DataTable density="compact"`; `ExportDialog` |
| `DangerZoneCard` | `ContentSection` + `className`, a `destructive-outline` button |
| `IconButton`, `CardTitle` | `Button iconOnly` + `aria-label`; `CardHeader title` |
| `FileUpload`, `RichTextField` | `FileUploadField`; `BlockEditor` |
| `StatusBadge status=` | also needs `domain` |
| `Stepper active=` | `current`, zero-based; `steps` are `{ label, detail, state }`; `canVisit` |
| `TextField control=`, `SelectField control=` | `{...form.register("name")}` and `error`; `SelectField` through `Controller` |
| An 800 ms debounce on a switch, `AutosaveStatus` | `SwitchField` takes the saved value and holds the flip while `isPending`, so a flip is one write; `SaveIndicator` (`components/notebook`) |
| `useTableParams`, `useSmartSticky`, `useNavEntry`, `announce()` | application-owned: `src/hooks/` (`useListParams`, `useSmartSticky`, `useNav` over the kit's `visibleNav`). `useDelayedLoading` is the kit's, in `hooks/` |

See also: [standards/kit-lane.md](standards/kit-lane.md) · [standards/kit-easy-to-miss.md](standards/kit-easy-to-miss.md) · [standards/component-system.md](standards/component-system.md)
