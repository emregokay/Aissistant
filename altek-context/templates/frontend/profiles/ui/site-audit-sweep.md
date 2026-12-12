# Site audit sweep

Every suite was green (a backend of 1 354 tests, a site of 872, a panel of 925), and two measured audits still found 56 findings, one of them P0. A public site gets one such sweep before launch.

## What it records

Every page at 15 widths: 320, 360, 375, 390, 414, 430, 768, 820, 1024, 1180, 1280, 1366, 1440, 1536 and 1920, with 768, 820, 1024 and 1180 as touch. Plus phones on their side, WebKit, reduced motion and no JavaScript.

| Measure | How |
|---|---|
| Overflow | Document `scrollWidth` against `clientWidth` |
| Overlap, clipped text | Line boxes against each other; `scrollWidth > clientWidth` on text with no ellipsis and `title` |
| Targets | Under 44 × 44 px at ≤ 768 |
| Hidden content | Anything under a sticky or fixed bar |
| CLS | `PerformanceObserver` over load, first data and one interaction |
| Reaction against settle | First reaction and when it comes to rest, per control |
| Reveal latency | In view → revealed |
| Heap | Per [standards/public-rendering.md](standards/public-rendering.md) §First load on a Next site |

## Rules

- Timing runs follow [development/browser-proof.md](development/browser-proof.md) §Timings: alone, under load, median of 5.
- Each fix re-runs the auditor's own probe and becomes a test.
- Reports keep numbers. A finding says "1 297 px below the picker", never "too far".

## When

Before launch, and after a redesign of the shell or the motion. It does not replace the browser pass on each change.

See also: [development/browser-proof.md](development/browser-proof.md) · [standards/performance-budgets.md](standards/performance-budgets.md) · [standards/reveal-and-motion.md](standards/reveal-and-motion.md)
