# Design-Style Catalog — mobile (template-only)

Drives interview question M3 ([../../../ORCHESTRATOR.md](../../../ORCHESTRATOR.md) §Mobile interview). This file is
NEVER emitted into a generated repo ([../MANIFEST.md](../MANIFEST.md)). Exactly ONE `design-styles/<pack>.md`
is instantiated as `standards/design-language.md`; the other eleven never leave the kit.

## Selection questionnaire

Ask (or infer from the profile and the brief) before reading the matrix:

| # | Question | Answers | Decides |
|---|---|---|---|
| S1 | Product type | field/internal tool · B2B SaaS companion · consumer utility · consumer media/social · commerce/fintech | column to read in the matrix |
| S2 | Audience | operators (daily, hours, gloves/outdoor) · customers (minutes, thumbs) · readers | tolerance for visual noise and glass |
| S3 | Data density | forms/lists dominant · mixed · content/media dominant | weight of the quiet variant |
| S4 | Brand adjectives (pick 3) | calm, trustworthy, premium, playful, bold, technical, editorial, warm, native | shortlist below |
| S5 | Theme primary | light · dark · both | `{{THEME_MODE}}` (default `both`); dark-primary favors `dark-aurora` |
| S6 | Platform weight | Android-first · iOS-first · equal | Material packs vs `cupertino-native` |

Shortlist rules:

- Profile `enterprise` → `enterprise-clean` unless the brand mandates otherwise; profile `consumer` → `material-you` unless S4/S6 say otherwise.
- S3 = forms/lists dominant → only Low or Low-Med a11y-risk packs with a strong quiet variant: `enterprise-clean`, `material-you`, `cupertino-native`, `minimalism`, `bento-modernism`.
- S4 calm/trustworthy → enterprise-clean, minimalism, cupertino-native · premium → liquid-glass, glassmorphism, dark-aurora · playful → material-expressive, claymorphism · bold → neubrutalism, material-expressive · technical → dark-aurora, minimalism · editorial → editorial-big-type · native → cupertino-native (iOS-first) or material-you (Android-first).
- S5 = dark → `dark-aurora` is the native pick; `claymorphism` degrades worst in dark.
- S6 = iOS-first consumer → `cupertino-native`; it is never chosen for Android-first products.

## Suitability matrix (all 12 packs)

The High-risk selection rule (state the risk at confirmation; carry the pack's "A11y & performance warnings" section
unabridged into the generated doc) is owned by [../../../ORCHESTRATOR.md](../../../ORCHESTRATOR.md) §Design-style decision aid — apply it.

| Pack | Consumer fit | Enterprise fit | A11y risk | Perf risk (mobile) | Cost center |
|---|---|---|---|---|---|
| enterprise-clean | Good (logged-in product surfaces) | **Default** | Low | Low | none — zero blur, 1 shadow tier in lists |
| material-you | **Default** | Good (quiet variant on) | Low | Low | palette regeneration once at startup (dynamic color) |
| material-expressive | Excellent (Android-first, playful) | Poor | Low-Med | Low-Med | springy motion, shape morph on press |
| cupertino-native | Good (iOS-first) | Good (iOS-only fleets) | Low | Low | none; emulation of iOS chrome via tokens |
| minimalism | Excellent (utilities, reading) | Good | Low | Low | none |
| dark-aurora | Good (dev/finance, dark-primary) | Poor (dashboards only) | Low-Med | Medium | gradient overdraw — texture must be a cached asset |
| glassmorphism | Good (fintech, media shells) | Refuse (shell overlays only) | **High** | **High** | `BackdropFilter` per glass surface |
| liquid-glass | Good (premium iOS-adjacent) | Refuse | **High** | **High** | `BackdropFilter` + highlight layers |
| bento-modernism | Good (home/dashboard grids) | Good (dashboards) | Low-Med | Low | tile overflow at text scale 2.0 |
| editorial-big-type | Excellent (content, news, docs) | Poor | Low | Low | line length and text scaling discipline |
| neubrutalism | Good (dev tools, youth brands) | Refuse | Low-Med | Low | saturated color pairs — contrast checks |
| claymorphism | Good (kids, onboarding) | Refuse | Medium | Medium | ≥ 2 blurred `BoxShadow` per card |

Defaults: `enterprise` profile → `enterprise-clean`; `consumer` profile → `material-you`. The agent recommends and says why.

## Style-pack mechanics

Every pack is a recipe for ONE file: `lib/core/theme/style_pack.dart`, which fills the `AppStyle` slot set
(`surface1..3`, `surfaceOverlay`, `blurSigma`, `borderWidth/Color`, `radiusSm..Xl`, `shadow1..3`, `textureAsset`,
`displayFont/bodyFont/monoFont`, `motionMultiplier`, `extras['sp.*']`). The slot contract, the "pack edits only
`style_pack.dart`" rule and the "widgets never branch on style name" rule are owned by
[../core/standards/design-tokens.md](../core/standards/design-tokens.md) §AppStyle — this catalog applies them.

