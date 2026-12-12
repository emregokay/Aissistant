# Design-Style Catalog (template-only)

Drives interview Q3 ([../../../ORCHESTRATOR.md](../../../ORCHESTRATOR.md) §Interview). This file is
NEVER emitted into a generated repo ([../MANIFEST.md](../MANIFEST.md) Notes). Exactly ONE
`design-styles/<style>.md` is instantiated as `standards/design-language.md`.

## Selection questionnaire

Ask (or infer from Q0/Q1) before touching the matrix:

| # | Question | Answers | Decides |
|---|---|---|---|
| S1 | Product type | admin/internal · SaaS product · marketing/landing · content/docs · consumer app | column to read in the matrix |
| S2 | Audience | operators (daily, hours) · buyers (minutes) · readers | tolerance for visual noise |
| S3 | Data density | tables/forms dominant · mixed · content dominant | weight of the quiet variant |
| S4 | Brand adjectives (pick 3) | calm, trustworthy, premium, playful, bold, technical, editorial, warm | shortlist below |
| S5 | Theme primary | light · dark · both | `{{THEME_MODE}}`; dark-primary favors dark-native styles |

Shortlist rules from answers:

- S1 = admin/internal → `enterprise-clean` unless the brand explicitly mandates otherwise; `calm-console` when the screens carry semantic colour (security, monitoring, compliance, incident queues) or the brand hue sits within 30° of the danger hue.
- S3 = tables/forms dominant → only Low or Low-Med a11y-risk styles with a strong quiet variant: `enterprise-clean`, `calm-console`, `minimalism`, `flat-material`, `bento-modernism`.
- S4 calm/trustworthy → enterprise-clean, calm-console, minimalism · premium → liquid-glass, glassmorphism, dark-aurora · playful → claymorphism, flat-material · bold → neubrutalism, maximalism, retro-y2k · technical → dark-aurora, minimalism · editorial → editorial-big-type, minimalism.
- S5 = dark → `dark-aurora` is the native pick; `claymorphism`/`neomorphism` degrade worst in dark.

## Suitability matrix

Mirrors the decision aid in [../../../ORCHESTRATOR.md](../../../ORCHESTRATOR.md) §Design-style
decision aid (that table chooses; this one adds per-profile fit). The High/Very-high-risk
selection rule (state risk at confirmation; guardrail section mandatory in the generated
`standards/design-language.md`) lives there — do not restate it, apply it.

| Style | Admin fit | UI fit | A11y risk |
|---|---|---|---|
| enterprise-clean | **Default** | Good (product surfaces) | Low |
| calm-console | Excellent (semantic-colour consoles) | Good (logged-in product surfaces) | Low |
| minimalism | Good (quiet-first) | Excellent (SaaS, dev tools, content) | Low |
| flat-material | Good | Good (consumer) | Low |
| dark-aurora | Good (dashboards) | Excellent (dev-tool landing) | Low-Med |
| bento-modernism | Good (dashboards) | Good (feature marketing) | Low-Med |
| editorial-big-type | Poor | Excellent (content products) | Low |
| editorial-soft | Refuse | Excellent (premium service, hospitality, travel) | Low-Med |
| glassmorphism | Poor (shell/overlay only) | Excellent (hero, fintech marketing) | **High** |
| liquid-glass | Refuse | Good (premium consumer) | **High** |
| neubrutalism | Poor | Good (dev tools, portfolios) | Low-Med |
| skeuomorphism | Poor | Niche (audio/creative tools) | Low-Med |
| claymorphism | Refuse | Good (playful consumer, onboarding) | Medium |
| spatial-ui | Refuse | Niche (3D/AR-adjacent) | Med-High |
| maximalism | Refuse | Niche (campaigns) | Medium |
| retro-y2k | Refuse | Campaign/landing only | Medium |
| neomorphism | Refuse | Refuse (concept work only) | **Very high** |

## Style-pack mechanics

Every style file is a recipe for ONE file: `src/styles/style-pack.css`.

- It fills EXACTLY the slot contract defined in [../core/design-tokens.md](../core/design-tokens.md) §Style-pack slot contract (`--surface-1..3`, `--surface-overlay`, `--shadow-1..3`, `--blur-surface`, `--border-w`, `--border-color`, `--radius-sm/md/lg/xl`, `--texture`, `--type-display/body/mono`, `--motion-character`, optional `--sp-*`). Never brand/status colors, never component CSS.
- It declares exactly **3 named type pairings**; one is chosen at instantiation.
- It sets `--motion-character` — the duration multiplier read by [../core/motion-system.md](../core/motion-system.md).
- Component treatments are bounded to **Button / Card / Input / Overlay / Nav** — five rows, nothing else. Anything further belongs to the component system, not the style.
- It carries its own A11y & performance warnings section — risks are stated in the style file, not discovered in production.

## Instantiation (chosen style → `standards/design-language.md`)

