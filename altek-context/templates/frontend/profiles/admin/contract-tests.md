# Contract tests

Whatever the client mirrors from the backend is pinned by a test that reads the backend's artifact. Each fence caught a real drift: four error codes without a sentence, 20 silent columns.

A screen is done when every contract test passes with it in place.

| Fence | Asserts |
|---|---|
| Router | Every leaf has `handle.pageType`; every leaf path is a catalog entry, section or extra route; the catch-all is a Result; no lazy route is its own error boundary; every lazy route has the fallback of its page type; every retired path resolves |
| Links | Every string link target in source resolves against the declared routes, placeholders normalised to `:param`. Each query key on it is declared by the target's param schema, and a `panel=` value carries the ids its panel needs: two home links once opened nothing with every gate green. A word-list check has somewhere to hide; "does the route exist" does not. A known-debt allow-list may only shrink |
| Screen access | The nav catalog's keys exist in the backend's catalog; the critical-key set equals the catalog's; each preset fixture equals its role template key for key; a reviewed matrix of which preset opens which screen moves only on purpose |
| Role matrix | Preset roles × every switched-on screen: a permitted screen draws content, a denied one renders per [standards/access-on-screen.md](standards/access-on-screen.md), no `disabled` control for a missing permission |
| Resource config × OpenAPI | Sort fields equal the API allow-list; every filter key is a query parameter; an enum filter carries exactly the API's values; the permission pair equals the operation's; soft delete exists exactly where DELETE and restore exist; a description ≤ 90 characters; a sortable column has an accessor key, or the table draws no sort control |
| Error codes | Every backend error code has its own sentence, and every map key is a code someone can receive. Each sentence stands alone without `details` |
| Types | Generated types are fresh: `--check` inside the test run |
| Idempotent operations | The client's list equals OpenAPI's ([standards/write-safety.md](standards/write-safety.md)) |
| Counters | Counter total equals opened list total ([standards/honest-data.md](standards/honest-data.md)) |
| Brand and chart | Contrast floors and colour-blind distances over the files that ship, both themes |
| CSP | The CSP text against the doc; no inline script in an HTML entry; a production build opens every screen under the real policy and fails on any `securitypolicyviolation` |
| Tokens | Every semantic token exists in both themes; every token a component reads is defined: two tokens used by about 40 components were never defined, and CSS fell back silently |

## Anti-patterns

- A contract test that reads a copy of the artifact.
- `allowList.push` to make a fence green.
- A role matrix regenerated without a review.

See also: [development/testing.md](development/testing.md) · [development/scenario-matrix.md](development/scenario-matrix.md) · [standards/types-dtos-and-codegen.md](standards/types-dtos-and-codegen.md)
