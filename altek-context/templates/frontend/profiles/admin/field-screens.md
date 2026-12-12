# Field screens

> Template note (delete on generation): generate this doc when `frontend.field_screens` is true.

Staff use some screens one-handed, outdoors, on a phone. Gate check-in, delivery, stock count, scan lookup, a guide's manifest.

A gate screen shipped with a 36 px right-aligned primary and the wrong first field. A paused mutation dies with the tab, so a driver's delivery proof needed a real queue.

## The screen

| Rule | Value |
|---|---|
| Primary action | At least 56 px high, full width, at the thumb |
| Text | Body at least 16 px, key values at least 20 px |
| First field | The scan or plate input is the first focusable element, `autoFocus`, matching `inputMode`; plates `autoCapitalize="characters"`, and the raw value never case-transformed |
| Layout | One decision per screen, no side-by-side panels |
| Connection | A persistent offline banner; entered values and photos survive an outage |
| Scanner | Fast keystrokes ending in Enter fire no shortcuts and return focus to the scan field |
| Photo | Camera input, shrunk before queueing: 1,600 px max, EXIF stripped |

Role-simplified: a field role sees only this. They do not get a menu with twelve empty pages.

## Real offline

Where the user asked for real offline work, the queue is the one exception to "no custom queue":

- Local store first; `networkMode: "always"`; an idempotency key per step.
- A panel lists waiting, conflict ("Understood") and failed ("Retry", "Remove this file", "Delete record", confirmed).
- No Retry where the same bytes would get the same refusal.
- Last loaded data stays readable offline, with its age visible.
- Check-in and similar one-tap writes queue while offline, send on reconnect, are never lost and never doubled.

## Mobile web, not an app

For staff a mobile web screen installs nothing and has no store process. Build a native app only after the mobile web screen proves the need.

## Anti-patterns

- A 36 px button in the sun.
- `text-transform` or `toUpperCase` on a scanned code.
- A form that forgets everything when the signal drops.
- A desktop table squeezed to 375 px as the "mobile version".

See also: [standards/responsive-and-mobile.md](standards/responsive-and-mobile.md) · [standards/errors-and-monitoring.md](standards/errors-and-monitoring.md) · [standards/write-safety.md](standards/write-safety.md)
