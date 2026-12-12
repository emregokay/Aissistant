# Field behaviours

What a field does once a person types into it. Phone and money fields that accept "something that cannot be dialled" or "does not sum" look right on screen and fail months later.

## Every field

- The error REPLACES the hint: adding it grows the row and moves the next field.
- The character counter appears at 80 % of the limit.
- `locked` means policy: a lock icon and visible reason text. Touch has no `title`.
- Prefix and suffix are drawn inside the field with no pointer events.
- A checkbox collects intent, written on Save. A switch IS the save, so it does not belong in a cancellable form; it holds only the intent in flight, and a failed write slides it back.
- A date pair is checked WHILE typed: one pure function of (from, to, today) feeds the message under the fields on every render and the schema's `superRefine`. Errors block; warnings do not.
- A saved draft holds only what the user typed, never a masked value or a fetched record.
- The schema library's default English messages are replaced by one global error map in the product language.

## Money and quantity

| Rule | Detail |
|---|---|
| Value | A decimal string, never a JS number; a product on integer minor units converts at one helper, at the API's edge |
| Grouping | As typed, with the caret kept; Backspace on a drawn separator takes the neighbouring digit |
| Scale | A third decimal is refused; a typed dot pauses grouping until blur |
| Paste | Read through the field's own scale; an ambiguous "1.500" is resolved by that scale |
| Copy | Returns the CANONICAL value, not the grouped display: the paste target validates length |
| Rounding | Truncate, never round |
| Fill | Money is zero-filled, quantity is not |
| Unit | A quantity renders with its unit in the same cell |

An identifier mask keeps the RAW value, and an empty field has no copy button.

## Phone

Store E.164 only. Recognise `+cc`, `00cc`, trunk-zero and bare national; the country selector follows the paste; shared calling codes (`+1`, `+7`) are resolved by leading-digit patterns; cap the national length per country. Country names come from `Intl.DisplayNames`, never a flag alone.

## Secrets

Native password input. Copy is primary. Reveal is temporary with a visible countdown. Strength measures length, with leet undone. A generator uses `crypto.getRandomValues` and refuses otherwise. A failed clipboard is stated.

## Dates

- A date is typed AND picked.
- A paste is detected by growth of more than one character and left untouched: re-slicing "1.9.2026" at 2/4/8 yields "19.20.26", a different valid-looking date.
- In a range the separator appears only on the NINTH digit. A second click never errors: clicking backwards flips the range.
- A half-made selection never reaches `onChange`. Escape and outside press revert for free.
- The same value is never emitted again: a range usually lives in the URL, and a needless change rewrites the query, resets the page and invalidates the list.
- A named period covers the WHOLE period ("this month" = 1 to 30). A rolling window ends today ("last 7 days" includes today). Mixing them returns a different set from the report it will be reconciled against.
- The "Today" button SELECTS today, and is absent when today is outside min/max.
- Today is a dot above the number (`aria-current="date"`), non-working days a dot below, outside days dimmed and unclickable.
- An all-day record's end is EXCLUSIVE: a record ending on the 16th prints "15".
- A business "today" is the viewer's local calendar day, never `toISOString().slice(0, 10)`: UTC says yesterday until 03:00 at UTC+3.

## Select and combobox

- One own select everywhere, when the design system has one: the OS popup ignores every token and sits beside a custom combobox as a second application. It meets the full listbox contract.
- Typeahead works. Escape restores the value the field had when it OPENED. Real focus stays on the trigger, with `aria-activedescendant`.
- A remote list is not re-filtered in the browser: the server returned synonyms on purpose.
- A windowed list follows SCROLL position, not the highlighted row (a window tied to the highlight left rows blank in an 81-row list), and takes row height from rendered rows.
- Search folding must preserve string length, or every highlight index shifts. Folding strips diacritics for search; EQUALITY must not fold, since "sogut" and "söğüt" are different words.
- A picker that finds people matches the display name, not only the e-mail, and lists "Full name, e-mail".

## Tag input

Enter and comma commit, and the comma never enters the box. Enter always `preventDefault`s: the input lives inside a form. A paste containing comma, semicolon, newline or tab is a list. A duplicate is NOT swallowed: say it in a sentence, mark the colliding chip with the hairline, keep the text. In an empty box Backspace SELECTS the last tag first and deletes second. Every chip's remove button name includes the tag. Limits are stated in place.

## File upload

Zones count `dragenter`/`dragleave` depth (a boolean flickers whenever the pointer crosses a child), call `preventDefault` on `dragover` (else the browser navigates to the file), reset `input.value` after each pick, draw progress with `transform: scaleX`, keep the bar on finished rows, name every rejected file with the rule it broke, and never treat 100 % as ready when a scan follows. "Scanning" has no cancel; infected has no retry, since the same bytes find the same thing; could-not-scan has one. The component does not own the queue: a tab switch would kill it.

## Anti-patterns

- `type="number"` for money.
- A placeholder as the label.
- A toast for a field validation error.
- `new Date(value)` on a `YYYY-MM-DD` string.

See also: [standards/forms-and-validation.md](standards/forms-and-validation.md) · [standards/widget-catalog.md](standards/widget-catalog.md) · [standards/i18n.md](standards/i18n.md)
