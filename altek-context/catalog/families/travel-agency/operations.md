# Operations

> Template note (delete on generation): emitted for every travel agency product. This is the part the agency
> uses every day; the storefront only feeds it.

## Departure windows

An external calendar decides what is sellable on a day: a ship in port, a flight, a festival.

- **Start with manual entry plus spreadsheet import, and a rule engine.** Seasons are known months ahead: a few hours of data
  entry a year. The value is in the rule, not in the data source.
- Rule: window opens at arrival, closes at departure; a product fits when departure time + duration + buffer ≤ all-aboard.
  Buffer default 1.5 h, a setting.
- A scraper or commercial schedule API is a later, separate decision: a scraper breaks when the page changes, so it ships with
  a breakage alarm and a named owner.

## Mandatory paperwork

Stamped passenger manifest, guide assignment letter, port permit list. Late or wrong paper stops a tour.

| Rule | Detail |
|---|---|
| Template + one action | Paperwork is generated from a template with one action per departure |
| Deadline | Each kind has a deadline; a reminder fires before it (permit list: 1 day before) |
| Snapshot | A generated document is stored with the data it was generated from; a later edit never rewrites it |
| Visible state | `not generated`, `generated, stale since a passenger change`, `sent` |

A stale state matters: adding a passenger after the manifest was generated must flag it.

## Resources

| Entity | Fields |
|---|---|
| `Vehicle` | seats, plate, card validity dates |
| `Guide` | languages, badge validity date |
| `Driver` | license and card validity |
| `Assignment` | departure, resource, role, start and end |

- A clash blocks saving and names the conflict: "This vehicle is on the 09:00 tour until 13:30".
- Occupancy is one screen: a timeline per day, resources down the side.
- A document expiring within N days raises an alert to the responsible person; an expired one blocks assignment.

HARD RULE: a resource with an expired mandatory document cannot be assigned; the refusal names the document and its date.

## Guide field screen

Mobile web, not an app: nothing to install, no store process.

| Shows | Behaviour |
|---|---|
| Today's tour: time, meeting point, route | One column, loads on a weak network; last loaded data stays readable offline, with its age visible |
| Manifest: names, party size, notes | Search by name; large rows |
| Check-in | One tap per passenger; queued while offline, sent on reconnect, never lost and never doubled |
| No-show | An explicit state that feeds the payment rule |

Role-simplified: a guide sees only this. They do not get a menu with an empty payments page.

## Post-tour

- Tour completion triggers the review request (QR at the end of the tour or a message within the consent rules).
- Shipment after a tour (a carpet to another country) is a linked record with its own status. Integrate a carrier only after
  confirming an API exists; a manual process is a valid first version.

## Reports

Sales, occupancy, channel, guide performance, margin. Numbers that include third-party cost carry a date for the rate. A
report answering "what do I change this week" beats a dashboard of totals.

## Anti-patterns

- Operations scheduled "after launch", so staff keep the spreadsheet forever.
- A manifest that does not notice a passenger added after it was generated.
- A guide menu with everything hidden except what they need, plus twelve empty pages.
- A scraper with no alarm.
