# Design Craft — the Human-Designed Contract

Normative home of principle 8 (**Crafted**): every generated surface must read as if a
human designer made deliberate decisions. This doc defines what "deliberate" means and
how to verify it. It layers ON TOP of the active style pack
([standards/design-language.md](standards/design-language.md)) — a style tells you the
materials; craft tells you the composition.

## 1. AI-tell blocklist

HARD RULE: None of the following ships. Each is a statistically-default output that instantly reads as generated.

| Forbidden tell | Why it reads generated | Do instead |
|---|---|---|
| Inter (or system default) as every face, undeclared | No typeface decision was made | Declare the 3-face pairing (§2) |
| Purple-to-blue gradient on white (`from-purple-500 to-blue-500`) | The default "modern SaaS" wash | Gradient discipline (§6) |
| Hero followed by three equal feature cards | The template composition | Approved asymmetry (§5) |
| Uniform 16px gap on every container | No rhythm decision | Spacing rhythm (§3) |
| Emoji as icons (`<span>🚀</span>`) | No icon system | lucide-react, one family (§6) |
| Every card identical radius + shadow | Flat visual weight, no hierarchy | Depth tiers (§6) + focal rule (§4) |
| `text-center` on every section | Center is the no-decision alignment | One alignment axis per view; center only short standalone statements |
| Lorem-flavored copy ("Unlock the power of…", "Empower your workflow") | Filler, not domain language | Concrete {{PROJECT_NAME}} nouns; toast/CTA copy = subject + verb |

## 2. Typography pairing

HARD RULE: Every project declares three faces — display, body, mono — filled into the `--type-display/body/mono` slots. The active style pack offers exactly 3 named pairings; pick one during setup and record it in `src/styles/style-pack.css`.

Pairings follow one of three archetypes — the style pack names its three concrete
instances of these in its Typography direction section:

| Archetype | Display | Body | Mono | Reads as |
|---|---|---|---|---|
| Editorial | high-contrast serif | humanist sans | geometric mono | considered, publication-grade |
| Technical | grotesque sans (tight) | same family, lighter weight | tabular mono | precise, tool-like |
| Warm | rounded/display sans | neutral sans | soft mono | approachable product |

Font loading: max 2 loaded families + mono, `font-display: swap`, subset to used
scripts, self-hosted (budget: [standards/performance-budgets.md](standards/performance-budgets.md)).

Sizes come from a modular scale by ratio — never arbitrary per-element steps.

| Profile | Ratio | Scale from 16px base (rounded) |
|---|---|---|
| admin | 1.20 | 11 · 13 · 16 · 19 · 23 · 28 · 33 · 40 |
| ui | 1.25 | 13 · 16 · 20 · 25 · 31 · 39 · 49 · 61 |

Apply the `{{FRONTEND_PROFILE}}` row. Rules:

- Public surfaces: body ≥16px, the display face only at step +3 and above. Dense panels: a 14 px base on the fixed scale 11, 12, 13, 14, 16, 20, 24, 28, 34, because the tables are the product.
- Letter-spacing tightens as size grows: `-0.01em` per step above +2.
- Digits in a COLUMN and identifiers (lot, document number, IBAN, plate) use `--type-mono` with `tabular-nums`. A FIGURE that stands alone (KPI, donut total, legend, tab count) uses the body face with `tabular-nums`: mono made a lone number 10 to 15 % wider and read as code. Two facts per cell beat two columns.
- A look is 3 to 5 named decisions plus a "what this is not" list: [standards/design-language.md](standards/design-language.md) records them.

```css
/* globals.css — scale as tokens; no off-scale font-size anywhere */
:root { --text-ratio: 1.25; --text-base: 1rem;
  --text-lg: calc(var(--text-base) * var(--text-ratio));
  --text-xl: calc(var(--text-lg) * var(--text-ratio)); /* …continue per step */ }
```

## 3. Spacing rhythm

Base grid: 4px — every margin, padding, and gap is a multiple of 4
(enforcement: [standards/design-tokens.md](standards/design-tokens.md)).

Craft lives in the rhythm BREAKS, not the grid:

- Within a component: 4–12px. Between sibling elements: 16–24px.
- Between sections: jump TWO steps at once — 64px or 96px section padding — creating
  breathing zones. A page whose gaps are all one value has no rhythm.
- Related items sit visibly closer than unrelated items (proximity = grouping); if a
  divider is needed to show grouping, the spacing failed first.

| Profile | Density | Control padding | Stack gap | Section padding |
|---|---|---|---|---|
| admin | dense-but-calm | 8 / 12 | 12–16 | 48 / 64 |
| ui | airy | 12 / 16 | 24 / 32 | 64 / 96 |

## 4. Focal hierarchy

HARD RULE: Each view names exactly ONE primary focal element (hero heading, headline KPI, or the primary action) — declared in a comment at the top of the page component. Two competing focal points = redesign.

- The view's top heading sits ≥2 scale steps above body text.
- Visual weight budget per view: one large element, at most three medium, everything
  else quiet (`--fg-muted`, small, low-contrast surfaces).
- One primary Button per view; all sibling actions are secondary/ghost variants
  ([standards/component-system.md](standards/component-system.md)).
- De-emphasize with `--fg-muted` and size — never with opacity on text.