- A pack never redefines `ColorScheme` roles. Its Palette strategy names ONE `DynamicSchemeVariant`, says whether dynamic color is honored, and lists any `scheme.copyWith(...)` tweak explicitly — each tweak re-runs `textContrastGuideline` in light and dark.
- A pack never contains component code. Component treatments are bounded to **Button / Card / Input / Sheet / Nav** — five rows, consumed as `ThemeData` component themes.
- A pack declares exactly **3 named type pairings** of BUNDLED families; one is chosen at instantiation.
- A pack sets ONE `motionMultiplier` (0.6–1.2); `AppMotion` is the only reader.
- A pack carries its own A11y & performance warnings — risks are stated in the pack, not discovered in production.
- A pack defines `stylePack(ColorScheme)` AND `quietStylePack(ColorScheme)` (its quiet variant, usually `stylePack(s).copyWith(...)`).

## Instantiation (chosen pack → `standards/design-language.md`)

1. Copy `design-styles/<pack>.md`; retitle `# Design Language: {{PROJECT_NAME}}`.
2. Fill `{{BRAND_COLOR}}` (as `0xFFRRGGBB` in the recipe comment) and `{{THEME_MODE}}`.
3. Pick ONE type pairing with the user; delete the other two rows; write the three family names into the recipe.
4. Prune the token recipe per `{{THEME_MODE}}`: `light` → nothing to delete — the `<!-- IF:theme.dark -->` blocks (`_dark(...)` and its `.dark` switch arm) prune themselves and the `_ => _light(s)` arm stays; `dark` → delete `_light(...)` and rewrite the fallback arm to `_ => _dark(s)`; `both` → keep both. Packs that derive both schemes in ONE `stylePack(s)` (`minimalism`, `glassmorphism`, `liquid-glass`) have no `_light`/`_dark` — prune the `dark ? a : b` ternaries instead; `dark-aurora` is dark-first (`_light` is its quiet fallback; refuse it when `{{THEME_MODE}}` = `light`).
5. If the matrix marks the pack High risk, keep the "A11y & performance warnings" section verbatim.
6. Emit `lib/core/theme/style_pack.dart` in the scaffold matching the recipe exactly, fonts under `assets/fonts/` with `pubspec.yaml` entries.

HARD RULE: the generated `standards/design-language.md` contains only concrete values — no `TBD`, no "choose later", no unresolved tokens (`grep -n '{{'` over the output returns zero lines).

## Mixing rule

HARD RULE: ONE primary pack per app. A secondary pack may appear only in ONE bounded zone named in the design language doc (e.g. a glass `AppSheet` over a `material-you` base; a bento grid on the home route of an `enterprise-clean` app). The zone reuses the primary pack's slots plus `extras['sp.*']` — never a second `style_pack.dart`, never a second `AppStyle`.

## Quiet variant

HARD RULE: data-dense surfaces — forms ≥ 6 fields, data lists and tables, settings screens, bulk-action screens — render the pack's quiet variant (`quietStylePack`), installed for the screen subtree by `AppScaffold(quiet: true)`. Every pack defines one; a pack that cannot state a quiet variant is unfit for the enterprise profile. The generated owner of the `quiet` parameter and its screen list is [../core/standards/component-system.md](../core/standards/component-system.md) (AppScaffold row); packs state only what quiet means for their slots.

## Fixed file skeleton (every `design-styles/<pack>.md`, ≤ 100 lines target, 130 absolute)

`# Style Pack: <Name>` → one-line intro naming `standards/design-language.md` and the slot owner → Identity (3 lines:
era, feel, what it communicates) → When to choose / when to refuse → Palette strategy (seed + scheme variant + surface
tiers + dynamic color stance) → Token recipe (Dart `stylePack` with `AppStyle(...)` concrete values, light + dark, any
`ColorScheme` tweak) → Typography direction (3 named pairings, bundled families) → Motion character (multiplier + notes)
→ Component treatments (Button / Card / Input / Sheet / Nav only) → Quiet variant → A11y & performance warnings
(`BackdropFilter`, shadows, contrast, text scaling) → Anti-patterns → Suitability (consumer/enterprise fit,
pairs-with / never-mix) → `See also:` line with generated paths only.

## Anti-patterns

- Emitting this catalog or any non-chosen pack into `ai-context/`.
- Two packs, or widgets branching on a pack name (`if (style.extras['sp.pack'] == 'glass')`).
- Picking by adjective alone ("make it premium" → `liquid-glass` on a field-service app with 12-field forms).
- A generated design-language.md with vague values ("subtle shadow", "roundish corners", "a bit slower").
- Instantiating a High-risk pack without its guardrail section, or with `blurSigma > 20`.
- A pack that redefines `ColorScheme` roles or `AppTokens` spacing to "fit the look".
- Pairing a forms-dominant product with a pack whose quiet variant is weak (S3 rule above).

See also: [../../../ORCHESTRATOR.md](../../../ORCHESTRATOR.md) · [../MANIFEST.md](../MANIFEST.md) · [../core/standards/design-tokens.md](../core/standards/design-tokens.md)
