# Feedback in place

On a public site, feedback appears in the same visual region as the control that caused it. Both public sites arrived at this independently; toasts belong to signed-in work areas. This overrides the toast wrapper of [standards/notification-and-feedback.md](standards/notification-and-feedback.md) for public pages. A signed-in account area may keep its toast.

| Event | Feedback |
|---|---|
| Form submitted | The form is replaced by its success panel |
| Copy button | Its label becomes "Copied" for about 2 s |
| Project or tab change | An `sr-only` `aria-live="polite"` line |
| Field error | Text under the field tied by `aria-describedby` with `aria-invalid`, never a border colour alone |
| A failure the visitor may need twice | Persists until resolved |

- No toast or snackbar library, no `alert()` or `confirm()`.
- Never put `aria-live` on a container that wraps interactive content: it re-announces on every click. Announce from a dedicated node holding only the message.
- `role="status"` for confirmations, `role="alert"` only for something the visitor must act on.
- A success message renders only after the promise it describes resolved: a fake spinner followed by "submitted" hid failed requests.
- Never render an API `error.message`, which is written for the admin: map `error.code` to a localized messages key.

See also: [standards/notification-and-feedback.md](standards/notification-and-feedback.md) · [standards/accessibility.md](standards/accessibility.md) · [standards/forms-and-validation.md](standards/forms-and-validation.md)
