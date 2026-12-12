# Platform link — how altekcs-platform reads the kit

Status: **contract only**. Nothing in the platform reads this yet; this file fixes what the kit promises, so that module can be
written later without changing the kit. Kit-side, never emitted.

## What the platform will do with it

The platform already keeps the estate's registry: servers, projects, environments; a read-only GitLab integration is planned. A later
module adds the context view on top of it:

| Question | Answer comes from |
|---|---|
| Which kit version is each project on? | Each repo's `ai-context/context.stamp.json`, read through GitLab |
| How far behind is it? | Stamp `kitVersion` against `catalog.json` `kitVersion`; changelog entries in between |
| What kind of product is it, on which kit, with which look? | The stamp, falling back on `registry.json` for unstamped repos |
| Which projects have learned something the kit lacks? | `lastHarvest.sha` against the repo's newest commit touching `ai-context/` |
| Which UI kit version does each panel run? | The stamp's `uiKit` against the kit repo's newest tag |
| Starting a project of kind X: what do we use? | `catalog.json`: the family's defaults, the lane, the suggested looks, the reference repos |

## Rules

- **Read-only.** The platform reads the kit repo and the stamps. It never writes to them. Registry and harvest updates remain kit commits made by a person or a session.
- **Files, not an API.** The kit stays a folder of Markdown and JSON that works with no platform running. An agent generating a new repo needs nothing from the platform.
- **Tolerates unstamped repos.** Most repos predate the stamp. Their row shows `unstamped`, with the version from the INDEX footer when one exists. The stamp arrives with each repo's next regeneration or kit upgrade.
- **Project keys match.** `registry.json` `key` is the same value as the platform's `projects.key`, when that project has a row. The registry's `number` follows the estate's two-digit project number.
- **`schemaVersion` guards reads.** A reader meets a higher version than it knows: it shows the row as "kit schema newer than this panel", and does not guess.

## Files

### `catalog/catalog.json`

```json
{
  "schemaVersion": 1,
  "kitVersion": "3.3.0",
  "templates": [{ "slug": "frontend", "profiles": ["admin", "ui"], "path": "templates/frontend" }],
  "families": [{ "slug": "crm", "title": "CRM", "status": "planned", "path": "catalog/families/crm",
                 "engines": ["matching", "quote"], "surfaces": ["admin", "ui", "backend"],
                 "lanes": ["altek-ui"], "looks": ["quiet-enterprise"], "referenceRepos": ["altek-erp"] }],
  "lanes": [{ "slug": "altek-ui", "package": "@altek/ui", "path": "catalog/lanes/altek-ui", "repo": "altek-ui", "latestReadVersion": "v3.37.0", "locale": "tr" }],
  "looks": [{ "slug": "quiet-enterprise", "basePack": "enterprise-clean", "theme": "both" }]
}
```

### `catalog/registry.json`

```json
{
  "schemaVersion": 1,
  "workspaceRoot": "..",
  "projects": [{
    "key": "altek-erp", "number": "12", "family": "erp", "status": "in-build",
    "packages": [{ "path": "altek-erp/altek-erp-frontend", "template": "frontend", "profile": "admin",
                   "lane": "altek-ui", "uiKit": "v3.36.1", "look": "quiet-enterprise", "stack": "React 19, Vite" }],
    "lastHarvest": { "date": "2026-11-04", "sha": "c6f92e07" }
  }]
}
```

### `ai-context/context.stamp.json`, in every generated repo

```json
{
  "schemaVersion": 1,
  "kit": "altek-context",
  "kitVersion": "3.3.0",
  "generatedAt": "2026-11-04",
  "upgradedAt": null,
  "adaptedFrom": null,
  "template": "frontend",
  "profile": "admin",
  "family": "crm",
  "lane": "altek-ui",
  "uiKit": "v3.36.1",
  "style": "enterprise-clean",
  "look": "quiet-enterprise",
  "docLanguage": "en",
  "conditions": { "auth.enabled": true, "modules.realtime": "sse" }
}
```

Written at generation, updated at each kit upgrade, one per `ai-context/` tree. Secrets and hosts are never in it. It is the one file
in a generated repo, beside the INDEX footer, that may name the kit.

## Screens the module will need

Listed so the platform's plan can pick them up, not as a commitment: a **Context** area as a Hub with an attention queue of repos behind
on the kit and repos with unharvested changes; a List of projects with kit version, family, lane and UI kit version; a project Record with its stamp and the changelog
distance; and a read-only catalog browser. A "new project" Wizard that fills the kick-off message from a family belongs to a later step: it
produces text for an agent, and it changes no repo.

## Not now

No webhook, no write path, no scheduled sync, no generation from the panel. Those are decided when the read view has been used.
