# Product family: Corporate site

> Template note (delete on generation): instantiated as `domain/product-family.md` per
> `catalog/README.md`. Status **proven**: one live bilingual company site.

## Identity

A company's marketing site, read by a technical buyer who has read a hundred agency sites. Candour converts better than urgency. No backend at first. Art direction is measured, not asserted: a first-screen budget, a style blend with proportions, contrast measured on every surface.

## When to pick this family

| Pick it | Pick something else |
|---|---|
| A brochure-shaped site with a contact path | A catalog with a cart: `ecommerce` |
| Marketing for a product that lives elsewhere | A multilingual lead machine with a CMS: `health-tourism`; an owner who edits the site in a panel: `brand-showcase` |

## First decisions

| # | Question | Why it cannot wait |
|---|---|---|
| 1 | Static export or server? | A static export cannot run middleware: language at `/` is answered by the web server |
| 2 | Where does contact go? | Mail hand-off first, a server action later; the privacy notice ships with any server-side collection |
| 3 | What proof do we actually have? | No invented metric, logo or testimonial; a qualitative claim cannot be disproved |
| 4 | What is the one signature gesture? | One hover motif, one glass zone, one pill: named before the first section |

## Surfaces

| Surface | Users | Template and profile | Lane | Density |
|---|---|---|---|---|
| Site | Buyers | frontend, `ui`, `frontend.rendering=next` | `hand-built` | Airy: 56 to 80 px mobile, 120 px desktop section padding |

## Core model

Localized content records (hero, proof, solutions, process, security, legal) in a validated content folder · showcase projects (category, project, demo id, stack chips) · a contact message.

Content is data validated at build; records' caps are the design decision ([standards/cms-driven-pages.md](standards/cms-driven-pages.md) §Content as data). One async server-only `getContent(locale)` resolves the whole tree, so an admin API later replaces the source with no component change.

## Screens

| Family | Sections | Notes |
|---|---|---|
| Landing | Nav capsule, hero and system diagram, proof strip, what we do, showcase, featured product, selected systems, how we work, security and ownership, final CTA with contact form, footer | Two dark sections only, as rhythm breaks |
| Overlays | Mobile menu, legal sheet, showcase panel | The menu traps focus, the showcase does not |
| Results | 404, error poster, mail fallback panel | |
| Later | Solution pages, case studies | Each ends with a conversion block |

## UX rules of this family

- **Conversion ladder:** start a project, explore the showcase, read. The primary CTA appears at three decision points only.
- **The first screen is a budget:** hero and proof strip share exactly one viewport at 1440×900, 768×1024 and 375×812 ([standards/marketing-and-landing.md](standards/marketing-and-landing.md)).
- **Show working interfaces,** not screenshots ([standards/marketing-widgets.md](standards/marketing-widgets.md) §Live showcase).
- **A visible approval-gate step** in the process section: buyers look for how decisions are made.
- **Honesty is a rule set:** a banned-phrase list per locale; no fake scarcity, no exit-intent popup, no chat widget that opens itself; the legal entity's name in the footer and legal pages only.

HARD RULE: a call to action that can fail invisibly is worse than none. A form that hands off to a mail client ALWAYS ends on a fallback panel with a copy button and the plain address.

## Integrations and compliance

Mail-client hand-off, then a server action · web-server locale redirect · analytics only when a question needs it · a data-protection disclosure ships in the same change as any server-side collection · cookie text covers embedded origins · WCAG 2.2 AA with measured contrast.

## Build order

1. Tokens and the three signature decisions, measured.
2. Hero to first-screen budget.
3. Content schema, then sections.
4. Showcase, last: it is the heaviest part and must not touch LCP.

## Anti-patterns

- A stock photo, glowing orb or 3D blob.
- Lorem, TBD or "Coming soon" in a shipped section.
- A second accent or a second hover language.
- `action="mailto:"` on a form.
- A logo wall nobody gave permission for.
