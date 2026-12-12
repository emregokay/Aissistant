# Approval chain

> Template note (delete on generation): generate this doc when `backend.approvals` is true.

The chain needs org-unit data to resolve people.

One engine serves every flow: leave, expense, stock adjustment, grant. A module calls it and never rewrites it. Every integration mistake below shipped at least once.

## How a module calls it

| Step | Rule |
|---|---|
| Is there a flow? | Ask `isApprovalFlowPublished(key)`. Never infer "no flow" from the engine's error: the same code also means "a step resolved to nobody", which would let a request pass unapproved the day a unit head leaves |
| Start | `startApproval(ctx, input, tx)` runs INSIDE the business transaction, with its handle. The record then waits in `PENDING_APPROVAL` |
| Outcome | Arrives as `approval.decided`. Consume `instanceStatus` (`PENDING`, `APPROVED`, `REJECTED`), never `decision`: acting on `decision` finishes the record at the first signature |
| Payload | Fields are `subjectType` and `subjectId`. One consumer read `entityType` and silently dropped every decision, so a test compares both sides' source text |
| Handle | The consumer claims the event and runs the module's handler in ONE transaction |
| Repeating rejection | A business-rule rejection that would repeat on every redelivery closes the record to a final state with a reason; it does not throw |
| Withdraw | `cancelApproval(ctx, id, reason, tx)` closes the tasks |
| Owner | Chains start from the record's owner, not the person filling the form |
| Reading history | Participants read it; everyone else goes through the subject module's registered reader (404 otherwise) |
| Summaries | A module registers a subject summarizer: one call per subject type per page, it masks fields the reader lacks, and a failure leaves only that type's rows without a summary |

## Resolvers

Resolvers are data on each step.

| Resolver | Finds |
|---|---|
| Unit head, parent head | The org unit's manager |
| `ORG_UNIT_MANAGER_ABOVE { levelsUp }` | Counts managers, not units. An empty post is skipped; one person counts once; an exhausted tree leaves the step empty, never re-asking the root |
| Role | Holders of a role in reach |
| Named person | One user |

Resolution happens when the step is reached, not at submission.

## Step semantics

| Case | Behaviour |
|---|---|
| Strict step, nobody found (`skipWhenUnresolved: false`) | 422 `APPROVER_NOT_FOUND` |
| Optional step, nobody found | A `SKIP` action with reason `NO_APPROVER`, `APPROVER_UNAVAILABLE` |
| Person already signed earlier | Nobody signs twice: `SKIP` reason `ALREADY_APPROVED` |
| The requester lands on a step | They drop out: `SEPARATION_OF_DUTIES` |
| Entry condition false | `SKIP` reason `CONDITION_NOT_MET` |
| Assignee cannot take the task (no account, closed account, left the company) | Excluded; a stuck request is rerouted on demand |
| `NOTIFY` step | Asks nobody for a decision: action `NOTIFIED`, an info notification |

## Entry conditions

A small closed language. No expressions, no code in a row.

- 1 to 5 clauses, all must hold.
- Field types: decimal (`gte gt lte lt`, compared as integers of millionths), string (`eq in`), string list (`anyOf`).
- The subject declares its readable snapshot fields in a constant. An unreadable field rejects the submission: 422, nothing written.

## Versions

Versions freeze: a running request ends with the rules it started under. Publishing an upgrade creates a new version; rollback repoints the active version. One validator `checkFlowSteps` guards all three entry points: publish, seed, nightly check.

## Preview

`previewChain` uses the same planning code as the real run: a person sees who will sign before submitting, and an administrator sees where a flow would stick. An error names the missing link in one sentence (which unit, which reason) without personal names.

## On screen

- Show the step name and the person, never "2/3": `totalSteps` is the definition's count, not this request's.
- A request stuck on an empty step is visible to an administrator with its reason, and can be rerouted.
- The approval inbox shows the chain, the requester's place in it and a live summary of the subject.
- A notification that asked for a decision closes for every recipient when the decision is made ([infrastructure/notifications.md](infrastructure/notifications.md)).

## Anti-patterns

- A module with its own `approved_by` column and no engine.
- Acting on `decision`.
- Catching the engine's error to mean "no flow".
- A condition stored as a code string.
- Editing a published version.

See also: [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) · [backend/services.md](backend/services.md) ·
[development/fence-tests.md](development/fence-tests.md)
