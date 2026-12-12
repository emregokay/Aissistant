# The state scan

A browser tier for what jsdom cannot see. It walks EVERY registered bench key, by hand and not in unit tests, at 1440 dark and 375 light, one worker. First runs found a drawer saying "not found" while its list loaded, a ghost shimmering behind a closed disclosure, sideways scroll at 375 on a settings page, and layout shifts of 0.532 and 0.438.

## Switches on the mock server

| Switch | Does |
|---|---|
| `?hold=loading` | Every API read stays unanswered |
| `?hold=slow` | Every read answers after 1500 ms |
| `?write=<kind>` | Refuses the next write as: field 400, unknown key 400, rule 422, stale 409, denied 403, down 503, session gone 401, step-up dismissed |
| `?role=<preset>` | Narrows the bench session |

The session read and the realtime stream are never held: no session, no shell, nothing to look at. An abort still ends a held read. The bench exposes `keys` and `heldReads()` to the scan.

## Asserted per key

| Phase | Assertion |
|---|---|
| Held | The main area, or the overlay the key opens, shows a ghost or spinner a person can see; no `aria-busy` region stays blank past the 200 ms guard; no horizontal scroll of the document or `<main>`; no console error; no CSP violation |
| Slow | After the answer no ghost is left and the screen says something; nothing but the ambient layer and the shimmer animates on the idle page; cumulative layout shift from the first ghost, measured with `PerformanceObserver`, stays ≤ 0.25 per key (worst twenty written to a report file); a screen visited twice with ghost memory shifts ≤ 0.05 the second time |
| Reduced motion | Five representative keys held and answered; every animation collapsed, no delay left |
| Lists | First data row above y = 300 at 1440×900 and y = 340 at 1024×768 |

A key that cannot satisfy a half is named in the spec WITH its reason (`NO_LOADING_STATE`, expected spinner, expected console error); a stale name fails the run.

## Twin specs on the same keys

- axe in a real browser in both themes, colour contrast included, with a named exception list.
- A real-keyboard spec: skip link, rail, toolbar, row menu, drawer trap and return, dialog over drawer, first focus, combobox, date field, removed row.
- A refusal spec over `?write=`.
- A words spec at 1440 and 1024: fails on a cut badge word, a raw id or enum, a second filled primary, a table scrolling sideways at 1440, a row control out of its frame.
- A two-time-zone spec: every date read in two zones at one pinned instant.
- Contact sheets for a person's look: every key at 375, 1024 and 1440, both themes, highest role and lowest role that opens it.

## The walk never goes silent

One run sat silent for 7.5 h after a hung await with a forgotten animated page.

- A progress line every 25 keys; a key that does not answer is named at once and kept as a failure line.
- The deadline moves with every key: a 5-minute stall reports "STUCK at #key" with what was found.
- Stop after 3 failures in a row.
- Finite `timeout`, `globalTimeout`, `actionTimeout`, `navigationTimeout`, never 0. Every `newPage`, `close` and `evaluate` under the key's limit. Close any page left open on an animated screen.
- A gate that cannot run says NOT RUN (exit 2), never a silent pass.

The dev server runs under the production CSP plus its two dev needs.

## Anti-patterns

- A scan run inside the unit tests.
- A key skipped with no named reason.
- Layout shift judged by eye.

See also: [development/preview-bench.md](development/preview-bench.md) · [development/scenario-matrix.md](development/scenario-matrix.md) · [development/browser-proof.md](development/browser-proof.md)
