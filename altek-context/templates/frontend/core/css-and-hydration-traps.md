# CSS and hydration traps

Silent failures: nothing errors, the style or the value is simply absent. Each cost hours, and none shows in typecheck, lint, test or build unless fenced.

## Tailwind 4

| Trap | Rule |
|---|---|
| A bare custom property in brackets compiles to nothing: `max-w-[--content-max]`, `shadow-[--shadow-2]`, `rounded-[--radius-lg]` | Write `[var(--token)]`, or register the token in `@theme` and use the named utility. Lint string literals matching `\[--[a-z]` |
| A rule inside `@layer` loses to every text utility | Floors and global focus rules are written UNLAYERED, after every `@layer` |
| Preflight dropped `button { cursor: pointer }` | Declare cursors once in the base layer |
| `translate-*` utilities set the `translate` property | `getComputedStyle(el).transform` reads `none` on a translated element; check `.translate` |
| Tone classes built by string concatenation are never generated | Keep them in a full-string map |
| A consumer's CSS entry without `@source` | Every utility class in the project is missing: pages render unstyled |

## Tokens

- Every token a component reads must be defined. Two tokens (an inner border, font weights) were used by about 40 components and never defined: CSS dropped the declaration and fell back silently. Render every token with its resolved value in a catalogue page, empty ones flagged, and test that each semantic token exists in both themes.
- A token set only in `:root` stays light: define dark values in the dark block.
- An undefined font-weight token silently falls to the browser default. Load only the weights you use: a 600 request on a 400 and 500 font renders faux bold.

## CSS builds

- Write only unprefixed `backdrop-filter`: a hand-written `-webkit-` twin made the Lightning CSS build collapse the pair and silently drop the standard property. It disabled a glass nav once.
- A minifier rewrites `260ms` to `.26s`: any JS parsing a duration accepts both units.
- Keep a chart's or a component's fills in tokens read at render: an SVG `viewBox` stretched by CSS distorts text; size from the container's real pixel width.

## Hydration

- `suppressHydrationWarning` belongs on `<html>` and `<body>` only, and applies one level deep: browser extensions write attributes there before hydration. Before using it, prove the attribute is not ours: `curl -s <url> | grep -c <attr>` returns 0. A non-zero count means a `Date.now()`, `Math.random()`, locale format or `window` read in the server render.
- Values that differ between server and browser are decided up front; see the rendering rules of the public profile when the project has one.

## Next, client boundary and utilities

- A helper exported from a `"use client"` file cannot be called from a server component: `buttonClass()` answered 500 on the first render, and type-checking passed. Pure helpers live in a module with no directive.
- `hidden` on an element whose base class sets `inline-flex` loses by stylesheet order, whatever the class order: a header button stayed visible on a phone and pushed the page to 405 px. Put the display utility on a wrapper.
- Turbopack can miss a route folder created while it runs: the catch-all answers 404 though the file exists. Restart before debugging the route.

## Verifying

- A dev server that failed to bind leaves the OLD instance answering.
- A hidden browser pane paints nothing: CSS transitions stay on the old colour, `requestAnimationFrame` stops. Read `data-state`, or set `transition: none` and re-read. Never conclude from a closed transform that the code is wrong.
- Format only the files you touched: a repo-wide formatter run reformatted 18 files of other work.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [development/browser-proof.md](development/browser-proof.md) · [development/dev-workflow.md](development/dev-workflow.md)
