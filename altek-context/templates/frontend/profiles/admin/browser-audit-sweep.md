# Browser audit sweep

Code reviewers read per area; ONE measured sweep drives the real app as each role. Ten roles across 214 routes found a page pushed 3,673 to 4,498 px sideways by screen-reader-only text in an absolutely positioned matrix, 70+ clipped badges, calendar labels at 11 of 103 px and 7 of 10 record tabs flashing. None were visible in code, one reviewer claim was refuted, and one could not be reproduced.

## What it records

For every role × route at 375, 768 and 1440 px:

| Measure | How |
|---|---|
| Page horizontal overflow | `scrollWidth − clientWidth` of `main` |
| Clipped elements | Visible against needed px, each: "Active 14/26 px", never "looks cut" |
| Small targets | Under 44 px |
| Errors | Console errors, 4xx and 5xx |
| Stuck loading | A skeleton still up after 8 s |
| Flashes | Skeleton flashes on tab switches |

## Rules

- Reviewer claims are re-checked in browser or code and marked confirmed, refuted or unverified.
- Reports keep numbers.
- Recurring findings become standards in the same week: a sweep that only produces a list has not finished.
- Measure 375 through a same-origin 375 px iframe where resizing the pane sends a mobile user agent and a device-bound session may be revoked.
- Timings taken while the pane is hidden are invalid: timers throttle and `requestAnimationFrame` stops. Layout numbers stay valid.
- Close any temporary support or impersonation window you opened.
- Use anonymous data; screenshots travel.

## When

Before a release of a new area, after a kit upgrade, and whenever two reviewers disagree. It does not replace the state scan, which runs on fixtures: this runs on the real app with real roles.

See also: [development/state-scan.md](development/state-scan.md) · [development/preview-bench.md](development/preview-bench.md) · [development/browser-proof.md](development/browser-proof.md)
