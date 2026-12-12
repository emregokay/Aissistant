# Personal data on screen

A name typed into a search box lands in history, bookmarks, shared links, referrers and proxy logs, and outlives an erasure. An admin sees more personal data than any party.

HARD RULE: a search term, filter or id that can identify a person (name, e-mail, phone, national id, a reference that maps to one person) is component state, never a URL param. Records are addressed by an opaque id.

## Where it never goes

Personal data never reaches `localStorage`, `sessionStorage`, IndexedDB or a persisted query cache, `console.*`, a toast description (a record reference at most), an error report, an analytics event, or a URL. File names can embed a person's name: the same rule applies.

The one named exception is a visitor's own draft of a multi-step public form, in their own tab: `standards/lead-forms.md`.

`localStorage` holds UI preferences only (sidebar state, density), through one read and write helper whose try/catch swallows blocked-storage errors. Tests, fixtures and previews contain invented people only.

## Masking

- Masking belongs to the API. The client renders what it got and never masks or unmasks locally: a masked-but-populated payload is readable in the network tab and writes no log.
- A view-model field holding a raw sensitive value is named so (`…Raw`).
- A masked value reads `•••• (permission required)`, never blank. Empty means "no record"; masked means "exists, you may not read it"; "not on file" is a separate text with no button.
- Nothing is hidden with CSS. A value the viewer may not see is absent from the payload.

## Reveal

A reveal is an audited act, not an eye toggle: people click toggles idly and the audit log fills.

- The control is ABSENT without the permission. A reader who CAN open it sees "hidden" with a reveal affordance.
- The server records the read. The screen says so afterwards: "this view was written to the audit log".
- The value lives in local state only, never the query cache, is masked again on navigation away, and is never pre-selected for copy.
- A reason prompt is added where the data class or a compliance decision asks for it (≥ 10 characters for special-category data). Otherwise "logged and said so" is the default.
- Audit trails never unmask: before and after of a masked row are never read.

## Boundary

A block showing unmasked sensitive data has a visible boundary: a labelled section header in warning tone ("Personal data"), not a collapsible.

## One-time tokens

A one-time token in a mailed link (invite, password reset, device confirmation) rides in the FRAGMENT (`/invite#token=...`), never a path segment or a query: referrers, access logs and proxies never see a fragment. The page reads it once into component state, strips it with `history.replaceState` before the first paint, posts it in the request body only, and never stores it. A confirmation page posts NOTHING on load that spends the token: it asks for a press.

## Files and signed links

- Sensitive files open through session-cookie download links or short-lived signed links. They are never fetched into memory, cached, previewed from storage, embedded in an `<iframe>`, or opened from a prefetch.
- A signed link is a bearer credential in a URL: opened, never copied, logged or persisted. No "Copy link".
- When it expires, re-fetch the PARENT record to mint a fresh one (detail query `staleTime: 0`, `refetchOnMount: "always"`), with an inline retry, not a full-page error.
- Viewing a file and exporting are audit events.

## Erasure and consent

- An erased record shows "Anonymised" instead of the name in every list, card, board, peek and title, carries an info banner, is read-only (`writable = can(write) && !anonymized`) and keeps counting in statistics.
- Erasure has its own permission and a destructive confirm listing what is erased.
- Consent evidence (text version, time) stays and shows on the record in a folded block. Marketing consent is a separate unticked opt-in, shown separately.

## Gating

Gate in three places: the API returns no identity to roles without the permission (`recent: []`), the widget is not rendered for them (not an empty state), and search over that data is off.

## Console

HARD RULE: no file that executes in the server process (`next.config.*`, `instrumentation.*`, a server entry) assigns to `console.*` or replaces it with no-ops, in any environment. A module-scope `console.* = () => {}` in `next.config.ts` ran inside the Node server process, and during a production intrusion the process could not log anything.

Strip debug output at compile time with warn and error kept. "Too noisy" is answered with a logger whose debug and info are no-ops in production.

## Anti-patterns

- `?q=<name>` on a person list.
- A toast "Ayşe's file was uploaded".
- An eye icon that flips a CSS class.
- A persisted query cache containing person rows.
- `navigator.clipboard.writeText(signedUrl)`.

See also: [standards/auth-and-security.md](standards/auth-and-security.md) · [standards/routing-and-navigation.md](standards/routing-and-navigation.md) · [standards/errors-and-monitoring.md](standards/errors-and-monitoring.md)
