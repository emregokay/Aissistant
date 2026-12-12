# Forms and validation

React Hook Form + Zod is the form stack for fields known at build time. One schema per form, co-located at
`features/<domain>/forms/*.schema.ts`, bound with `zodResolver`. The schema module
exports the Zod object plus its `z.infer` type — hand-written form types are dead code.

HARD RULE: form state lives in RHF only. `useState` for field values, dirty flags, or
a `saving` boolean is forbidden.

## Core contract

| Concern | Rule |
|---|---|
| Schema home | `features/<domain>/forms/<name>.schema.ts` — exports `schema` + inferred type |
| Submit pending | `mutation.isPending` is the ONLY pending source — never `formState.isSubmitting` (the mutation lives outside RHF); see [mutation-and-state-contract.md](standards/mutation-and-state-contract.md) |
| Submit button | `<Button type="submit" loading={mutation.isPending}>` — fixed label, no text swap |
| Double submit | `isPending` flips one render too late: every write runs through the synchronous single-flight wrapper ([standards/write-safety.md](standards/write-safety.md)) |
| Server errors | `setError` only on fields the form DRAWS; anything else goes to a banner inside the surface ([standards/write-safety.md](standards/write-safety.md)). The client schema mirrors the server's: it never adds or relaxes a rule, and field paths equal the wire's |
| Messages | One global error map in the product language. Under a strict CSP call `z.config({ jitless: true })` in ONE module imported first by `main.tsx`, by any module that parses at load, and by the test setup: Zod 4's `Function("")` probe is refused on every screen otherwise |
| Field behaviour | Money, phone, dates, pickers, uploads: [standards/field-behaviours.md](standards/field-behaviours.md) |
| Defaults & reset | `defaultValues` set when the surface opens (Drawer `resetKey` remount guarantees fresh state); on success the surface closes immediately (close-then-sync) |
| Field markup | every input renders through the field wrapper (label + hint + error, `<label htmlFor>` wired); raw `<input>` in feature code forbidden — see [component-system.md](standards/component-system.md) |
| Mobile | input font-size ≥ 16px (iOS zoom) — [responsive-and-mobile.md](standards/responsive-and-mobile.md) |

Server error mapping — the one shape every form uses:

```tsx
onError: (err) => {
  if (isApiError(err) && err.code === "VALIDATION_ERROR") {   // details: { formErrors: string[], fieldErrors: Record<string, string[]> }
    const { fieldErrors = {} } = err.details as { fieldErrors?: Record<string, string[]> };
    for (const [field, messages] of Object.entries(fieldErrors)) form.setError(field as FieldPath<FormValues>, { type: "server", message: messages[0] });
    return; // field errors render inline — no toast on top
  }
  if (isApiError(err) && err.code === "DUPLICATE_KEY") {      // details: { fields: string[] }, may be empty
    const { fields = [] } = err.details as { fields?: string[] };
    for (const field of fields) form.setError(field as FieldPath<FormValues>, { type: "server", message: userMessage(err) });
    if (fields.length > 0) return;
  }
  toast.error("Could not save {{RESOURCE}}");
};
```

For the recurring form-in-overlay case, prefer a `ResourceDialog`-style factory
(schema + `mutationFn` + fields slot; `busy` close-lock and reset wired once).

## Browser autofill / suggestion policy

Semantic tokens wherever the user types their OWN credentials or details; silence on data about other people and records:

| Surface | Attributes |
|---|---|
| Auth (login, signup, 2FA, reauth, password/email change) | semantic `autoComplete` REQUIRED: `username`, `current-password`, `new-password`, `one-time-code`, `email`. The password manager is a helper here — never blocked |
| The user's OWN details on any form (contact/lead, checkout, shipping, own profile) | semantic `autoComplete` REQUIRED per field: `given-name`, `family-name`, `email`, `tel` or `tel-country-code` + `tel-national`, `country`, `postal-code`, `street-address`, `organization` — WCAG 2.2 SC 1.3.5 (AA) |
| Data about other people or records (CRUD forms, filters, search, slug, URL, numbers) | `autoComplete="off"` + `spellCheck={false}`; free-text search/filter adds `autoCorrect="off"` + `autoCapitalize="none"` (iOS keyboard) |

- Identity-sounding field names (`name`, `email`, `phone`) on record-editing forms trigger
  autofill heuristics — disable at field level AND `<form autoComplete="off">`. Never on a form
  where the user types their own details: there autofill is the fastest path and an
  accessibility requirement.
- Password-manager icons unwanted on record/data fields: `data-1p-ignore` +
  `data-lpignore="true"` — never on auth or own-details fields (managers fill identities and
  addresses too).
- `type` matches the purpose: `type="email"`, `type="tel"` — never `type="number"` for a phone.
- Technical values (slug, URL, ID, JSON, regex, cron) always `spellCheck={false}` —
  red squiggles read as "this is wrong".
- Combobox/search inputs: `autoComplete="off"` + `spellCheck={false}` so the browser
  datalist never covers the project dropdown. The project's own "recent searches" UI
  is ours and always allowed.
