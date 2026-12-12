# Tools

| Tool | Needs | Job |
|---|---|---|
| `selfcheck.sh` | bash 3.2, jq | The kit against its own rules. Before every kit commit |
| `harvest.sh` | bash 3.2, jq, git | What each project learned since its last harvest ([../SYNC.md](../SYNC.md)) |
| `assemble.py` | Python 3 | Answers file → generated tree. `--self-test` generates every template under 25 sets of answers |
| `validate-generated.py` | Python 3 | The mechanical checks of [../VALIDATION.md](../VALIDATION.md) over one generated package |
| `measure-contrast.py` | Python 3 | The `## Measured contrast` table, and with `--members` the brand values, from a tokens file |
| `lab/run-backend.sh` | Node 26, Docker, network | The backend core modules of a generated tree, compiled and run against real PostgreSQL and Redis ([lab/README.md](lab/README.md)) |
| `lab/run-frontend.sh` | Node 26, Playwright's Chromium, network | The `altek-ui` lane's example pages, compiled, built and clicked through ([lab/README.md](lab/README.md)) |

The Python tools are optional: an agent following [../ORCHESTRATOR.md](../ORCHESTRATOR.md) by hand reaches the same tree. They take no third-party package.

## `assemble.py`

```bash
python3 tool/assemble.py --answers answers.json --out ../my-repo
python3 tool/validate-generated.py ../my-repo --draft
```

It writes `ai-context/`, the stamp, `CLAUDE.md` and `AGENTS.md`, then lists the comments only the project can fill. It writes nothing while a token has no value or a fill or patch finds no target, and it refuses an existing `ai-context/` without `--force`: a generated tree is extended by hand, and `--force` replaces it. `--strict` exits 1 while a comment remains. Cursor rules are not emitted.

Answers file, one package at the root, or several under `packages` with shared `tokens`:

```json
{
  "date": "2026-11-04",
  "tokens": { "PROJECT_NAME": "Acme CRM", "ONE_LINE_DESCRIPTION": "…", "RESOURCE": "contact", "DOMAIN_A": "contacts", "DOMAIN_B": "listings", "PRIMARY_LOCALE": "tr-TR", "BRAND_COLOR": "#026F87", "UI_KIT_VERSION": "v3.39.0" },
  "router": "root CLAUDE.md text, or a path ending in .md",
  "packages": [
    {
      "dir": "acme-frontend",
      "template": "frontend",
      "profile": "admin",
      "family": "crm",
      "lane": "altek-ui",
      "look": "quiet-enterprise",
      "style": null,
      "keys": { "auth.enabled": true, "auth.transport": "dual", "frontend.rendering": "spa" },
      "tokens": {},
      "tokensCss": "tokens-v3.39.0.css",
      "hand": "hand/frontend",
      "fills": { "standards/design-language.md": { "where the seed comes from": "The customer's seed." } },
      "patches": [["standards/design-language.md", "old text", "new text"]],
      "routing": ["| Task | `path.md` |"],
      "glosses": { "domain/x.md": "gloss" },
      "addWhen": { "standards/i18n.md": "a second interface locale lands" },
      "agent": { "head": "…", "digest": ["a phrase of one Rules bullet"], "tail": "…" }
    }
  ]
}
```

| Field | What it does |
|---|---|
| `keys` | The condition-key set. An unset key is false. Set for you: `product.family`, `frontend.lane`, `frontend.look`, the profile key, `frontend.ui_kit` on `altek-ui`, and for a backend `backend.framework=nestjs`, `backend.arch_style`, `auth.session_model=jwt` |
| `tokens` | Values for `{{TOKEN}}`. Defaults come from [../PLACEHOLDERS.md](../PLACEHOLDERS.md); `RESOURCES`, `RESOURCE_UPPER`, `RESOURCE_CLASS`, `PROJECT_SLUG`, `ZOD_LOCALE` are derived |
| `style` | A pack of `design-styles/` where the lane has no design language. The pack's type pairing and token recipe stay yours to prune (`design-styles/_catalog.md` §Instantiation) |
| `tokensCss` | A tokens file, from the pinned tag: `git show <tag>:src/styles/tokens.css`. Fills the two tables of the lane's design language |
| `hand` | A folder of whole docs that win over the template, paths as generated. `PROJECT_MAP.md` and `MAINTENANCE_NOTES.md` belong here; in the second, `<!-- SKIPPED -->` takes the table of rows not generated |
| `fills` | Doc → a phrase of a GENERATOR or fill comment → the text that replaces the comment. Empty text deletes it |
| `patches` | `[doc, old, new]`, on the template's text with its tokens unresolved: what only this project says. A patch that stops matching stops the run |
| `addWhen` | Generated path → the "Add when" cell of the skipped-rows table |
| `agent` | `CLAUDE.md`: `digest` picks Rules bullets by a phrase; without it, the first 8 |

On `backend.framework=express` the docs without an Express twin come out in Nest terms, and the deltas of `architecture/express-mapping.md` stay yours to apply; a run says so.

Scope: templates are read for what a generation needs, never edited. What `--self-test` proves is structure: tokens, links, INDEX, conditions, caps. It compiles no code sample.
