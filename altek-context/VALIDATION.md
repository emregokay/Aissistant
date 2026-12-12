# VALIDATION — generation acceptance checklist

The generating agent runs this pass AFTER writing all output files and BEFORE declaring
the generation done. Report the results to the user as a pass/fail table. A single
failure means the generation is not done.

## Checks

`tool/validate-generated.py <package> [--root <repo root>]` runs these, except 13 and the parts of 8, 9 and 15 that need a reader; `--draft` lets generator comments stand.

1. **No leftover tokens** — `grep -rnE '\{\{[A-Z0-9_]+\}\}' <generated paths>` → 0 hits
   (the token grammar only — JSX `{{ ... }}` expressions in code blocks are fine).
   Same for `grep -rn '<!-- IF:'` and `grep -rn '<!-- /IF'`.
1b. **No generation residue** — no `> Template note`, no `delete on generation`, no `<!-- GENERATOR`, no `<!-- fill`, no `<!-- SKIPPED`.
1c. **No condition key in a doc the project reads** — a key of [DISCOVERY.md](DISCOVERY.md) in a code span, outside `MAINTENANCE_NOTES.md` and `domain/`. Backend and frontend fail on it; the other templates warn while their older docs still name keys.
1d. **No instruction to the generator** — no "during discovery", "discovery regenerates", "the generated doc" in a doc the project reads: it talks to whoever generated the tree, and the reader is someone else.
2. **INDEX ↔ files, both directions** — every INDEX entry resolves to an existing
   file; every generated file appears in INDEX. No orphans either way.
3. **INDEX numbering** — sequential 1..N, no gaps, no duplicates; groups follow
   MANIFEST order; all five INDEX contract sections present (META_RULES §5).
4. **Condition consistency** — conditional docs exist ⇔ their condition key is true.
   No `queues/*.md` when `modules.queues=false`; no missing `security/rbac.md` when
   `auth.rbac=true`.
5. **Routing table resolves** — every path in the INDEX task-routing table exists; every
   relative markdown link in every generated doc resolves from the file that contains it
   (template links are rewritten file-relative during assembly — ORCHESTRATOR §Assembly).
6. **Digest integrity** — `AGENTS.md` is its mirror line plus `CLAUDE.md` byte for byte; every digest
   rule appears in the INDEX Rules summary.
7. **Leak scan** — `grep -rniE 'footmex|valtek|fdl|altek-context' <generated paths>`
   → 0 hits (the generated repo must stand alone; only the INDEX version footer names
   the kit, in the exact footer format, and `context.stamp.json` by its `kit` field).
8. **Single language** — generated docs are one language throughout (English unless the
   user chose otherwise); i18n mode in docs matches the interview answer.
9. **Style/architecture docs are concrete** — frontend: `standards/design-language.md`
   exists with real token values (no "TBD") and a `## Measured contrast` table covering the rows of
   `templates/frontend/design-styles/_catalog.md` §Instantiation step 7; backend: `architecture/architecture.md`
   records the chosen architecture style. High-a11y-risk styles carry over their
   "A11y & performance warnings" section unabridged. dotnet:
   `architecture/architecture.md` records the solution style and TFM; lowlevel:
   `standards/language-editions.md` records the pinned dialects and the safety
   standard; unity: `PROJECT_MAP.md` records version, render pipeline and platforms; mobile:
    `standards/design-language.md` carries concrete `AppStyle` values and `PROJECT_MAP.md` records
    the Flutter version, profile, state management and platforms; agent: `PROJECT_MAP.md` records
    the runner model, the contract's source and the tool floors.
10. **Length caps** — spot-check the 3 longest generated docs against META_RULES §2.
11. **Version footer** — INDEX footer carries the kit version and generation date.
12. **Maintenance notes** — backend, frontend and agent: `MAINTENANCE_NOTES.md` exists, and every
    MANIFEST row skipped by a false condition or by decision appears in its "Template docs not
    generated" table with a reason and an add-when. Agent: its `§Out of scope` is intact, and no doc
    claims a run on a real host that its `§Proven` does not record.
13. **English names** — every file, folder, route, field, key and identifier the generated docs
    prescribe or show is English (META_RULES §1); localized public URLs appear only where the
    route map is described or used, never as folder or route-file names.
