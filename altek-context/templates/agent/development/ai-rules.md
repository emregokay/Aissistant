# AI rules — agent contract

The per-task contract an agent follows in {{PROJECT_NAME}}: add a probe, fix a reading, change the client. Each rule lives in the doc it links; the definition of done is [development/feature-checklist.md](development/feature-checklist.md).

Why the bar is high: this code runs on every host at once, and a host is a live product.

## Before writing

| Read | When |
|---|---|
| [INDEX.md](INDEX.md) → [PROJECT_MAP.md](PROJECT_MAP.md) | Always: the routing row, what exists |
| [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) | Always: what has run on a host, what is out of scope |
| [standards/script-standard.md](standards/script-standard.md), [standards/output-contract.md](standards/output-contract.md) | Any probe |
| [standards/probe-traps.md](standards/probe-traps.md), [standards/shell-traps.md](standards/shell-traps.md) | Any new reading: the tool you are about to call may already be in there |
<!-- IF:agent.gateway -->
| [protocol/poll-loop.md](protocol/poll-loop.md) and `contracts/` | The client |
<!-- /IF -->
<!-- IF:agent.systemd -->
| [architecture/exit-truth.md](architecture/exit-truth.md) | Anything about how a job ended |
<!-- /IF -->

## Stop and ask

These are not yours to decide, even if a task seems to imply them. Say what is missing and stop.

- A write on a host: a flag, a signature, a catalog entry with `writes: true`, a kind other than `probe`.
- Connecting to any real host, copying to one, or running anything on one.
- A real host name, address or customer entering the repository, or a list of them.
- A new key in the trust set.
- A new tree outside [architecture/repository-layout.md](architecture/repository-layout.md).
- A package manager, or a new tool on a host's required list.

No Go, and no other language on a host, unless the owner says so: [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Out of scope.

## Check on every change

- The host measures, it never decides: no verdict word in the output ([architecture/pull-model.md](architecture/pull-model.md)).
- `NA` or `unknown` with a reason, never `0`, unless zero was measured and a comment says so ([standards/output-contract.md](standards/output-contract.md)).
- `result=begin`, `result=end`, exit 0; truncated means unknown.
- A `timeout` on every external call; a timeout is never success ([standards/script-standard.md](standards/script-standard.md)).
- No write, no temp file, no privilege, in code or in a comment ([development/safety-scanner.md](development/safety-scanner.md)).
- No `argv`, no environment, no log line, no file content ([security/masking.md](security/masking.md)).
- Every free-text value through `san`, in every branch of a parser ([standards/shell-traps.md](standards/shell-traps.md)).
- A rejected argument measures nothing; a leading `-` is rejected; `--` before a value ([standards/parameters.md](standards/parameters.md)).
- A probe is one self-contained file: helpers repeat, and a measurement does not.
- Fallbacks captured first and filled only when empty, never `|| printf` on a tool that prints.
<!-- IF:agent.systemd -->
- The exit file decides, and a marker is a claim ([architecture/exit-truth.md](architecture/exit-truth.md)).
<!-- /IF -->
<!-- IF:agent.manifest -->
- The signature covers the exact bytes; a changed script needs a new manifest version ([catalog/manifest-signing.md](catalog/manifest-signing.md)).
<!-- /IF -->
<!-- IF:agent.gateway -->
- The schema files are the contract, not your memory of them ([protocol/poll-loop.md](protocol/poll-loop.md)).
<!-- /IF -->

## Writing a probe

1. Start from [examples/probe-skeleton.md](examples/probe-skeleton.md). Copy it, keep its head, rename, and replace its sections.
2. For each reading, ask: what does this tool print when it fails? When it has nothing? When this user may not look? Each answer is a different output.
3. Write the stubs first, with the failing answers, from [examples/probe-test-harness.md](examples/probe-test-harness.md).
4. Run the suite: `python -m pytest -q tests`. Run `shellcheck` on the file.
5. Add the catalog entry and any metric row.
6. Update [PROJECT_MAP.md](PROJECT_MAP.md) in the same change.

## Proof

"Tested" names what was run. A run in a container says "in a container"; stubs say "with stubs". No claim of working on a host without a host having run it, and that run belongs in [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Proven. Read a probe's first real output line by line: the sham world holds only what you already expected.

## Keeping the rulebook true

A code change that alters a rule changes the rule's doc in the same task, then [development/ai-rules.md](development/ai-rules.md), [development/feature-checklist.md](development/feature-checklist.md), and INDEX and `CLAUDE.md` if it belongs in the top ten. A trap found on a host goes into [standards/probe-traps.md](standards/probe-traps.md) with what the host showed, plus a regression test.

## Anti-patterns

- "It is only read-only" as a reason to skip the checks. Read-only is what the checks prove.
- Reporting a green suite as "works".
- Fixing a false reading in the reader instead of the probe.
- Copying a measurement between probes to save a round.
