# Lead forms and contact channels

> Template note (delete on generation): generate this doc when `frontend.lead_capture` is true.

The form is often a public site's only awaited write. The server half: `patterns/public-lead-intake.md` in the backend's rulebook.

## Anti-spam without friction

- An off-screen honeypot field (`tabIndex={-1}`, `autoComplete="off"`, `aria-hidden`) that must stay empty.
- `elapsedMs` since mount, sent with the payload.
- An invisible captcha (Cloudflare Turnstile `appearance: "interaction-only"`) whose script loads only when the form is within 600 px of the viewport.
- The server accepts and drops a filled honeypot or a fill time under 2.5 s with a fake success, so bots learn nothing.
- Captcha tokens are single-use: reset after every failed attempt. A configured site key with no token blocks submit with a message.
- A direct-contact action beside Submit is the escape hatch if the captcha cannot load.

## Phone

A phone field always has a country: a dial-code picker plus the national number, validated with libphonenumber `isValidPhoneNumber(number, dial)`, never a regex, never a bare field. The API stores E.164.

- Default dial: picked dial, then picked country, then geo-derived country, then locale default.
- Normalise Arabic-Indic and Persian digits to ASCII, keep only digits, spaces and `()+-`, max 24, `autoComplete="tel-national"`, the row is `dir="ltr"`.
- Country search ignores diacritics, folds Turkish "ı" to "i", ranks name-prefix, then word-prefix, then English name or ISO code; a digit query matches dial codes only.
- The list opens below the field when 18 rem fit, else on the side with more room; a finger-opened list does not focus its search box.

## Error timing

Reward early, punish late. Show an error only after the field was left or after a submit attempt, never while the visitor types the field for the first time; after a failed attempt re-validate on change.

- A blocked submit focuses the first invalid field in visual order with `focus({ preventScroll: true })`, then scrolls with a header offset.
- A server error on a field clears as soon as that field changes.
- No automatic retry. While pending, submit is `aria-disabled`, never `disabled`; the form is `aria-busy`; fields stay editable.
- Never render an API `error.message`: map `error.code` to a localized messages key.

## Success

The success panel replaces the form, focuses its heading, addresses the visitor by first name, shows the reference in one unbreakable `dir="ltr"` run, and scrolls into view. Its copy must not promise a channel the visitor opted out of. The marketing opt-in appears only once an e-mail is typed, stays unticked, and clearing the address unticks it.

## The visitor's own draft

A multi-step form keeps what the visitor typed (name, e-mail, phone) in `sessionStorage` for the tab, or one tap on the header loses the whole form. Never files and never consent. It is cleared on success, nothing else reads it, and a storage error is swallowed.

## A form on the landing

A form on a landing page stays out of the first load: one landing read 266 KB gzip against a 240 KB budget, and 217 KB once the form stack and two smaller modules moved.

- A server shell of the same markup (`method="post"`, no action, so a no-JS submit never puts personal data in a URL) imports the form stack within 600 px of the viewport or at the first touch.
- The island replaces the shell in one commit and takes over what was typed, the focused control and its caret, and a submit pressed meanwhile.
- Test with the chunk held 1.5 s: no keystroke lost, focus kept.

## Contact channels

Every WhatsApp, phone and e-mail link is rendered by one channel component, never a bare `wa.me` or `tel:` link. The WhatsApp `href` is server-rendered and works without JS.

On click: create a short reference (channel prefix `W-`, `T-`, `E-` plus 6 characters from `23456789ABCDEFGHJKLMNPQRSTUVWXYZ`: read aloud on the phone), POST a fire-and-forget `keepalive` event (channel, placement, reference, locale, entity id, attribution), push `contact_click`, then open the channel. Never await the beacon, never show a tracking error.

Message templates carry `{ref}` and the entity name, so staff can tie the chat to its source. Placements are a stable kebab-case registry in one table. Events carry no names, phones, e-mails or free text.

Contact stays one step away on every page, and every dead end (404, route error, form success) offers a human channel.

## Backend-less form

A site with no backend can hand off to the mail client, and must never fail invisibly: validate (message ≤ 600 characters, since `mailto:` breaks past about 2000), navigate to the `mailto:` URL, then ALWAYS replace the form with a fallback panel: "your message is ready", a copy button, the plain address. Never `action="mailto:"` on the form.

## Anti-patterns

- A visible captcha on a lead form.
- `required` on the honeypot.
- A phone regex.
- Awaiting analytics before opening WhatsApp.
- "We will message you on WhatsApp" when the visitor said the number has none.

See also: [standards/conversion-and-onboarding.md](standards/conversion-and-onboarding.md) · [standards/analytics-and-consent.md](standards/analytics-and-consent.md) · [standards/forms-and-validation.md](standards/forms-and-validation.md)
