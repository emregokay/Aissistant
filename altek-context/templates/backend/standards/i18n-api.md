# i18n — API Layer

The API is machine-first. Localization changes exactly one thing: **human-readable
`message` strings**. Codes, field names, keys, and data stay locale-invariant.

HARD RULE: `error.code` values are machine contracts — never localized, never
reworded per locale.

HARD RULE: log messages and event tags are always English, regardless of request
locale; the locale travels as a metadata field (`ctx.locale`), never as the log language.

## Locale resolution

`ctx.locale` is set once by the `onRequest` context hook
(`../backend/middlewares.md`) and read everywhere via `ctx` — never re-derived from
headers downstream.

| Priority | Source |
|---|---|
| 1 | `X-Locale` header (exact tag) |
| 2 | `Accept-Language` (first supported match, quality-ordered) |
| 3 | `{{PRIMARY_LOCALE}}` (default) |

The resolved value is checked against the supported-locales allowlist from
`#config/env`; an unknown locale silently falls back to the default — never a 4xx,
and never used raw as a lookup key.

## Message catalog

Human messages are resolved from a catalog **keyed by error code**, at the edge
(global error handler) — services keep throwing `Errors.*` with English messages and
know nothing about locales.

```ts
// #core/i18n — catalog keyed by error code, per locale
const catalog: Record<string, Record<string, string>> = {
  en: { NOT_FOUND: "Resource not found", IDEMPOTENCY_KEY_REQUIRED: "Idempotency-Key header is required" },
  "{{PRIMARY_LOCALE}}": { /* ... */ },
};

export function resolveMessage(code: string, locale: string): string | undefined {
  return catalog[locale]?.[code] ?? catalog["{{PRIMARY_LOCALE}}"]?.[code];
}
```

The error handler sets the outgoing `message` to
`resolveMessage(err.code, ctx.locale) ?? err.message` — codes without a
catalog entry fall back to the English message (5xx masking still applies,
`error-handling.md`).

## Validation details

Issue messages are selected per request by the process-wide map in
[standards/validation.md](standards/validation.md) §Messages — never a per-parse map.

Only issue `message`s localize — `details` paths and field names remain machine keys
the client maps to its own form labels.

## Dates and numbers

Serialization is a **client concern**. The API emits values in the formats of
[standards/api-standards.md §Wire formats](standards/api-standards.md) — never pre-formatted,
locale-shaped strings.

Localized entity *content* (translated titles/descriptions) is a data-model concern
(translation columns/tables), not an API-layer transform — the mapper picks the
requested locale's column and still returns one flat DTO.

## Anti-patterns

- Localized or reworded `error.code` values — clients branch on them.
- `accept-language` read anywhere outside the context hook.
- `toLocaleDateString` / `Intl.NumberFormat` in services or mappers.
- Business logic branching on `ctx.locale` — locale selects strings, never behavior.

See also: [standards/error-handling.md](standards/error-handling.md), [standards/validation.md](standards/validation.md),
[standards/api-standards.md](standards/api-standards.md),
[backend/middlewares.md](backend/middlewares.md),
[backend/mappers.md](backend/mappers.md).
