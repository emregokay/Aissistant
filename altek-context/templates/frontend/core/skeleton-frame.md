# Skeleton frame

A skeleton can mirror SHAPE, never HEIGHT. A filter change swapped a 640 px table for a 480 px skeleton and back: the page jumped twice, and the pointer was over a different control.

HARD RULE: every region that shows a data skeleton goes through one frame component. It reserves the real content's height from measurement; a screen never sets a skeleton's height by hand.

## The frame

```tsx
<SkeletonFrame reserveKey="leave.request.detail" isLoading={query.isPending} skeleton={<DetailSkeleton />}>
  <Detail data={query.data} />
</SkeletonFrame>
```

| Rule | Detail |
|---|---|
| Measure | The REAL content, with a `ResizeObserver`, while it is on screen |
| Reserve | As `min-height`, never `height`: taller content must grow, not clip |
| Never measure | While loading, or from the skeleton: the waiting box was once recorded as 160 px and overwrote the true height |
| Store | By `reserveKey` in a module-level map, so the first paint on return is right |
| Key | Names a REGION TYPE (`leave.request.detail`), never a record id |
| Cap | One viewport |

## The guard window

The 200 ms delay guard lives inside the frame.

| Moment | Render |
|---|---|
| 0 to 200 ms | An EMPTY box at the reserved height. Neither skeleton nor children |
| Past 200 ms | The skeleton, held for at least `--duration-base` once shown: an answer at 210 ms put it up for 10 ms, a stutter |
| Data lands | Content, with a 150 ms opacity fade ONLY if a skeleton was shown |

HARD RULE: during the guard window children are not rendered. Children with empty data said "no notifications" on every visit, then a skeleton, then data.

## Ghost geometry

- Ghost row heights come from the same token or class as the real row: three stacked lines are about 66 px; three real rows about 168 px.
- Do not ghost a field label: it does not arrive with data.
- Tables take the real column count; while a sort or filter change shows the skeleton, header cells keep their real labels, so the pressed header does not turn into a grey bar.
- Each ghost is `aria-hidden`; the wrapper announces once.
- Counts mirror what THIS user will get: a KPI skeleton hard-wired to four is a shift for the user who gets two cards.
- Geometry comes from configuration known before data: stage columns, step count.
- Drawers, tables and chart frames accept `reserveKey`. A chart frame drew a framed skeleton inside its frame: 75 px too tall.

## Refetch is not loading

| Change | Render |
|---|---|
| Page step | Old rows stay (previous data) |
| Refetch of the same query | Rows fade; never a skeleton |
| Filter, sort or scope change | Reserved skeleton, no previous data: old numbers under a new filter are a lie |
| Failed refresh with rows on screen | Rows stay; a thin strip above carries the sentence and Retry |

A disabled query is not a loading one: gate the skeleton on `isPending && !isDisabled`.

## Anti-patterns

- A hard-coded skeleton `height`.
- `reserveKey={record.id}`.
- A spinner in a 240 px box.
- A list region drawing an empty state before its first answer settles.

See also: [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) · [standards/data-fetching.md](standards/data-fetching.md) · [standards/empty-states.md](standards/empty-states.md)
