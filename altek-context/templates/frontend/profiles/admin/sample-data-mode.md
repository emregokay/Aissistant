# Sample-data mode — the whole panel on synthetic data

The development server can run the whole panel on sample data: a fake transport answers every API request, and a
strip on every page says the data is not real and picks the role the screen is read as, the scenario it plays and the
theme. Panels are built, reviewed and photographed in it long before an install exists. The
[preview bench](development/preview-bench.md) shows one screen at three widths; this mode is the product itself, every
route and every flow, on the same fixtures.

HARD RULE: every admin panel ships the mode from its first screen, on the development server only. A screen that cannot be seen on sample data in every row of the scenario matrix is not done.

## The parts

| Part | Does | Comes from |
|---|---|---|
| Fake transport | A `fetch`-shaped function the API client calls in place of the network. It answers with real `Response` objects, so the client's envelope, headers and error mapping all run; it plays the reading scenarios itself and answers 501 for a route with no fixture | the UI kit's helper where it has one, else `src/dev/` |
| Strip | One line over every page: the data is not real, then the role, scenario and theme pickers. It cannot be dismissed | the UI kit's component where it has one, else `src/dev/` |
| Role | Each role of the product, then all of them at once: one person holding every role, a company of one | the project |
| Scenario | The rows below, then the product's own | the project |
| Theme | Light and dark, through the app's own theme switch | the app |
| Fixtures and permissions | The routes, their synthetic records, and the same role-to-permission map the server uses, so a refusal is the server's refusal | the project's `src/dev/` |

Fixtures follow the bench's mock-server rules ([development/preview-bench.md](development/preview-bench.md) §The mock
server): 501 for an unknown route, no real names, times relative to now, typed from the generated paths. One set of
fixtures serves the bench, this mode and the tests.

## Never in a production build

HARD RULE: the entry loads the mode by dynamic import inside the bundler's build-time development flag (`if (import.meta.env.DEV)` under Vite), and nothing outside `src/dev/` imports it.

The build replaces the flag with `false`, drops the branch and writes no chunk of the mode. A runtime flag or a hidden
URL is never the guard: either leaves the code in the bundle.

HARD RULE: a second guard in the build config: a build-only plugin fails the build when it loads a module under `src/dev/`, and the build refuses the environment value that turns the mode on.

Where the UI kit provides the parts, they refuse to act in a production build as well: the strip draws nothing and the
transport throws when it is created. Real users are never answered with sample data.

## Scenarios every panel has

| Scenario | Played by | The screen shows |
|---|---|---|
| normal | fixtures | the data |
| loading | transport: no read answers until it is aborted | its skeleton, for as long as the reviewer looks |
| slow | transport: every read answers after 1.5 s | the skeleton, then the data, with no jump |
| failed | transport: reads answer 503 | the failed-read state and its retry |
| forbidden | transport: reads answer 403 | the no-access state |
| signed-out | transport: every request answers 401, the session read too | the sign-in |
| empty | fixtures | the empty state, headers kept |
| long-text | fixtures | truncation with the full text available, wrapping where the layout wraps |
| many-rows | fixtures | pagination or virtualisation, headers that stay |

The session read is exempt from loading, slow, failed and forbidden: without a session there is no shell to look at.
A product appends its own scenarios after these, such as a licence in its last month or a role limited to one unit.

## State, screenshots and proof

- The choice lives in session storage, one tab at a time. A second tab, or tomorrow, opens on the default and cannot
  inherit a forgotten "failed" that makes a working screen look broken. A stored value the product no longer offers
  falls back to the default.
- A change drops every cached answer, so each screen reads again as the new reader.
- Screenshots, browser proof and design review are taken in this mode. A scenario-matrix cell proved by a switch names
  the role and the scenario ([development/scenario-matrix.md](development/scenario-matrix.md)); the bench's URL
  switches stay for scripted runs ([development/state-scan.md](development/state-scan.md)).
- A customer guide's screenshots take the strip off the page with a session-storage flag; the data stays the sample.
- Tests drive the same transport: a request log in order, and a hold that keeps every scenario read waiting until the
  test lets go.

## Anti-patterns

- A mode switched on by a runtime flag, a cookie or a hidden URL in a production build.
- A static import of `src/dev/` anywhere outside the entry's guarded branch.
- Fixtures copied from a customer's database; a real employee's name in a screenshot.
- A strip that can be dismissed, or a choice kept in local storage.
- Screens reviewed only in the normal scenario, or only as the role that holds everything.

See also: [development/preview-bench.md](development/preview-bench.md) ·
[development/scenario-matrix.md](development/scenario-matrix.md) ·
[development/state-scan.md](development/state-scan.md) ·
[development/browser-proof.md](development/browser-proof.md)
