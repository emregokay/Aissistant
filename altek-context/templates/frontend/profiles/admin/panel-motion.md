# Panel motion

[standards/motion-system.md](standards/motion-system.md) is written for every frontend. A panel is navigated dozens of times an hour, so it runs a narrower set, and this doc wins inside the panel. Restraint is the "calm" in fast and calm.

## What moves

| Thing | Motion |
|---|---|
| Route change | Content swaps at once; at most a 6 px rise and fade on `--duration-base` (200 ms, `--ease-out`), keyed by the path. Shell, rail and tabs sit outside the key |
| Shell | Never animates on navigation. Only the active-nav indicator moves, over `--duration-fast` |
| Tab panel | Rises 6 px and fades once, as it is inserted: nothing replays while working in it |
| Cards and a table's FIRST-paint rows | Stagger 26 ms, capped at 220 ms. Rows fade without lift: a translated row drags its borders out of the grid |
| Skeleton to content | 150 ms opacity on the ground where the ghost stood |
| Route loading | A 2 px top progress line after the same 200 ms guard |
| Row written | A 600 ms tone flash per id; holds under reduced motion, since it is the only sign a write landed |
| KPI | Count-up once per mount, never on a re-read |

## What never moves

Table rows on refetch, sort, filter, page or scope change · chrome · log lines · chart redraws on refetch · severity or badge changes · a value refreshed after a hint · anything on an idle page except an ambient layer and a shimmer. Write this list into the project's motion doc.

## Overlays

An overlay arrives where the eye already is, so any duration past recognition is waiting.

| Surface | Open | Close | Travel |
|---|---|---|---|
| Drawer | 140 ms | 110 ms | 100 % of its width |
| Modal | 140 ms | 110 ms | 24 px; exit scale 0.97 against entrance 0.96, since a full reverse looks sucked away |
| Popover | 140 ms | 110 ms | 4 px |
| Toast | 140 ms | 110 ms | 8 px |
| In-place disclosure | 340 ms | 260 ms | [standards/disclosure-and-exit.md](standards/disclosure-and-exit.md) |

Both overlay durations were first LENGTHENED on a misdiagnosis: "the animation is not visible" was a 16 px drawer travel, not the duration.

## Rules

- CSS only by default: no animation library, no scale on press (press is a background step), `backdrop-filter` never, except a named ambient zone.
- Every duration carries the dial: `calc(var(--duration-x) * var(--motion-character))`.
- Entrances use `animation-fill-mode: backwards`, never `both`: a forwards fill acts as `will-change` and makes the page a containing block for `position: fixed` descendants for good.
- A stagger stays armed only until no first read has been in flight for one stagger's length, so a later page, a re-read, a stream frame or `?panel=` replays nothing.
- Reduced motion collapses durations but NOT delays, so JS must not arm a stagger.
- Use one drawer, not a Suspense fallback that is its own drawer: the entrance plays twice.
- Judge motion in frames at a tenth of the speed, not by eye.

## Switching sections and tabs

Switching is not a page load. On one record 7 of 10 tabs flashed an unguarded skeleton on every switch, also on the second visit.

1. The section shell is never remounted, and the tab strip keeps its DOM nodes.
2. A tab may declare `prefetch`: its first query through the screen's OWN query factory with default filters, fired on INTENT (`pointerdown` or focus).
3. On select the underline moves at once. The old content stays dimmed until the new tab's query settles, at most 300 ms. The URL changes at the swap, and new content mounts with cached data and plays the arrival once.
4. Record pages prefetch the permitted tabs' first queries in idle time after the identity query lands (`staleTime` 30 s). Each tab has its own skeleton with its own reservation key, and the page-load skeleton draws the tab named in the URL.
5. Reads the server records as an access are never prefetched.
6. A strip wider than the screen scrolls the active tab into view and fades the edge.

## Anti-patterns

- A View Transition on every navigation in a panel.
- `motion/react` installed for one fade.
- A stagger that replays on refetch.
- A drawer at 320 ms.

See also: [standards/motion-system.md](standards/motion-system.md) · [standards/page-anatomy.md](standards/page-anatomy.md) · [standards/skeleton-frame.md](standards/skeleton-frame.md)