```tsx
// features/{{DOMAIN_A}}/pages/AnalyticsReportPage.tsx
// FOCAL: total-revenue KpiTile — oversized numeral; all other tiles quiet.
export function AnalyticsReportPage() {
  return (
    <PageShell title="Analytics">
      <KpiTile id="revenue" size="hero" />        {/* the ONE focal element */}
      <div className="grid grid-cols-3 gap-3">
        <KpiTile id="orders" size="quiet" />      {/* supporting cast */}
        <KpiTile id="customers" size="quiet" />
        <KpiTile id="refunds" size="quiet" />
      </div>
    </PageShell>
  );
}
```

## 5. Intentional asymmetry

Symmetric, evenly-split layouts are the no-decision default. Use an approved pattern:

| Pattern | Spec | Where |
|---|---|---|
| 60/40 offset hero | `grid-cols-[3fr_2fr]`, copy left, visual right; never 50/50 | ui landing |
| Staggered card grid | One card spans 2 columns or 2 rows; rest single | dashboards, bento |
| Oversized numeral KPI | Value ≥3 scale steps above its label; label `--fg-muted` | KpiTile |
| Offset section header | Heading left-aligned above full-width content, max-width 65ch | both profiles |

Rules: asymmetry serves hierarchy (the larger cell holds the focal element §4); the
composition stays ON the 4px/12-column grid — asymmetry is unequal division, never
misalignment. Data surfaces (tables, forms) are exempt: they stay symmetric and quiet.

```tsx
// 60/40 offset hero — copy leads, visual supports. Never grid-cols-2.
<section className="grid items-center gap-16 lg:grid-cols-[3fr_2fr]">
  <div className="max-w-[40ch]">
    <h1 className="font-display text-5xl tracking-tight">{headline}</h1>
    <p className="mt-6 text-lg text-fg-muted">{subcopy}</p>
    <Button size="lg" className="mt-8">{cta}</Button>
  </div>
  <ProductVisual />  {/* custom SVG, not a stock blob */}
</section>
```

## 6. Texture and depth

- **Texture**: the `--texture` slot holds a grain SVG data-URI rendered at 2–4%
  opacity on large surfaces (hero, page background) — subliminal material, never
  visible noise. Flat styles set it to `none`.

```css
--texture: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='0.8' numOctaves='2'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)' opacity='0.03'/%3E%3C/svg%3E");
```

- **Gradient discipline**: gradients blend neighbors of ONE hue ramp, or brand→transparent. Two saturated hues across white is blocklisted (§1). Per-style limits: [standards/design-language.md](standards/design-language.md).
- **Depth**: maximum 3 elevation tiers visible per screen, mapped to `--shadow-1..3`; higher surface = higher tier, no exceptions.
- **Icons**: ONE family — lucide-react, sizes 14/16/18, one stroke width project-wide (default 2).

- **Section backgrounds**: alternate `--bg` / `--surface-1` to delimit sections
  instead of decorative gradients or full-bleed brand washes.

HARD RULE: Stock illustration packs and emoji-as-graphics are forbidden. Illustrations are custom stroke SVGs drawn with `currentColor` + one brand accent (stroke width matching the icon set), so they inherit theme automatically.

## 7. Craft in the workflow

Compose BEFORE writing JSX. For every new view, decide and write down (in the page
component's header comment) three things:

1. **Focal**: which single element leads (§4).
2. **Pattern**: which asymmetry pattern structures the view, or "quiet/symmetric" for
   data surfaces (§5).
3. **Rhythm**: where the breathing zones fall (§3).

A view generated without these three decisions recorded fails review — the comment is
the audit trail that a human-grade decision was made, not a default emitted.

## 8. Craft checklist — run before shipping any page

1. One focal element named in a component comment; nothing competes with it.
2. Display face on the focal heading; body ≥16px; sizes all on the ratio scale.
3. Spacing has breathing zones (2-step section jumps), not uniform gaps.
4. At least one approved asymmetry pattern on marketing/dashboard views (data surfaces exempt).
5. ≤3 elevation tiers; radius per component type, not per whim.
6. Icons: one family, one stroke width, sizes 14/16/18 only.
7. Copy uses concrete domain nouns; zero filler phrases.
8. Brand color only on primary action / active state / focus / one accent.
9. Verified in light AND dark (`{{THEME_MODE}}`), plus the pack's quiet variant on data surfaces.
10. Anti-pattern grep below returns nothing.
11. No cursor, smooth-scroll, preloader or curtain effect the user did not confirm; confirmed ones meet
    [standards/performance-budgets.md](standards/performance-budgets.md) §Interaction effects.

## Anti-patterns (greppable)

- `from-purple-500`, `via-purple-500`, `to-blue-500` — blocklisted gradient.
- Emoji inside JSX markup used as an icon or illustration.
- `text-[15px]`, `text-[13px]` — off-scale font sizes.
- `gap-4` repeated on every container of a page — rhythm failure.
- `grid-cols-3` hero with three identical `<Card>` children.
- The same font family filling all three `--type-*` slots.
- `opacity-50` on text for de-emphasis instead of `--fg-muted`.

See also: [standards/design-language.md](standards/design-language.md) · [standards/design-tokens.md](standards/design-tokens.md) · [standards/motion-system.md](standards/motion-system.md) · [standards/component-system.md](standards/component-system.md) · [examples/ui-landing-page.md](examples/ui-landing-page.md) · [examples/admin-dashboard.md](examples/admin-dashboard.md)
