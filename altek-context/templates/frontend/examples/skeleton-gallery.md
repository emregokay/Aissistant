# Example: Skeleton Gallery

Every `PageSkeleton` variant next to the real layout it mirrors. The Honest
principle demands the skeleton be a wireframe of the actual page — same grid, gaps,
shapes — so the swap is a fill-in, not a layout shift. Primitives: `SkLine` (text
ghost) and `SkBlock` (shape ghost), both class `sk`.

## Variant map

| Variant | Mirrors | Props | Ghost anatomy |
|---|---|---|---|
| `list` | PageShell + toolbar + row list | `rows` | toolbar line + N rows (avatar + 2 lines + badge) |
| `detail` | title header + two-column body | — | h1 line + meta line + two columns of varied lines |
| `dashboard` | KPI row + chart grid | `kpis` | KpiTile ghosts + `ChartSkeleton` frames |
| `drawer` | Drawer form | `fields` | label + control pair per field + footer button block |
| `form` | full-page form | `fields` | same pairs at page width + section headings |
| `hub` | admin hub: attention queue + KPI row + section cards | `kpis` | attention-row ghosts + KpiTile ghosts + one card ghost per section |

HARD RULE: ghost counts match real data — `rows` = page size, `kpis` = real tile count.

## Pair: list row (real vs ghost)

```tsx
// Real row — features/{{RESOURCES}}/components/Row.tsx
<li className="grid grid-cols-[40px_1fr_90px] items-center gap-3 py-3">
  <Avatar src={u.avatarUrl} />
  <div>
    <p className="text-sm font-medium">{u.name}</p>
    <p className="text-xs text-fg-muted">{u.email}</p>
  </div>
  <Badge>{u.role}</Badge>
</li>

// Ghost row — IDENTICAL grid and gaps; circle where the avatar is a circle
<li className="grid grid-cols-[40px_1fr_90px] items-center gap-3 py-3" aria-hidden>
  <SkBlock className="size-10 rounded-full" />
  <div className="space-y-1.5">
    <SkLine w="60%" />
    <SkLine w="40%" className="h-3" />
  </div>
  <SkBlock className="h-5 w-16 rounded-full" />
</li>
```

## Chart skeleton — never a blank frame, never a spinner

```tsx
// components/charts/ChartSkeleton.tsx — same fixed height as ChartFrame → CLS 0
export function ChartSkeleton({ height = 280 }: { height?: number }) {
  return (
    <div role="status" aria-label="Loading chart" style={{ height }} className="relative p-4">
      <SkLine w="140px" />                                     {/* title ghost */}
      <div className="absolute inset-x-6 bottom-10 flex items-end gap-8" aria-hidden>
        <SkBlock className="h-24 flex-1" />
        <SkBlock className="h-40 flex-1" />
        <SkBlock className="h-32 flex-1" />                    {/* 3 ghost bars */}
      </div>
      <SkBlock className="absolute inset-x-6 bottom-8 h-px" /> {/* axis ghost */}
    </div>
  );
}
```

## Table skeleton — real column widths, 10 ghost rows

```tsx
// Reads the SAME column defs the DataTable renders with — widths can never drift.
export function TableSkeleton({ columns, rows = 10 }: { columns: ColumnDef<unknown>[]; rows?: number }) {
  return (
    <tbody role="status" aria-label="Loading table">
      {Array.from({ length: rows }, (_, r) => (
        <tr key={r} className="h-11">
          {columns.map((col) => (
            <td key={col.id} style={{ width: col.meta?.width }}>
              <SkLine w={r % 3 === 0 ? "75%" : "50%"} />       {/* varied — not a barcode */}
            </td>
          ))}
        </tr>
      ))}
    </tbody>
  );
}
```

## Shimmer — one keyframe, defined once

```css
/* styles/globals.css — the ONLY shimmer in the codebase (spec: standards/loading-and-skeleton.md) */
@keyframes shimmer { from { background-position: 200% 0; } to { background-position: -200% 0; } }
.skeleton {
  background: linear-gradient(90deg, var(--surface-2) 25%, var(--surface-3) 50%, var(--surface-2) 75%);
  background-size: 200% 100%;
  animation: shimmer 1.6s ease-in-out infinite;
  border-radius: var(--radius-sm);
}
```

## Fidelity checklist — run before shipping any skeleton

- [ ] Column widths come from the real column defs, not guesses.
- [ ] Avatar ghosts are circles where avatars are circles, squares where square.
- [ ] Line lengths vary 40–80%; full-width bars read as a barcode, not content.
- [ ] Same grid, gaps, paddings — overlaying the skeleton on the loaded page shows
      no jump; charts and KPI tiles keep fixed heights (CLS 0 on swap).
- [ ] `role="status"` + `aria-label` on the skeleton root; ghost internals `aria-hidden`.

## Why this reads human-designed

- A skeleton that matches shapes tells the user what is coming — anticipation,
  not a generic "loading" shrug (`standards/design-craft.md`).
- Varied line lengths mimic real text rhythm; uniform bars are the #1 skeleton tell.
- One shared shimmer keyframe keeps every ghost pulsing in phase — the page breathes as one.

See also: `standards/loading-and-skeleton.md` · `standards/component-system.md` ·
`examples/motion-recipes.md` (skeleton → content crossfade)