14. **Stamp** — `ai-context/context.stamp.json` parses, and its kit version equals the INDEX footer.
15. **Overlays** — a family or lane in the stamp means its overlay docs whose `Condition` holds exist under `domain/` and `standards/kit-`, are in INDEX under their
    groups, and `domain/product-family.md` has no template note and no `## When to pick this family`. `frontend.lane=altek-ui` on a
    non-Turkish product is a failure unless the owner's decision is recorded in `MAINTENANCE_NOTES.md`.

## Kit self-checks (when editing the kit itself)

Run [tool/selfcheck.sh](tool/selfcheck.sh) from the kit root (`tool/selfcheck.sh`, or
`tool/selfcheck.sh mobile` for one template, `-q` for failures only). It exits 1 on any
FAIL; WARN lines are advisory. GitLab CI runs it on every push (`.gitlab-ci.yml`). It checks:

- Root files cross-link correctly (no dead links; links inside code are ignored).
- `grep -rhoE '\{\{[A-Z0-9_]+\}\}' templates/ catalog/ | sort -u` — every token has a
  PLACEHOLDERS.md row.
- `grep -rhoE '<!-- IF:[^ >]+' templates/ catalog/ | sort -u` — every condition key is in the
  DISCOVERY.md vocabulary (root, `lowlevel.*`, `dotnet.*`, `unity.*`, `mobile.*`, `agent.*`; `a.b.<x>`
  families count as documented).
- English only under `templates/` and `catalog/`:
  `grep -rnE '\b(ve|için|yasak|zorunlu|kural|değil|olarak|ile)\b' templates/ catalog/` → 0 hits
  (case-sensitive on purpose: `grep -vE` in shell snippets is not Turkish)
  (localization docs may show Turkish LETTERS as culture examples, never these words);
  no private names (`footmex|footlab|valtek|fdl`, plus `tool/private-names.local` when present) and the kit name only in the INDEX footer.
- `{{PROJECT_NAME}}` never touches `-`, `/`, `_`, `@`, or a `.` inside a name: a display name with a space breaks
  a command, path, process or host name, which takes `{{PROJECT_SLUG}}` ([PLACEHOLDERS.md](PLACEHOLDERS.md)).
- Every template directory has a `MANIFEST.md`; every MANIFEST "Template source" path
  exists (template-only catalog rows and glob rows are handled); every INDEX link has a
  MANIFEST row and every MANIFEST row appears in the template INDEX; INDEX numbering is
  1..N without gaps; the version footer is present.
- Every template doc has a MANIFEST row or is named as template-only in MANIFEST Notes (warn).
- A note to the generating agent has the one form: a blockquote opening `Generate this doc`, `Generate when`, `Emitted as`, `Emitted only`, `Instantiated as` or `Conditional doc` fails.
- Length caps per META_RULES §2 on every file (standard 200, examples 320, style specs 130,
  INDEX 200, PROJECT_MAP 180).
- `<!-- IF:` / `<!-- /IF` markers balanced per file (a marker that is not alone on its line
  is a warning).
- Every link in an emitted doc is written relative to the generated `ai-context/` root and
  resolves to a MANIFEST generated path; kit-only files (`README.md`, `MANIFEST.md`,
  `design-styles/_catalog.md`) resolve on disk.
- A `HARD RULE:` line that appears in two files of one template (single normative home; warn).
- Catalog: every family has the skeleton headings and a status; every overlay row's source exists and its generated path has the right
  prefix; overlay links resolve to a template's generated path or the overlay's own; `catalog.json` and `registry.json` parse, agree with the
  folders and with each other, and `kitVersion` equals the CHANGELOG top entry and the README.
- Kit-side folders ([META_RULES.md](META_RULES.md) §7): `fleet/` and `knowledge/` each have a README and an `export-ignore` line in
  `.gitattributes`; no file under `templates/`, `catalog/` or `tool/` names either folder (the self-check aside); every knowledge note has the dated header, the
  seven sections in order and at most 300 lines (a brief: its seven sections, at most 260), and is linked from `knowledge/README.md`; no
  note names a host or a private name; no address written under `fleet/` appears under `knowledge/`, `templates/` or `catalog/`; nothing
  under `fleet/` has the shape of a secret.

`tool/assemble.py --self-test` goes further and needs Python 3: it generates every template under 25 sets of answers, into a temporary folder, and runs the checks above in draft mode. CI runs it too. It proves structure, not the rules: no scenario compiles a code sample.
