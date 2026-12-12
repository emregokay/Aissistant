# Measured state

> Template note (delete on generation): emitted for every ops platform. An operator who reads "no findings" when the truth is "not measured" acts on a number that was never loaded.

## Vocabulary

Three-state health `ok | warn | crit`, plus `unknown` (grey, worded "not measured") and `muted` (silences the notification, not the measurement). A timeout, an unreachable host or an identity mismatch is never success.

| Rule | Detail |
|---|---|
| Null | Renders a dash, never 0. A pending query renders a skeleton, never 0 or green |
| Age | Every measured value carries its age beside it: "measured 42 s ago". Past two evaluation intervals the value itself is `unknown` |
| Who decides | The SERVER. The client never derives a colour from the clock; the wall's own staleness is the one exception |
| Chains | A layer `unknown` marks the layers above it "skipped" |
| Denominators | `unknown` never enters a success denominator: ok / measured, with "N not measured" beside it |
| Not measured | A measurement state, not an empty state: a grey badge plus the reason, never `EmptyState`, never green. Said ONCE per row: four parts of a row each announcing it wrote twenty sentences for five hosts, and the owner read that as clutter |
| Charts | A failed reading is a GAP. A metric nobody measures has no chart |
| Claims | Agent data is "the host's claim"; the independent vantage is a separate card, never merged into one number |

## Alerts

Thresholds are `{ warn, crit, clear_margin, for_seconds, direction, enabled }` per metric: code defaults, overrides in runtime config.

- An alert opens only after the condition held `for_seconds`, and closes below `crit − clear_margin` (hysteresis).
- Cooldown 30 minutes per host × metric, bypassed by an escalation.
- The first 7 days per host are learning mode: record without delivering, with a report of what would have fired.
- A mute silences notification, never measurement.
- `unknown` never opens an alert; a missing poll is a measured reading: `warn` at 2 rounds, `crit` at 3.
- One unresolved alert per host × metric.

## The wall

A full-bleed screen left open on a monitor all day.

- One read, re-read every 30 s, also in a background tab (`refetchIntervalInBackground`, `networkMode: "always"`, `retry: false`: a framework parks a retry in a hidden tab). A stream frame only brings the read forward; a 403 alone stops it.
- Staleness is judged on the CLIENT's clock. Once the newest SUCCESSFUL read is older than 2 minutes, every severity is the same grey "not current", and a warning banner says since when, as a fixed instant.
- No samples is "no measurement": never 0, never 100, never a dash. A percentage prints as the server floored it, two decimals: rounding makes 99.96 read 100.
- A reason two or more hosts share is lifted to ONE line beside the totals.
- A host nothing measures, or any host while nothing is current, says no "no open alert": a clean bill it cannot give.
- Incidents show in words, never a colour.
- One polite status region mounted empty, speaking only when a state really changed.

## Dangerous surfaces

1. A production target on screen gets a persistent danger band between navbar and content, also inside a wizard once prod is chosen.
2. A closed write lock is a page-level warning banner naming the lock and linking to where it opens. The API answers 423 regardless.
3. A record-state block puts its reason in the Record's state card, and the action is ABSENT.
4. A host's write-enabled flag mirrors "write enabled · 2 h 10 min left", counting down to the mirrored expiry.
5. A wizard never calls the write before its last step; its result is a job, never an awaited response. On a production target a gate that is `unknown` BLOCKS.

## Host writes

A host write needs the write lock (read uncached), the host-local flag, the operator's signature and the host's policy floor. The lock has ONE reader, beside the modules that use it and never copied into each: tighten one of three copies and the path you believed closed stays open. Only a literal JSON `true` opens it; `1`, `"true"`, a broken or a missing file read closed. The backend never produces argv: a signed script catalog, parameter schemas, a dry-run that answers what WOULD be enqueued. Pull agent: pinned SPKI, single-use enrollment token, one exit code is the job's truth. Derived identifiers (ports, domains by pattern) are validated by recomputation.

## Evidence screens

Ledgers are append-only and cursor-paged ("load more", ≤ 500 rows in the DOM, virtual past 100, the cap says "narrow the date range"); a failed next page keeps the rows. HIGH reads never refetch on focus. The integrity report shows one of three verdicts per chain (verified, unverifiable, broken) with when THIS walk ran, rows checked and the head; it says the authoritative verdict comes from the external verifier, and "verify again" is a press. An unmeasured anchor is grey, never green.

## Records people cite

Work-item trails and decision ledgers are append-only by trigger and grant; the database's clock stamps `at`. A changed decision is a new row naming the old one. Notes keep a version per save with a citable sha256. An item trail holds ids and enum values, never text. Approvals are not work items.

See also: [domain/monitoring-and-outcomes.md](domain/monitoring-and-outcomes.md) · [standards/honest-data.md](standards/honest-data.md) · [standards/critical-actions.md](standards/critical-actions.md) · [standards/step-up-ux.md](standards/step-up-ux.md)
