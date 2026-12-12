# Browser proof

A template screen set passed typecheck, lint and 1,709 tests while four independent defects made it unusable. Green tests say the code agrees with itself.

HARD RULE: before a screen is "done", open it in a browser, click the flow and read the network status codes. If that was not done, the report says so.

## Defects a green suite cannot see

| # | Defect | Check that catches it |
|---|---|---|
| 1 | An optional kit prop that gates rendering is not wired (`onCreate`, `onRetry`, `error`, `href`): the control is simply absent | Read the surface file's gating props; click the control |
| 2 | A write endpoint needs an idempotency key or a required field the form lacks: 409 in the browser only | A contract test derived from the OpenAPI document |
| 3 | Code exported but never called | An import check |
| 4 | A layer inside a modal ignores clicks | A mouse test ([standards/anchored-layers.md](standards/anchored-layers.md)) |
| 5 | JS parsing a CSS duration token: the minifier rewrites `260ms` to `.26s` | Review motion on a production build |
| 6 | A CSS rule inside `@layer` that Tailwind utilities outrank | Measure on the device class; a fence on the rule's position |
| 7 | A bare custom property in brackets: `w-[--x]` compiles to nothing | Lint ([standards/design-tokens.md](standards/design-tokens.md)) |
| 8 | A stale prebundled dependency in the dev server cache, or `npm install` reporting "up to date" while installing nothing | Check the lockfile's resolved commit; cold start |
| 9 | A gate that looks in the wrong place: `tsc --noEmit` on a project-references root checks nothing; `cmd \| tail` returns tail's exit code | Run every new gate once on a deliberately broken input |
| 10 | A dev server that failed to bind leaves the OLD instance answering | Read the first log lines after every restart |
| 11 | A hidden or 0×0 browser pane: lazy demos never mount, and an empty skeleton gets measured as "clean" | Give the pane a size first; timings in a hidden pane are invalid |

## Source fences

Facts that live only in CSS or in file contents (focus style, hover guards, durations carrying the motion dial, the touch-zoom floor and its layer position, no `innerHTML`, z rungs) are fenced by tests that READ THE FILES.

1. Read from disk, never `?raw` or a CSS import: with `css: false` the import is an empty string and the test passes over zero bytes. Length-check every read.
2. Strip comments first: the file that documents a removed rule quotes its selector, and would fail on its own explanation. That is how a fence gets deleted instead of fixed.
3. Enumerate folders at run time, so a ninth file added next month is covered. Scope "new components only" rules by named files.
4. Prove a fence bites: disable the fix once and watch the test fail.
5. Read prop types, not text, when the rule is about types.

A green tick over an unread file is worse than no fence.

## Widths and themes

Check every screen at 280, 320, 360, 390 (phones), 768 portrait, 1024 and 1180 landscape (tablet), 1280 and 1440 (desktop), light and dark, in whichever modes the project ships. The page body never scrolls sideways at any of them.

A width switch is honest only in a real iframe: a screen inside a 375 px `div` never triggers breakpoints.

## Timings

A timing run starts at a 1-minute load under 6 (a scroll measure under 4), alone, prints its load and reports the median of 5. A number without its load is not evidence: the same scroll read p95 33 ms loaded and 16.8 ms quiet.

## States

Every screen, in every state: loading, empty, error, no permission, long text, one row, thousands of rows, offline where it applies. Stop the API for the error state. Sign in as the read-only role. Two tabs for the stale-version banner. RTL content if a locale needs it. Locale-hostile fixtures: dotted and dotless i, decimal commas, local IBAN shapes.

## Lean tier

A panel may ship without a test runner only with all four:

1. `npm run verify`: typecheck plus lint at zero warnings before any change is done.
2. A contract-check script driving a LOCAL API with the panel's own configs and body builders: logs in with the seeded dev admin, reads every list and record, saves each record unchanged, creates and deletes one throwaway record per resource, prints every refused request, exits 1. `--write` refuses a non-local API.
3. First tests, in risk order: body builders, URL-param hook, status-transition tables, error mapping, auth gate.
4. A manual pass per screen change: cold dev-server start after a dependency bump, both themes, three widths, keyboard, every state.

Any panel that grows past a handful of screens leaves this tier.

## Anti-patterns

- "All gates green" as the definition of done.
- A mock server answering an empty list for an unknown route.
- A test fixture that holds every permission, so no gate is ever exercised.

See also: [development/testing.md](development/testing.md) · [development/dev-workflow.md](development/dev-workflow.md) · [standards/responsive-and-mobile.md](standards/responsive-and-mobile.md)
