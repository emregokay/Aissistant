# The scenario matrix

Every page type in every state, with the proof named per cell. Keep ONE table in this doc, filled per project. A fake once refused words the real server did not know, so every test of a rule was green on a rule the server lacked.

HARD RULE: each cell names its proof (a bench key, a switch, a spec, a flow) or "—" with the reason nothing has to prove it. A cell with no proof is a job. Add a row or column in the SAME task as a new page type or state.

A switch is the sample-data mode's role and scenario pickers ([development/sample-data-mode.md](development/sample-data-mode.md)), or the bench's URL switches for a scripted run.

## Columns

Hub · List · Record · Editor or drawer · Settings · Wizard · Report · Result · Board.

## Rows

| Group | States |
|---|---|
| Read | First use · no results · failed read and retry · slow · held · chunk on the way or lost |
| Write, per surface | Failed 503 (text kept) · stale 409 · field 400 · 400 on a key the form does not draw · rule 422 · refused 403 · session gone 401 · step-up dismissed · second press |
| Who | Missing key (control absent) · module off (route answers not-found, no nav row, no request) · lowest role that reaches it |
| Content | Very long words · very long list (100 rows and the pager) · one row · no cut words, raw ids or second primary · a colour off the pack · a date in another zone · RTL if a locale needs it |
| Device | Phone 375 · keyboard alone · reduced motion · both themes |

## Against the real API

Whatever a person relies on goes through the REAL API once: flows by clicks and keys, never `fetch`. Rows are prefixed per run and removed in reverse order. No totals asserted. When a fake and the server disagree, the fake is wrong.

## Not proved, and why

End the doc with what the matrix does not cover: other browsers, a real phone, a screen reader, a real authenticator. Honesty here is the point: a reader must know what green did not look at.

## Findings

A finding from proving a cell is first written as a red test, then fixed. One sweep listed 17 findings; 16 of 17 refusal tests were red the day they were written.

See also: [development/sample-data-mode.md](development/sample-data-mode.md) · [development/state-scan.md](development/state-scan.md) · [development/contract-tests.md](development/contract-tests.md) · [standards/page-types.md](standards/page-types.md)
