# META_RULES — authoring contract for context documents

These rules govern every file under `templates/` and every generated `ai-context/`
document. The generating agent AND anyone editing templates must follow them.

## 1. Language

- Kit content and all generated context documents: **English** — every template,
  including `unity-game` (English since kit v3.0.0). A generated repo may use another
  language only when the user explicitly asks; then every doc in that repo uses it.
- The generating agent converses with the user in the **user's language**; the written
  artifacts stay English unless the user explicitly requests otherwise.
- One language per generated repo — never mixed.
- **Names in code are English, always (HARD).** Every name a doc prescribes or shows — files,
  folders, route segments and router paths, API paths, JSON fields, query params, DB tables,
  columns and enum values, env vars, storage/cache/queue/event/permission keys, test ids,
  identifiers — is English ASCII, whatever the doc language or the product locale. Only
  user-facing copy and content (UI strings, CMS and seed content, e-mail templates, message
  catalogs) is localized. A public URL that must be localized (a brief's SEO slugs) is mapped
  onto an English route by one route map, never by localized folder or route names. A legal
  acronym that names a statute or a register (`gdpr`, `kvkk`, `iys`) stands as a proper noun, in
  ASCII. Each template's naming doc states the concrete form.

## 2. Length caps (HARD)

| Document kind | Target | Absolute cap |
|---|---|---|
| Standard doc | 40–150 lines | 200 |
| INDEX.md (a template INDEX carries every profile's rows; generation prunes them) | ≤150 | 200 |
| PROJECT_MAP.md | ≤150 | 180 |
| Example / reference implementation | ≤250 | 320 |
| Design-style / architecture-style spec | ≤100 | 130 |

An instantiated style spec (the generated `standards/design-language.md`, which gains a
`## Measured contrast` table at instantiation) is a standard doc: cap 200.

If a doc outgrows its cap, split by single responsibility — never by arbitrary halves. A domain brief
or a family doc is a standard doc, and long lines do not beat a cap.

A live doc holds the current rule and state, never a dated "as built" narration or a measurement walk: dated narration made live docs
contradict each other. A slice's record goes to `history/<slice>.md`, outside the reading order and exempt from the caps.

## 3. Style and tone

- Imperative mood. Rules are testable statements with a named artifact, not advice.
- Prefer tables over prose for catalogs, tiers, decision matrices.
- Enforceable rules that must never be violated are prefixed **`HARD RULE:`** on their
  own line — greppable.
- Concrete numbers, never vague qualifiers ("200ms delay guard", not "a short delay").
- Internal links in templates are written relative to the generated `ai-context/` root; the
  generator rewrites them file-relative at emission (ORCHESTRATOR §Assembly).
- A note to the generating agent has one form, `> Template note (delete on generation): …`, and holds nothing the generated doc needs: a sentence that is a rule stays outside it.
  What only the project can say is a `<!-- GENERATOR: … -->` comment.
- Anti-pattern / Forbidden sections close most docs: name the exact violation, ideally
  greppable (`useState<saving>`, `dark:`, `new PrismaClient`).
- Code examples: in the template's language (TypeScript, C#, C, C++, Dart, Bash), compile-plausible
  for the pinned standard/TFM, import or include paths consistent with PROJECT_MAP.
  Snippets show contracts; full implementations live in `examples/`. A doc that serves
  both C and C++ wraps language-specific snippets in `<!-- IF:lowlevel.language=… -->`.

## 4. Single normative home

- One topic = one file. A rule has exactly ONE normative home; every other mention is a
  link, never a restatement. Duplicated blocks (e.g. a reduced-motion CSS block in two
  files) are defects.
- Catalog docs (model catalog, job catalog, integration list) mirror the code. Counts
  are counted from source, never guessed. Defaults (TTL, rate limit, cron) are read
  from code, never invented.
- Profile overlays (`profiles/<p>/…`) only ADD rules for their profile and link to the
  core owner for everything else; a profile doc never restates a core rule.
- Version facts (tool, package, standard editions) carry the version and its date; an
  unverified fact is written `(unverified)` rather than guessed.

## 5. INDEX contract (every generated INDEX)

All five sections mandatory:

1. **Numbered reading order** — sequential 1..N, no gaps; grouped under short headings;
   entries are markdown links + one-line gloss. `PROJECT_MAP.md` is first and
   `MAINTENANCE_NOTES.md` second where the template has one (backend, frontend, agent). A long list is a
   catalogue: the first task reads the first rows, later tasks read what the routing table names.
2. **Rules summary** — 5–10 bullets, the most-violated rules only.
3. **Task routing table** ("read-what-when") — task type → file **paths** (never
   numbers; renumber-safe). Minimum rows: first task in repo, add endpoint/page, new
   resource/feature, auth/permission change, style/theme change, new job/channel.
4. **Version footer** — `Generated with altek-context v{{KIT_VERSION}} on {{GENERATED_DATE}}`; a tree adapted from a sibling says `Adapted from <sibling>`, never "Generated" ([ORCHESTRATOR.md](ORCHESTRATOR.md) §Assembly).
5. When a conditional doc is pruned, renumber immediately — no gaps, no placeholder rows.

## 6. Rule propagation protocol

Adding or changing a rule touches, in order:

1. The normative standard/layer doc.
2. `development/ai-rules.md` — the "check on every feature" line.
3. `development/feature-checklist.md` — the checkbox.
4. INDEX Rules summary — only if it belongs in the top 5–10.
5. `CLAUDE.md` / `AGENTS.md` digest — only if in the top 5–10 (digest is defined as a
   subset of the INDEX Rules summary; never diverges from it).

## 7. Secrets and private names

- Never write `.env` values or secrets into context docs — only variable **names** and
  meanings. Example code uses `process.env.X`, never literal keys.
- No organization- or project-private names in templates (previous leaks: Footmex,
  FDL, valtek-cw). Generated repos must not reference `altek-context` either, except the INDEX footer
  and `context.stamp.json`.
- `catalog/` may name our own things, because it is ours and kit-side: repo slugs in `registry.json` and `catalog.json`, `@altek/ui` in
  lane docs. It never names a customer, a person or a host: "a pharma customer", never a name. `tool/private-names.local`, gitignored, lists
  the names the self-check must not find.
- Two root folders are kit-side and never a generation source: no template, catalog doc or MANIFEST links into them, `tool/assemble.py`
  reads neither, and `.gitattributes` keeps both out of a `git archive` of the kit.
  - `knowledge/` holds sourced research, in English and as anonymous as `catalog/`. A note is evidence, never a rule: a rule reaches a
    template only through [SYNC.md](SYNC.md) and its porting gate. Its contract and its own caps: [knowledge/README.md](knowledge/README.md).
  - `fleet/` records our own hosts, in Turkish: [fleet/README.md](fleet/README.md). It is the one place that names a host, an address or an
    account, and the one exception to "never a host" above. It holds no secret and no `.env` value, and §1 and §2 do not apply to it.
  - No address or host name written under `fleet/` appears anywhere else in the kit.

## 8. Monorepo

- Per-package `ai-context/` + per-package `CLAUDE.md`/`AGENTS.md`, plus a root router
  `CLAUDE.md` (folder → INDEX table + same-turn maintenance rule). A single merged
  INDEX across packages is NOT used. A polyglot repo adds one root `ai-context/contracts.md`
  ([ORCHESTRATOR.md](ORCHESTRATOR.md) §Fullstack), never a root INDEX.

## 9. MANIFEST format (per mutable template)

Every template directory (`backend`, `frontend`, `unity-game`, `dotnet`, `lowlevel`, `mobile`, `agent`)
carries a `MANIFEST.md` — the single source of file mapping and conditionality. Row format:

```markdown
| Generated path | Template source | Profile | Condition |
|---|---|---|---|
| standards/pagination.md | standards/pagination.md | — | always |
| jobs/scheduler.md | jobs/scheduler.md | — | modules.jobs |
| standards/data-table-standard.md | profiles/admin/data-table-standard.md | admin | always |
```

- Rows are listed in generated INDEX reading order; group-heading rows separate sections.
- `Condition` uses the condition-key vocabulary defined in [DISCOVERY.md](DISCOVERY.md);
  `always` means unconditional. Conditions are never restated in ORCHESTRATOR or
  DISCOVERY — those files reference the manifest.
- Conditional docs with no matching condition are skipped entirely — never emitted as
  empty placeholders.
- Overlay manifests under `catalog/` use `| Generated path | Source | Package | Condition |`: a family writes under `domain/`, a
  lane under `standards/kit-`, so an overlay never collides with a template doc. Two exceptions, both a lane's: it may instantiate `standards/design-language.md` in place of a style pack, and it may replace a template's `examples/` doc (cap 320) whose generic code would not compile on the kit.
  An overlay MANIFEST may add `## INDEX glosses` (`` - `path`: gloss ``) and `## Routing rows` (`| Task | Read first | Package |`).

## 10. Catalog

- A rule true for any panel goes to the template, not a family; a rule true for one component kit goes to its lane.
- `FAMILY.md` follows the fixed skeleton of [catalog/README.md](catalog/README.md), and a `planned` family says so in its template note.
  A regulatory or market claim from a secondary source is marked `(unverified)`.
- What a project learned reaches the kit through [SYNC.md](SYNC.md), with its porting gate.
