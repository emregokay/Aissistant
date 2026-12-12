# Honest data

One principle, many places: a panel never says something it does not know. With an endpoint down, "open critical findings" read "no critical findings"; about 50 dashboard cards printed `String(x ?? 0)`. Each substitution turns a reporting outage into "a quiet week".

HARD RULE: a read that failed, is disabled or cannot be computed is never rendered as 0, "none" or "no problems". Every counter, KPI, attention list and sentence of the form "no roles assigned" has an error branch BEFORE its empty branch.

## Three answers, three renders

| Value | Means | Render |
|---|---|---|
| `undefined` | Not fetched | Skeleton; claims nothing |
| `[]` or 0 | Measured and empty | Empty state, or "0" |
| Error | A third answer | Sentence and a Retry that refetches only the failed source |
| A figure that can never arrive | Unavailable | Em dash, not a skeleton and not 0 |

## Figures

- A series with missing data is a gap, never a flat zero line: zero is a claim.
- A truncated series carries a visible note.
- No measurement is drawn differently by SHAPE, not tone: hollow gauge, hatched region, dashed heatmap cell.
- A ratio against a zero denominator is an em dash with a title, never infinity or 100 %. A delta needs a comparison period, or is omitted.
- In a matrix an empty cell is an em dash and a zero is "0": "not stocked here" against "out".
- A down machine shows its LAST figures with their age, not zeros; a reading older than its freshness threshold says "no data", never a calm green.
- Every derived figure prints its as-of moment BESIDE it, never in a tooltip.
- Over capacity or overspend is drawn PAST the rail, never clamped at 100 %.
- A total that excludes an unreadable line says so ("partial") and lists what it left out.
- A headline percentage uses the same numerator and denominator as the legend next to it: "78 % assigned" sat beside a legend summing to 66.7 %.
- Nothing is ever green for being zero. A count of what asks for something takes its concern tone only above zero; zero is calm; a plain total stays default; not measured stays grey with its reason and no number.

## The number is the list it opens

A counter and the list it opens are built from ONE query definition: the counter is the list's own query factory with `limit: 1` (read `pagination.total`), and the link serializes the same filter object.

- One contract test per counter: counter total equals the opened list's total on the same fixture. "Open damage" counted three statuses while its list showed one.
- A counter whose target the viewer's menu cannot reach is drawn without a link, never a link to not-found.
- A counter that can only ever be 0 is removed.
- A tile whose definition differs from the list is labelled ("non-deleted users").
- List pages may carry a summary strip of such counters: pressing a tile writes its filter to the URL, pressing again releases it; no strip when every count is 0 and nothing narrows.

## The server computes

Derived business numbers (durations, balances, totals, aging buckets, deltas, return dates) arrive computed. Components contain no date subtraction, weekend loop or holiday lookup. A chart receives its series ready to plot. The page never counts, groups or sums list results: a page is not the dataset.

## Capability honesty

An affordance exists only if the API supports it end to end. Building the affordance first produced dead controls, fabricated trends and security theatre.

| Affordance | Only with |
|---|---|
| Sortable header | The API's allow-list |
| Selection and bulk bar | A bulk endpoint |
| Create or delete button | The endpoint |
| History panel, "changed by" | An audit model |
| Undo toast | A reverse endpoint |
| KPI delta, sparkline | Previous-period or series values from the API |
| Filter control | A param the endpoint accepts: unknown keys are stripped silently and the control looks dead |
| Copy promising behaviour | That behaviour existing: attempt limits, 2FA, "deleted" |

A fixed, imperfect backend gets a "Contract realities → consequence" table in [architecture/architecture.md](architecture/architecture.md); the fix is backend work first.

## Empty is not always empty

| Situation | Render |
|---|---|
| Nothing yet | `no-data` with the next step |
| Filter matched nothing | `no-results` with Clear |
| No permission | `no-permission` |
| Failed | `error-loading` with Retry and request id |
| Not measured | A grey badge plus the reason: a measurement state, never `EmptyState`, never green |
| A sealed value | A calm panel with one button: no tone, nothing is wrong |

An attention list that failed names what failed ("Leave and Stock could not be read") instead of "nothing needs attention", and reserves two skeleton rows until all sources settle.

## Anti-patterns

- `value ?? 0`.
- A percentage from a zero base.
- A KPI that links to a list showing a different number.
- A chart reading "0" for a period nobody measured.

See also: [standards/dashboard-and-charts.md](standards/dashboard-and-charts.md) · [standards/empty-states.md](standards/empty-states.md) · [standards/hub-pages.md](standards/hub-pages.md) · [standards/data-table-standard.md](standards/data-table-standard.md)
