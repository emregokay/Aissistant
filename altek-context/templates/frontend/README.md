# Frontend template (React + TypeScript)

Kit documentation for `templates/frontend/`. This file is **never emitted** into a
generated `ai-context/` — it explains how the template is assembled.

## Assembly model

One generated rulebook = **core + ONE profile + ONE design style**, flattened per
[MANIFEST.md](MANIFEST.md) (the single source of file mapping and conditionality):

- `core/` — always-on standards (loading, mutation, motion, tokens, data, quality).
- `profiles/admin/` — dense back-office surfaces (DataTable, CRUD, dashboards).
- `profiles/ui/` — public/product surfaces (landing, SEO, consent, conversion).
- `design-styles/` — exactly one `<style>.md` is instantiated as
  `standards/design-language.md`; [design-styles/_catalog.md](design-styles/_catalog.md)
  drives selection and is template-only.
- `examples/` — reference implementations; profile-specific ones follow the profile.
- [../../catalog/](../../catalog/README.md) — overlays on top: a lane (`altek-ui`, `hand-built`) under `standards/kit-*`, a
  product family under `domain/`, a look as the starting answer to the style question.

Profiles are never merged; a fullstack project with two frontends gets two trees.
Collision rule: profile replaces core. Conditional rows (auth, realtime, CMS, boards, step-up, …) come from
discovery keys — skipped docs are pruned and the INDEX renumbered. The INDEX is long by design: it is a catalogue,
and an agent reads what its routing table names. A kit that supplies its own motion, skeletons and style pack skips
those three examples (`not frontend.ui_kit`).

## Init questionnaire inputs

| Question | Token(s) | Values |
|---|---|---|
| Profile | `{{FRONTEND_PROFILE}}` | `admin` \| `ui` |
| Lane | `frontend.lane` | `altek-ui` \| `hand-built`: `catalog/lanes/_catalog.md` |
| Product family | `product.family` | `catalog/families/_catalog.md`, or `none` |
| Look | `frontend.look` | a slug of `catalog/looks.md`; names a base pack |
| Design style | `{{DESIGN_STYLE}}` | one slug from `design-styles/_catalog.md` |
| Brand color | `{{BRAND_COLOR}}` | hex; default: agent picks and states why |
| Theme mode | `{{THEME_MODE}}` | `light` \| `dark` \| `both` (default `both`) |
| i18n | `{{I18N_MODE}}`, `{{PRIMARY_LOCALE}}` | `single-language` \| `multi-language` |
| Auth | `{{AUTH_TRANSPORT}}`, `auth.enabled` | `cookie` (default) \| `dual` \| none |

Full token registry: [../../PLACEHOLDERS.md](../../PLACEHOLDERS.md). Authoring rules
(length caps, `HARD RULE:` style, single normative home): [../../META_RULES.md](../../META_RULES.md).

## Run it

Generation is driven by [../../ORCHESTRATOR.md](../../ORCHESTRATOR.md) — discovery,
questionnaire, assembly, validation (`grep '{{'` and `grep '<!-- IF:'` must be empty).

See also: [MANIFEST.md](MANIFEST.md) ·
[design-styles/_catalog.md](design-styles/_catalog.md) ·
[../../ORCHESTRATOR.md](../../ORCHESTRATOR.md)
