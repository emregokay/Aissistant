# Example: 4-Step Wizard Flow

Reference implementation of a full-page create wizard for a {{RESOURCE}}:
**Details → Configuration → Access → Review**. Reach for a wizard only when later steps
depend on earlier answers or the form has more than 5 field groups; more than 12 independent
fields is one full-page form without steps, smaller forms belong in a Drawer. The wizard is a
route (`/{{RESOURCES}}/new`), not an overlay: progress is too valuable to lose to a backdrop misclick.

## Schemas — one `z.object` per step, merged final

```ts
// features/{{RESOURCES}}/forms/wizard.schema.ts
import { z } from "zod";

export const stepDetails = z.object({
  name: z.string().min(2).max(80),
  slug: z.string().regex(/^[a-z0-9-]+$/, "Lowercase letters, numbers, dashes"),
});
export const stepConfig = z.object({
  plan: z.enum(["starter", "pro", "enterprise"]),
  region: z.string().min(1, "Pick a region"),
});
export const stepAccess = z.object({
  ownerId: z.string().uuid(),
  memberIds: z.array(z.string().uuid()).max(50),
});

export const wizardSchema = stepDetails.merge(stepConfig).merge(stepAccess);
export type WizardValues = z.infer<typeof wizardSchema>;

export const stepFields = {
  details: Object.keys(stepDetails.shape) as (keyof WizardValues)[],
  config: Object.keys(stepConfig.shape) as (keyof WizardValues)[],
  access: Object.keys(stepAccess.shape) as (keyof WizardValues)[],
};
```

HARD RULE: one `useForm` instance owns the whole wizard. Per-step forms that copy
values forward lose state on Back — forbidden.

## State machine

| State | Event | Guard | Next state | Effect |
|---|---|---|---|---|
| details / config / access | `NEXT` | client `trigger(stepFields[step])` passes, then server validate ok | next step — or `review` when `returnToReview` | mark step completed |
| details / config / access | `NEXT` | server validate fails | same step | `setError` per field, focus first invalid |
| config / access / review | `BACK` | none — Back never validates | previous step | values preserved by the single form |
| review | `EDIT(step)` | — | target step | set `returnToReview = true` |
| review | `SUBMIT` | `handleSubmit` re-parses full `wizardSchema` | submitting | `create.mutate(values)` |
| submitting | success | — | closed | close-then-sync (below) |
| submitting | server field error | — | first offending step | `setError` inline only — no toast |
| any | `CLOSE` | `isDirty && !create.isSuccess` | confirm dialog | stay or discard |

## Wizard component (TSX skeleton)

```tsx
// features/{{RESOURCES}}/components/CreateWizard.tsx
import { useState } from "react";
import { useNavigate, useBlocker } from "react-router";
import { FormProvider, useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { Button, ConfirmDialog, Stepper } from "@/components/ui";
import { wizardSchema, stepFields, type WizardValues } from "../forms/wizard.schema";
import { useCreateOne, useValidateStep } from "../queries";

const ORDER = ["details", "config", "access", "review"] as const;
type Step = (typeof ORDER)[number];
// DetailsFields / ConfigFields / AccessFields / ReviewStep read the shared form context (elided).

export function CreateWizard() {
  const navigate = useNavigate();
  const [step, setStep] = useState<Step>("details");
  const [returnToReview, setReturnToReview] = useState(false);
  const form = useForm<WizardValues>({ resolver: zodResolver(wizardSchema), mode: "onTouched" });
  const validate = useValidateStep(); // POST /{{RESOURCES}}/validate — per-step server check
  const create = useCreateOne();      // follows standards/mutation-and-state-contract.md

  const back = () => setStep(ORDER[ORDER.indexOf(step) - 1]);
  const next = async () => {
    if (!(await form.trigger(stepFields[step as Exclude<Step, "review">]))) return;
    const res = await validate.mutateAsync({ step, values: form.getValues() });
    if (!res.ok) return res.errors.forEach((e) => form.setError(e.field, { message: e.message }));
    setStep(returnToReview ? "review" : ORDER[ORDER.indexOf(step) + 1]);
    setReturnToReview(false);
  };
  const submit = form.handleSubmit((values) =>
    create.mutate(values, { onSuccess: () => navigate("/{{RESOURCES}}") }),
  );
  const blocker = useBlocker(form.formState.isDirty && !create.isSuccess);

  return (
    <FormProvider {...form}>
      <Stepper steps={ORDER} active={step} /> {/* completed steps clickable, future steps not */}
      {step === "details" && <DetailsFields />}
      {step === "config" && <ConfigFields />}
      {step === "access" && <AccessFields />}
      {step === "review" && <ReviewStep onEdit={(s: Step) => (setReturnToReview(true), setStep(s))} />}
      <footer className="flex justify-end gap-2 border-t pt-4">
        {step !== "details" && ( // hidden on step 1 — never disabled without a reason
          <Button variant="ghost" className="mr-auto" onClick={back}>Back</Button>
        )}
        {step !== "review" ? (
          <Button loading={validate.isPending} onClick={next}>Next</Button>
        ) : (
          <Button loading={create.isPending} onClick={submit}>Create {{RESOURCE}}</Button>
        )}
      </footer>
      <ConfirmDialog
        open={blocker.state === "blocked"}
        title="Discard this {{RESOURCE}}?"
        body="Your progress will be lost."
        confirmLabel="Discard"
        onConfirm={() => blocker.proceed?.()}
        onCancel={() => blocker.reset?.()}
      />
    </FormProvider>
  );
}
```

## Per-step server validation on Next

`useValidateStep` is a plain mutation hitting `POST /{{RESOURCES}}/validate` with
`{ step, values }`; the server runs the checks the client cannot (slug taken,
member limit, permission). The Next button keeps its fixed "Next" label with
`loading={validate.isPending}` — never a spinner-only button. Client `trigger`
runs first so obvious errors never cost a round-trip.

## Review step with edit-jumps

`ReviewStep` renders one read-only summary Card per step with an Edit button.
Editing jumps to that step with `returnToReview = true`; the next successful
`NEXT` returns straight to Review instead of marching through the remaining
steps. Review reads `form.getValues()` directly — no copied state to drift.

## Submit — progress + close-then-sync

While pending, the submit button shows `loading` (fixed label). On success the
wizard closes IMMEDIATELY (`navigate`), the list cache is patched with the created
row, invalidation runs with `refetchType: "none"`, and the toast reads
"{{RESOURCE}} created". The user never watches a refetch. Server field errors map
back via `setError` and the wizard jumps to the first offending step.

<!-- IF:auth.enabled -->
If the wizard creates a privileged resource, gate the final submit behind the
reauth dialog — see `standards/auth-and-security.md`.
<!-- /IF -->

## Exit guard

`useBlocker(isDirty && !create.isSuccess)` intercepts in-app navigation and renders
`ConfirmDialog`; a `beforeunload` listener (registered while dirty, removed on
success) covers tab close. Never guard with `window.confirm`.

## Why this reads human-designed

- Back never validates — punishing users for reviewing their own input is a
  machine's idea of rigor (`standards/design-craft.md`).
- Edit-jumps return straight to Review; re-walking completed steps is wizard theater.
- Close-then-sync means the reward for finishing is instant, not a progress bar.
- Fixed button labels with a `loading` prop keep the footer width stable — no jumps.

See also: `standards/forms-and-validation.md` · `standards/mutation-and-state-contract.md` ·
`standards/widget-catalog.md` (Stepper, ConfirmDialog) · `standards/routing-and-navigation.md` ·
`standards/loading-and-skeleton.md`
