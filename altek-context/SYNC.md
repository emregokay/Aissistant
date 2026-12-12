# SYNC — moving what projects learned back into the kit

Direction: **project → kit.** A project writes rules the kit lacks; a sync moves them up so the next project starts with them.
The other direction, kit → existing project, is [MAINTENANCE.md](MAINTENANCE.md) §Kit upgrades.

A sync is not optional bookkeeping: a lesson that stays in one repo is paid for again by the next one.

## When

| Trigger | Scope |
|---|---|
| A new project is about to be generated | Every project whose `lastHarvest` is older than its last context change |
| A project finished a design audit, a browser walk-through or a slice that taught something | That project |
| A new family or lane appears | The projects closest to it |
| 30 days passed on an active project | That project |

## Steps

1. **Find the delta.** `tool/harvest.sh` lists every registry project, with docs changed since its last harvest.
   `tool/harvest.sh <project>` shows the docs with no template counterpart and the docs that grew most.
2. **Read the sources.** The changed `ai-context/` docs, then the project's decision log and audit reports: rules say what, those say why. Skip `history/`-style slice logs except for lessons, and generated files (`reference/*`, API dumps).
3. **Write candidates**, in the format below, against the owning kit doc. Open that doc before claiming a gap.
4. **Tag each candidate** by scope, the widest that is true.
5. **Apply the porting gate.** A candidate that fails it stays in the project.
6. **Place it.** Normative home first, then the propagation chain ([META_RULES.md](META_RULES.md) §6). A doc at its length cap is split by responsibility, never squeezed.
7. **Record it.** `tool/selfcheck.sh` passes; [CHANGELOG.md](CHANGELOG.md) names what moved; `catalog/catalog.json` carries the new version; `catalog/registry.json` gets each project's new `lastHarvest` (date and HEAD sha).
8. **Report.** What moved, what stayed and why, conflicts a human must decide.

## Scope tags

| Tag | True when | Goes to |
|---|---|---|
| `core-fe` | Any React frontend, panel or public | `templates/frontend/core/` |
| `admin` | Any panel or back office, whichever kit it uses | `templates/frontend/profiles/admin/` |
| `ui` | Any public or customer-facing site | `templates/frontend/profiles/ui/` |
| `backend` | Any TypeScript backend | `templates/backend/` |
| `dotnet`, `mobile` | Any .NET package, any Flutter app | `templates/dotnet/`, `templates/mobile/` |
| `agent` | Any host-side script or pull agent: a probe, its output, how a job ended | `templates/agent/` |
| `lane:<slug>` | Only a product on that component kit | `catalog/lanes/<slug>/` |
| `vertical:<slug>` | One product family only | `catalog/families/<slug>/` |
| `look` | A visual direction that shipped | `catalog/looks.md` |
| `project-only` | Looks portable, is not; say why | stays |

A data-table trick found in an ERP is `admin`, unless only an ERP needs it. Prefer the widest tag that is true.

## Candidate format

```
### <ID> <short title>
- scope: admin
- kit home: profiles/admin/data-table-standard.md §Selection (exists, rule missing) | (exists, weaker: says X) | NEW doc <name>
- rule: <imperative, testable, concrete numbers, ready to paste, no project names>
- why: <the failure or observation behind it>
- evidence: <repo-relative path:line>
- priority: P1 prevents a real failure or a major UX gain | P2 clear improvement | P3 nice to have
```

## The porting gate

A candidate moves only when all of these hold.

| Gate | Question |
|---|---|
| Portable | Would the next project hit the same failure or want the same gain? |
| Observed | Is there a failure, a measurement or a shipped result behind it? An idea nobody tested goes to the family's open questions, or nowhere |
| Testable | Is it a statement with a named artifact and a number, not advice? |
| Anonymous | Free of customer, employee and personal data, hosts and secrets? |
| Consistent | Does it agree with the kit's HARD RULEs? If not, a human decides, and CHANGELOG records the reversal |

## What never moves

Project facts (folder names, endpoints, counts). Customer data, in any form, also in examples. Secrets, hosts, IPs. Slice-by-slice history. Generated files. Rules that exist only because a project has a known defect; the defect goes to that project's drift list. Anything under `fleet/`. A `knowledge/` note is evidence for a candidate, never a candidate: the Observed gate still asks for a failure, a measurement or a shipped result of ours.

## Conflicts between projects

Two projects often disagree: one panel forbids hover on new components while another relies on it, one ships an animated panel and another static. Do not average them.

- The disagreement is a **lane** or **look** difference: record each under its lane or look, and leave the template neutral.
- The disagreement is a real choice: put the decision in the interview as a question with a default.
- One is simply newer knowledge: the newer wins, and the older project gets a line in its next upgrade.

## Running it with agents

One read-only agent per repo group keeps the main context free. Give each the same brief: this file, the owning kit docs and the candidate format; no writes outside its report. The owner merges reports, since duplicate candidates arrive from several repos and only the merge sees them. Above about ten agents, state the cost first. A project adapted from a sibling is read as a delta against that sibling's report: its repeated rule is not a second observation unless its own failure or measurement stands behind it.

## Kick-off message

> Run `altek-context/SYNC.md`. Start with `tool/harvest.sh`, tell me the delta, read the sources, apply the porting gate, then
> place what passes, run `tool/selfcheck.sh` and report what moved and what stayed.
