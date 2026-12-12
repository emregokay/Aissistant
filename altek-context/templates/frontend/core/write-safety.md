# Write safety

Four promises on every write: one press is one write, no press is lost, a retry is the same write, and no refusal goes unseen. Enter twice on a slow page wrote a second row, link and invitation; 11 of 11 cases were red before the fix.

## One press, one write

HARD RULE: `isPending` is not a guard: it flips one render AFTER the press. Every user-triggered write runs through a synchronous single-flight wrapper.

```ts
const run = useSingleFlight(() => mutation.mutateAsync(values));
// a ref is set before the first await; a second run is dropped until the first settles
```

- Covers submit, confirm, Cmd/Ctrl+Enter, a self-submitting code field. A held key (`event.repeat`) is one press.
- A field that auto-submits on its last digit and the form submit in the same task are ONE run.
- A lint rule flags a `handleSubmit` or `mutate` call site outside the wrapper.
- Gate: a test fires two submits in one task and expects ONE request. Write it red first.

Double presses cost more than a duplicate row: a versioned PATCH answers a false "changed while you edited", two attempts hit a lockout counter, a spent one-time code shows a false failure, a typed delete sends a second DELETE whose 404 stands over a delete that worked.

## No press is lost

HARD RULE: a press that arrives while the data it needs is still loading waits for that data and fires when it lands; it is never silently dropped. A "Book now" pressed before the price answered did nothing, with no message, on the slow connection the page was built for.

```ts
const [held, setHeld] = useState(false);
const press = () => {
  if (!date) { setDateError(true); return; }   // what the person can fix now speaks now
  if (quoting) { setHeld(true); return; }      // the answer is on its way: the press holds
  if (blocked || !quote) return;               // the answer said no, and its sentence is on screen
  goToCheckout();
};
useEffect(() => {
  if (!held || quoting) return;
  setHeld(false);
  press();                                     // reads this render's answer
  // eslint-disable-next-line react-hooks/exhaustive-deps -- only the answer's arrival may fire it
}, [held, quoting]);
```

- The control shows it is working while the press holds (`loading={held}`). A held press is no pending write: no request has left, so `isPending` stays the one pending source of the write it starts ([standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md)).
- A second press while one holds changes nothing: one press, one write.
- A press fires on the answer it finds, so an answer that refuses or fails stops it where the person is looking (§No refusal unseen), and a person who changed a choice meanwhile gets the answer for that choice.
- Gate: a browser test holds the read open, presses, asserts nothing went out, releases it, and asserts one write. A second case answers with a failure and asserts the sentence.

## One idempotency key per intent

A retry-unsafe write carries an `Idempotency-Key` minted ONCE per user intent (`crypto.randomUUID()` when the intent begins: the dialog opens, the wizard review mounts) and kept for the life of the surface that expresses it.

| Case | Key |
|---|---|
| Retry after network failure or timeout, unchanged body | Same |
| Step-up replay | Same |
| Corrected resubmit after a refusal | Same: a refusal of any status stores nothing server-side |
| Intent completed | New |
| 422 payload mismatch | A client defect, never retried |
| Different body after an unknown outcome | New |

- The client refuses an operation marked idempotent in the OpenAPI document without a key, BEFORE the wire.
- `request()` never mints one: every retry would be a new request.
- A contract test pins the idempotent-operation list to OpenAPI: a new idempotent route without a row is red.
- A 409 in-flight answer is waited out once (`Retry-After`, capped at 5 s, abortable) with the same key. `Idempotency-Replayed: true` is a success.
- The client has exactly two single replays (step-up, in-flight wait) and no retry loop.

## No refusal unseen

Every refusal lands on a screen the person is looking at, with their typed words kept. Seven dialogs once swallowed a 400; a backend's plain-words `formErrors` reached no screen anywhere.

| Refusal | Lands on |
|---|---|
| Field error on a field the form DRAWS | That field. The binder takes the list of drawn fields |
| Key no control shows, plain-words `formErrors`, a control with no error slot (switch, segmented), 503 | A danger banner INSIDE the surface that issued the write; support code on 5xx only |
| Stale 409 | The surface's recovery ([standards/versioned-writes.md](standards/versioned-writes.md)); the list behind it re-reads |
| Step-up dismissed | Silence on every surface, never "… failed" |
| Failed read in a drawer | Its sentence AND a retry |

- A toast helper that is silent for validation errors must speak when its caller has no field to put them on.
- Dialogs stay mounted (`open` prop) so a refusal can show. `{x ? <Dialog open/> : null}` is a lint error.
- A silent form is a form the user believes saved.

Test per form and dialog, one case per refusal kind: field 400, unknown key 400, rule 422, stale 409, denied 403, down 503, session gone 401, step-up dismissed. Assert the sentence is visible and the text survives.

## A request that can be refused creates nothing

A request that can be refused (balance, overlap, no approver) creates NOTHING, keeps the form open and shows the reason. "Apply" that creates and submits is one atomic call, never a draft followed by a submit: a refusal otherwise leaves orphan drafts.

## Focus after removal

When a control removes itself (a row's menu after its row was deleted, the × on a chip, the confirm of a dialog whose opener went), focus goes to what the person last stood on; if that is gone, to what stood beside it; else the page `h1`. Never `<body>`. Nothing moves while an overlay is open, and a focus someone else claimed is left alone.

Implement it ONCE: one observer mounted in the shell. A real-browser flow asserts `document.activeElement !== document.body` after every delete.

## Anti-patterns

- `disabled={mutation.isPending}` as the double-submit protection.
- `if (isLoading) return;` at the top of a press handler; a control disabled only until its data lands, with nothing to say why.
- `crypto.randomUUID()` inside the request function.
- A toast for a refusal when a banner fits.
- A mock server that accepts what the real one refuses: when a fake and the server disagree, the fake is wrong.

See also: [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) · [standards/forms-and-validation.md](standards/forms-and-validation.md) · [standards/api-client.md](standards/api-client.md) · [standards/accessibility.md](standards/accessibility.md)
