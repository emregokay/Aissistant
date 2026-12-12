# Multilingual public sites

> Template note (delete on generation): generate this doc when `i18n.multi` is true on the `ui` profile.

## Which language `/` opens

`/` answers 307 with `Cache-Control: private, no-store` (query kept) to the first of:

1. The language cookie, written only when the visitor picks a language in the switcher.
2. The language of the visitor's country (CDN header, else a local country database; the IP is never stored; where a country has several of the site's languages, the browser language decides).
3. The browser language among enabled languages.
4. English.

Inner pages are never redirected by country: a shared `/de/...` link stays German. A language disabled in the admin leaves the switchers and `/`, but its routes keep working.

Static-export variant: `localePrefix: "always"`, and the web server answers `/` by Accept-Language. A static export cannot run middleware.

## The switcher

It links THIS page in the other language, already in the server HTML (a language map derived from the sitemap). A language without that page links to its home.

## Fallback content

Content served in another language than the page's is marked with `lang` and `dir`, announced by a fallback notice, `noindex` with the canonical pointing at the original, and never emitted as structured data. Reviews are shown as written, never translated.

hreflang lists only locales where the page exists: a per-locale resolver returns `null` when there is no translation. `x-default` points at the language every unmatched country gets; the home page's `x-default` is the bare address that redirects by visitor language. Turn off the i18n framework's automatic alternate-link header when CMS slugs differ per locale: it announced a translated path that did not exist.

## Typography across languages

- A number and its unit are joined by a no-break space U+00A0 in message files. Names with hyphens never break. A link's arrow shares a `nowrap` span with the last word.
- `<html lang>` is set. Small text uses `hyphens: auto`; headings use `overflow-wrap: anywhere` and, below `md`, hyphenate with `hyphenate-limit-chars: 12 5 5`.
- Grid items get `min-w-0`, grids of titles `minmax(0,1fr)`. No hard-coded line breaks: Turkish runs 10 to 20 % longer. Test with the longest compounds: a German word widened a 360 px page by 93 px.
- CSS `text-transform` upper-cases in the page language, so brand names inside uppercase labels carry `lang="en"`.
- Serif display faces default to old-style numerals: stats use `lining-nums tabular-nums` ("12.000+" read "12.ooo+").

## RTL

Logical utilities by default. Every physical transform or origin ships with its `rtl:` pair. Directional glyphs flip, media glyphs do not. Phone numbers, figures and time ranges are `dir="ltr"`; text of unknown language gets `dir="auto"`; counts and dates use Latin digits (`ar-u-nu-latn`). An RTL locale gets its own font pair and looser line height.

## Language of parts

Text in another language than the page carries `lang` and `dir`: reviews, fallback content, brand lines.

## Anti-patterns

- Redirecting `/de/x` by IP.
- hreflang pointing at a page that does not exist.
- A mixed-language page with no notice.
- `dir="rtl"` on a phone number.

See also: [standards/i18n.md](standards/i18n.md) · [standards/seo-meta-and-social.md](standards/seo-meta-and-social.md) · [standards/routing-and-navigation.md](standards/routing-and-navigation.md)
