# Section registry and UI copy

> Template note (delete on generation): generate this doc when `frontend.cms` is true.

The site half is `standards/cms-driven-pages.md` in the site's own tree; this is the API's half, which every CMS site otherwise rebuilds from nothing.

## Sections

A page section is a singleton per `(page, key)`, declared once in code:

```ts
export const SECTION_REGISTRY = {
  HOME: {
    HERO: defineSection({
      label: "Hero", order: 10, media: ["imageMediaId"],
      schema: z.strictObject({
        headlineLines: z.array(z.string().max(40)).max(4).optional(),
        intro: z.string().max(600).optional(),
        imageMediaId: z.uuid().optional(),
      }),
      defaults: { headlineLines: ["…"], intro: "…" },
    }),
  },
} as const satisfies Record<PageKey, Record<string, SectionDef>>;
```

- The schema is a strict object. With defaults in the API, every field is optional, and absent means "use the default or hide the element", never `""`.
- `media` lists the content paths holding media ids; a unit test fails a uuid field missing from the list.
- A key without a row reads as enabled, at the registry's order, `version 0`, with the defaults; with no defaults in the API it is absent. `PATCH` with `version: 0` creates the row; a concurrent first save loses with 409 `STALE_VERSION`.
- `content` is replaced as a whole object and validated by the key's schema.

HARD RULE: stored section content is written only through the registry. The public read re-validates it and drops an invalid section, never a 500. SQL and seed shortcuts around the schema are defects.

## UI copy

Shared chrome strings: buttons, labels, aria text, badge sentences. Decide once who owns the keys and the defaults, per the build order:

| Owner | When | Then |
|---|---|---|
| API (default) | The API exists before the site | Keys are an enum in the OpenAPI file, so the site's `copy(key)` is type-checked and the site bundles no defaults |
| Site | The site is built first, on mock fixtures | The site holds keys and defaults; the API stores overrides and checks grammar only, and a default in the API is a defect |

The table holds overrides only. Keys are dotted `<area>.<name>`.

- An unknown key, an override that drops a `{token}` of its default, or a value over 2000 characters is 400.
- A test fails a key the site never calls. A usage guard found 5 dead keys in one site's 144.
- Boundary: a page's editorial paragraphs are section content, chrome is UI copy, and one string never lives in both.

## Links an editor types

A menu item, button, social or map link passes a whitelist grammar, never `\S*` or `z.url()`: `/\evil.example` passed a regex, and a browser reads it as `//evil.example`, an open redirect from a menu item.

| Form | Grammar |
|---|---|
| Site path | One leading `/`, single-slash segments of `A-Za-z0-9._~-`, no `.` or `..`, `%XX` only for harmless bytes |
| Absolute | `https:` with an ASCII host and no user-info |
| Channel | `mailto:`, `tel:` |

Printable ASCII only. A stored row that fails reads as its default. A property test against the WHATWG parser asserts an accepted path stays on the origin.

## Anti-patterns

- A hand-written form or route per section.
- A default duplicated in the site's bundle.
- A section's `content` written by a seed script around its schema.

See also: [integrations/site-revalidation.md](integrations/site-revalidation.md) · [standards/validation.md](standards/validation.md)
