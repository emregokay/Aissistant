# LLM calls

> Template note (delete on generation): generate this doc when `integrations.llm` is true.

This doc adds to [integrations/outbound-client.md](integrations/outbound-client.md); the provider's own doc holds its keys and limits.

A language model is a paid outbound call whose answer is confident and sometimes wrong. These rules let AI features ship with real calls while what the model may do stays narrow.

## The answer is untrusted input

- Request a strict `json_schema`. Clamp numbers to their range.
- Filter every id or code against the catalog before it reaches a row, an insight or a notification. A model returned concept words ("GOLD", "DOLLAR") as ticker codes.
- If the filtered set is empty, keep the deterministic value and write nothing from the model.
- An empty, refused or truncated answer is a failed call: read `finish_reason` and refusal, and guard the parse.
- Test: a stub answering with an unknown code writes no row carrying it.

## Spend

- Every call sits between `budget.canSpend()` and `budget.record(tokensIn, tokensOut)` on a per-day ledger row with a USD ceiling.
- A model with no row in the price table makes `canSpend` false: an unlisted model costed at the cheapest price overshoots the ceiling silently.
- Every item selected for a batch reaches a terminal mark in the same pass: processed, skipped by the model, or counted against `attempts ≤ 3`. An empty, refused or truncated answer counts an attempt. Items the model skipped were once re-selected every turn and burnt the budget in a loop.
- Test: a stub returning malformed JSON makes at most 3 paid calls per item.

## Authority and data

HARD RULE: the LLM folder imports no order, payment or state-changing service, and a fence test enforces it. Its output reaches a person only as a labelled insight or notification, and a change of mind is a visible diff.

Prompts and schemas live in one file and carry public content and catalog data only: no e-mail, balance, position or user id.

## Anti-patterns

- A completion call without the budget pair around it.
- Prompt text outside the one file.
- A model's code written to a row before the catalog filter.
- A retry loop over an item whose answer was empty.

See also: [integrations/outbound-client.md](integrations/outbound-client.md) · [integrations/README.md](integrations/README.md) · [development/fence-tests.md](development/fence-tests.md)