1. Copy the chosen `design-styles/<style>.md`; retitle `# Design Language: {{PROJECT_NAME}}`.
2. Fill `{{BRAND_COLOR}}` and `{{THEME_MODE}}` (PLACEHOLDERS.md registry).
3. Pick ONE type pairing with the user; delete the other two rows.
4. Prune the token recipe per `{{THEME_MODE}}`: `light` → delete the `[data-theme="dark"]` block; `dark` → dark block becomes `:root`; `both` → keep both.
5. If the matrix marks the style High/Very-high risk, keep the a11y guardrail content verbatim.
6. Emit `src/styles/style-pack.css` in the scaffold matching the recipe exactly.
7. Name 3 to 5 decisions that make the look itself, plus a "what this language is not" list; where a client-approved design departs from the pack, a table `base rule | this site`; where styles blend, the proportions and the one bounded zone. Proven directions: the kit's `catalog/looks.md`. Then measure contrast from the FINAL token values, for light and dark as `{{THEME_MODE}}` requires, and write the result to `standards/design-language.md` under `## Measured contrast`. Every ratio is computed, never assumed; thresholds are owned by [../core/accessibility.md](../core/accessibility.md). Rows (format only):

   | Pair | Ratio | Verdict |
   |---|---:|---|
   | `--fg`, `--fg-muted`, `--fg-subtle` on `--bg` / `--surface-1..3` | n.nn:1 | body ✓ / FAIL |
   | `--brand` on `--bg` / `--surface-1..3` (links, actions) | n.nn:1 | |
   | primary-action label on `--brand` | n.nn:1 | |
   | focus ring on every surface it lands on | n.nn:1 | non-text ✓ / FAIL |
   | raw `{{BRAND_COLOR}}` on `--bg` | n.nn:1 | |

   Decisions the table drives:
   - If raw `{{BRAND_COLOR}}` fails for text on the light surfaces, it stays a fill or decoration; `--brand` maps to the first darker ramp step that passes.
   - The primary-action label is white or ink, whichever passes on `--brand` — never white by default.
   - The focus ring passes on every surface it lands on, not only on white.
   - Opacity-reduced text (`text-fg/60`) is measured as composited; where it fails, use `--fg-muted`.
   - A dark section inside a light theme gets its own rows.

HARD RULE: the generated `standards/design-language.md` contains only concrete values — no `TBD`, no "choose later", no unresolved placeholder tokens (`grep -n '{{'` over the output returns zero, per [../../../VALIDATION.md](../../../VALIDATION.md)).

## Worked examples

| Interview signal | Shortlist | Pick + why |
|---|---|---|
| Q1 `frontend-admin`, logistics ops tool, S3 tables-dominant | enterprise-clean | enterprise-clean — the default; operators, hours-long sessions, dense data |
| Q1 `frontend-admin`, security console for non-specialists, S4 calm/trustworthy, brand a red-orange | enterprise-clean, calm-console | calm-console — actions in ink so red keeps one meaning; the brand marks state only |
| Q1 `frontend-ui`, dev-tool docs+dashboard, S4 technical/calm, S5 dark | dark-aurora, minimalism | dark-aurora — dark-primary and technical audience; minimalism if `{{THEME_MODE}}` flips to light |
| Q1 `frontend-ui`, fintech landing, S4 premium/trustworthy, S3 content | glassmorphism, minimalism | glassmorphism for the marketing surface — High risk stated at confirmation, guardrails kept; the paired admin still gets enterprise-clean |

## Mixing rule

HARD RULE: ONE primary style per app. A secondary style may appear only in ONE bounded zone, named in the design language doc (e.g. glass treatment on shell overlays over a `minimalism` base; a `bento-modernism` grid on the dashboard route of an `enterprise-clean` admin). The zone reuses the primary pack's slots plus `--sp-*` extras — never a second `style-pack.css`.

## Quiet variant

HARD RULE: data-dense surfaces — DataTable, filter bars, forms ≥6 fields, settings pages — always render the style's quiet variant. Every style file defines one; a style that cannot state a quiet variant is unfit for the admin profile.

## Fixed file skeleton (every `design-styles/<style>.md`)

`# Style Pack: <Name>` → Identity (3 lines: era, feel, what it communicates) → When to
choose / when to refuse → Palette strategy → Token recipe (CSS block filling the slot set,
concrete values, light + dark) → Typography direction (3 named pairings) → Motion character
(multiplier + notes) → Component treatments (Button/Card/Input/Overlay/Nav only) → Quiet
variant → A11y & performance warnings → Anti-patterns → Suitability (admin/ui fit,
pairs-with / never-mix).

## Anti-patterns

- Emitting this catalog or any non-chosen style file into `ai-context/`.
- Two style packs, or components branching on style name (`if (style === "glass")`).
- Skipping the questionnaire and picking by adjective alone ("make it premium" → liquid-glass on an admin panel).
- A generated design-language.md with vague values ("subtle shadow", "roundish corners").
- Instantiating a High-risk style without carrying its guardrail section into the output.
- Pairing a data-dense product with a style whose quiet variant is weak (S3 rule above).

See also: [../../../ORCHESTRATOR.md](../../../ORCHESTRATOR.md) · [../MANIFEST.md](../MANIFEST.md) · [../core/design-tokens.md](../core/design-tokens.md) · [../core/design-craft.md](../core/design-craft.md) · [../core/motion-system.md](../core/motion-system.md)