- Never hack autofill away with `readOnly`-until-focus tricks — they break keyboard
  and screen-reader users. Solve with semantic attributes.

## Multi-step wizard

- One Zod schema PER STEP in `features/<domain>/forms/`; the final payload type is the
  merged intersection. Never one mega-schema validated partially.
- Step state is a `Stepper` state machine: `{ step, maxVisitedStep, values }` in a
  reducer; optional URL sync `?step=2` for deep-linkable steps.
- Back always preserves values: steps write into one shared values object (parent
  store or persistent RHF instance) — never remount-and-lose.
- "Next" validates the CURRENT step schema only (`form.trigger()`); per-step server
  validation errors map through the same `setError` shape above.
- Final step is a read-only review listing every entered value with per-section
  "Edit" links jumping back; the single real mutation fires from review.

Full runnable pattern: [wizard-flow.md](examples/wizard-flow.md).

## Autosave

<!-- IF:frontend.profile=ui -->
- Scope: settings pages and long editors.
<!-- /IF -->
<!-- IF:frontend.profile=admin -->
- Scope: imperative controls only (switch, segmented control, a select that applies at once), in
  their own card — never text fields, never a whole editor
  ([standards/page-anatomy.md](standards/page-anatomy.md) §Save contract).
<!-- /IF -->
- Watch dirty fields; debounce 800ms after the last change; PATCH ONLY the dirty
  subset, then `reset(values, { keepValues: true })` to clear dirty state.
- Indicator `Saved · just now` with live relative time (ui: near the page title; admin: inside
  the autosave card); while a patch is in flight show `Saving…` + 14px spinner. Never toast per
  autosave.
- Conflict (409 / stale version): never a silent reset. Recovery per surface and the truthful status line: [standards/versioned-writes.md](standards/versioned-writes.md).
- A form is either explicit-submit or autosave — never both on the same fields.

## Unsaved-changes guard

Every explicit-submit form with `formState.isDirty` gets a two-layer guard:

- In-app navigation: router blocker (`useBlocker`) → `ConfirmDialog` ("Discard
  changes?" — Stay / Discard). Never native `window.confirm`.
- Tab close/reload: `beforeunload` listener registered while dirty, removed on
  submit success or reset.
- Overlay forms: Drawer/Modal close requests route through the same guard; the
  `busy` close-lock already blocks closing while `isPending`.

## Field arrays

- `useFieldArray` ONLY — never index-managed `useState` arrays. Key rows by
  `field.id`, never by array index.
- Enforce min/max in the schema (`z.array(row).min(1).max(10)`) and mirror in the
  UI: "Add" disabled at max with a hint; remove hidden at min.
- Appended rows stagger in (30ms/item, `spring.snappy`, animate at most the first 4 —
  the rest appear instantly); removal animates out before unmount. Recipes:
  [motion-system.md](standards/motion-system.md).

## Dependent fields and fixed vocabularies

- A field that applies only to some values of another (a menu link's page vs its outside
  address) is hidden while it does not apply — not disabled, not explained in a help text. A
  hidden field is not validated (required = required when shown) and keeps its value; a field
  whose MEANING changes with the other is emptied when the other changes.
- A value the system recognises from a fixed set (route keys, FAQ groups, language codes) is a
  pick list with human labels — never free text with the valid keys listed in the help. A stored
  value not on the list shows as "(not on the list)", never silently dropped.
- A key the system finds a record by is read-only, shown only where it exists.

## Async validation

- Uniqueness/remote checks run on blur, plus a 400ms-debounced re-check while
  typing — NEVER per keystroke undebounced, never blocking input.
- UI: 14px spinner as an in-field suffix while checking; success is silent (no green
  check spam); failure renders as a normal field error.
- Implement as a `useAvailability(value)` query (`enabled: value.length >= 3`) or a
  `superRefine` calling `queryClient.fetchQuery` so repeats hit cache — see
  [data-fetching.md](standards/data-fetching.md).
- The server re-validates on submit regardless — async client checks are UX, not
  security.

## Anti-patterns

- `formState.isSubmitting` driving a spinner — the mutation is the pending source.
- `useState` mirroring a field value "for convenience" — two sources of truth.
- Schema declared inline in a component file — unreachable for tests and reuse.
- Toasting a server validation error that maps to a field.
- `window.confirm` as a dirty guard; `alert()` anywhere.
- `autoComplete="off"` on a login form (breaks password managers, NIST-contrary) or on a signup,
  contact, checkout or own-profile field collecting the user's own name, e-mail, phone or address
  (fails WCAG 2.2 SC 1.3.5).
- A wizard that re-validates ALL steps on every "Next".
- Attribute-less `<input>` in a CRUD form — open door for browser autofill.
- A select with one option, or a switch the product never reads — noise; drop it from the form.

See also: [mutation-and-state-contract.md](standards/mutation-and-state-contract.md) ·
[component-system.md](standards/component-system.md) ·
[notification-and-feedback.md](standards/notification-and-feedback.md) ·
[responsive-and-mobile.md](standards/responsive-and-mobile.md) ·
[data-fetching.md](standards/data-fetching.md) · [wizard-flow.md](examples/wizard-flow.md)
