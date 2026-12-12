# Showcase catalogue

For a brand showcase whose shown record is a priced catalogue (`product.priced_catalogue`). A portfolio skips this doc.

## Variants

- A variant is one cell of size × option. The SKU `<code>-<size>-<option>` is written once. Prices are integer minor units; an empty price cell means "not sold".
- `priceFrom` is derived in the transaction that changes variants, never typed.

## The clicked price is the landed price

A listing price is the cheapest active variant and says so ("from"), through one label helper. The detail page opens on that variant: the default option, then the cheapest size in it, ties to the editor's default; an explicit URL parameter wins. A test compares card and page for every seed product. On one site 12 of 12 products opened higher than their card, by 10.7 to 82.8 %.

## Images

- One image set per option, with a null-option fallback, saved by ONE whole-collection PUT. An option's own set silently replaced the shared one until the fallback rule was written.
- A new picture is the cover while the set has none, then gallery; hover is never a default: a role default left two photos insufficient for publishing.
- An option switch preloads the first image of the others at idle (≤ 4, skipped on Save-Data) with the frame's own `sizes` and `quality`, or the browser fetches another URL.
- A CSS tint in a design is replaced by real sets.

## Selling later

One flag in the public payload, never a client env variable, read only in the app layer, which passes a slot. ESLint bans the commerce folder and cart words elsewhere; Playwright asserts the words absent and the route 404. These guards pass on the live site; the switch itself has never run, so its checklist stays an open question of this family.

## Anti-patterns

- A price cell of `0` meaning "not sold".
- A listing price computed in the client.
- A per-click API call for a catalogue of under 100 products ([standards/public-rendering.md](standards/public-rendering.md) §A filterable index).

See also: [domain/product-family.md](domain/product-family.md) · [standards/public-rendering.md](standards/public-rendering.md)
