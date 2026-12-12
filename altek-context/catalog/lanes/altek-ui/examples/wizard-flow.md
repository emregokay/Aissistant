# Example: 4-Step Wizard Flow

Reference implementation of a full-page create wizard for a user: **Bilgiler → Ayarlar → Erişim → Özet**. Reach for a wizard only when later steps depend on earlier answers or the form has more than 5 field groups; more than 12 independent fields is one full-page form without steps, smaller forms belong in a Drawer. The wizard is a route (`/users/new`), not an overlay: progress is too valuable to lose to a backdrop misclick. A later block leaves out what the first block shows and the imports between this project's own files.

Application-owned: `src/hooks/useUnsavedChangesGuard.ts` (below), `src/hooks/useSingleFlight.ts`, `api`.

## Wizard component

HARD RULE: one `useForm` instance owns the whole wizard. Per-step forms that copy values forward lose state on Back.

```tsx
// src/features/users/pages/UserWizardPage.tsx
import { zodResolver } from "@hookform/resolvers/zod";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useRef, useState } from "react";
import { Controller, FormProvider, useForm, useFormContext } from "react-hook-form";
import { Link, useNavigate } from "react-router";
import { DefinitionList } from "@altek/ui/components/data/DefinitionList";
import { Banner } from "@altek/ui/components/feedback/Banner";
import { ConfirmDialog } from "@altek/ui/components/feedback/ConfirmDialog";
import { MultiCombobox } from "@altek/ui/components/form/MultiCombobox";
import { SelectField } from "@altek/ui/components/form/Select";
import { TextField } from "@altek/ui/components/form/TextField";
import { PageShell } from "@altek/ui/components/layout/PageShell";
import { Button } from "@altek/ui/components/ui/Button";
import { Card, CardBody, CardFooter, CardHeader } from "@altek/ui/components/ui/Card";
import { Stepper } from "@altek/ui/components/ui/Stepper";
import { fieldErrorsFrom, messageFor } from "@altek/ui/lib/problem";
import { toast } from "@altek/ui/lib/utils/toast";
import { useSingleFlight } from "@/hooks/useSingleFlight";
import { useUnsavedChangesGuard } from "@/hooks/useUnsavedChangesGuard";
import { api, type Page } from "@/lib/api/client";
import { stepFields, wizardSchema, type WizardValues } from "../forms/wizard.schema";
import { ROLE_LABELS, ROLE_OPTIONS, userKeys, type User } from "../queries";

const ORDER = ["details", "config", "access", "review"] as const;
type Step = (typeof ORDER)[number];
const LABELS: Record<Step, string> = { details: "Bilgiler", config: "Ayarlar", access: "Erişim", review: "Özet" };
const DEFAULTS: WizardValues = { name: "", email: "", role: "viewer", locale: "tr-TR", teamIds: [] };

export function Component() {
  const navigate = useNavigate();
  const qc = useQueryClient();
  const [step, setStep] = useState<Step>("details");
  const [returnToReview, setReturnToReview] = useState(false);
  const [reached, setReached] = useState(0);
  const leaving = useRef(false);                          // the blocker reads the last commit: a ref says "this one is ours"
  const form = useForm<WizardValues>({ resolver: zodResolver(wizardSchema), mode: "onTouched", defaultValues: DEFAULTS });
  const validate = useMutation({ mutationFn: (body: { step: Step; values: WizardValues }) => api.post("/users/validate", body) });
  const create = useMutation({
    mutationFn: (values: WizardValues) => api.post<User>("/users", values),
    onSuccess: (created) => {                             // close-then-sync: leave at once, the list syncs behind it
      leaving.current = true;
      void navigate("/users");
      qc.setQueriesData<Page<User>>({ queryKey: userKeys.lists() }, (page) => page && { ...page, rows: [created, ...page.rows] });
      void qc.invalidateQueries({ queryKey: userKeys.lists() });
      toast.success(`${created.name} oluşturuldu`);
    },
  });
  const index = ORDER.indexOf(step);
  const goTo = (target: Step) => { setStep(target); setReached((r) => Math.max(r, ORDER.indexOf(target))); };
  // A server refusal lands on its field and the wizard jumps to the first offending step.
  const bindRefusal = (err: unknown): boolean => {
    const fields = fieldErrorsFrom(err);
    const first = ORDER.find((s) => s !== "review" && stepFields[s].some((f) => fields[f]));
    for (const [field, message] of Object.entries(fields)) form.setError(field as keyof WizardValues, { type: "server", message });
    if (first) goTo(first);
    return Boolean(first);
  };
  const next = useSingleFlight(async () => {
    if (step === "review" || !(await form.trigger([...stepFields[step]]))) return;   // client first: an obvious error costs no round trip
    try {
      await validate.mutateAsync({ step, values: form.getValues() });
    } catch (err) {
      bindRefusal(err);
      return;
    }
    goTo(returnToReview ? "review" : (ORDER[index + 1] ?? "review"));
    setReturnToReview(false);
  });
  const submit = useSingleFlight((values: WizardValues) => create.mutateAsync(values).catch(bindRefusal));
  const dirty = form.formState.isDirty && !leaving.current;
  const blocker = useUnsavedChangesGuard(dirty, leaving);
  const refused = (validate.error ?? create.error) && Object.keys(fieldErrorsFrom(validate.error ?? create.error)).length === 0;
  return (
    <PageShell title="Yeni kullanıcı" breadcrumb={<Link to="/users" className="text-sm text-fg-muted">Kullanıcılar</Link>}>
      <Stepper ariaLabel="Yeni kullanıcı adımları" current={index} steps={ORDER.map((s) => ({ label: LABELS[s] }))}
        canVisit={(target) => target <= reached} onStepClick={(target) => { const to = ORDER[target]; if (to) setStep(to); }} />
      <FormProvider {...form}>
        <Card as="section">
          <CardHeader title={LABELS[step]} />
          <CardBody className="flex flex-col gap-4">
            {refused ? <Banner tone="danger" title="Devam edilemedi">{messageFor(validate.error ?? create.error)}</Banner> : null}
            {step === "details" && <DetailsFields />}
            {step === "config" && <ConfigFields />}
            {step === "access" && <AccessFields />}
            {step === "review" && <ReviewStep onEdit={(s) => { setReturnToReview(true); setStep(s); }} />}
          </CardBody>
          <CardFooter>
            {step !== "details"
              ? <Button variant="secondary" className="mr-auto" onClick={() => setStep(ORDER[index - 1] ?? "details")}>Geri</Button> : null}
            {step !== "review"
              ? <Button loading={validate.isPending} onClick={() => void next()}>İleri</Button>
              : <Button loading={create.isPending} onClick={() => void form.handleSubmit((values) => submit(values))()}>
                  Kullanıcıyı oluştur
                </Button>}
          </CardFooter>
        </Card>
      </FormProvider>
      <ConfirmDialog open={blocker.state === "blocked"} onOpenChange={(open) => { if (!open) blocker.reset?.(); }}
        title="Bu kullanıcı bırakılsın mı?" impact="Girdiğiniz bilgiler silinir." confirmLabel="Bırak" cancelLabel="Kal"
        onConfirm={() => blocker.proceed?.()} />
    </PageShell>
  );
}
```

```tsx
// src/features/users/routes.tsx (excerpt)
{ path: "/users/new", handle: { pageType: "wizard" } satisfies RouteHandle, lazy: () => import("./pages/UserWizardPage") },
```

`Stepper` is zero-based and answers to its own width: at 375 px each name stands under its disc, in about 80 px, so step names stay short. Back never validates; `canVisit` lets the strip go only where the user has been. Next keeps its fixed label with `loading`.

## Schemas: one `z.object` per step, merged final

```ts
// src/features/users/forms/wizard.schema.ts
import { z } from "zod";
export const stepDetails = z.object({
  name: z.string().trim().min(2, "En az 2 karakter girin").max(80),
  email: z.email("Geçerli bir e-posta girin"),
});
export const stepConfig = z.object({
  role: z.enum(["admin", "editor", "viewer"], "Bir rol seçin"),
  locale: z.string().min(1, "Bir dil seçin"),
});
export const stepAccess = z.object({ teamIds: z.array(z.string()).min(1, "En az bir ekip seçin").max(50) });
export const wizardSchema = z.object({ ...stepDetails.shape, ...stepConfig.shape, ...stepAccess.shape });
export type WizardValues = z.infer<typeof wizardSchema>;
export const stepFields = {
  details: Object.keys(stepDetails.shape) as (keyof WizardValues)[],
  config: Object.keys(stepConfig.shape) as (keyof WizardValues)[],
  access: Object.keys(stepAccess.shape) as (keyof WizardValues)[],
};
```

## Step fields and the review

```tsx
// src/features/users/pages/UserWizardPage.tsx: the steps read the shared form context
function DetailsFields() {
  const { register, formState: { errors } } = useFormContext<WizardValues>();
  return (
    <>
      <TextField label="Ad soyad" required autoFocus error={errors.name?.message} {...register("name")} />
      <TextField label="E-posta" type="email" required error={errors.email?.message} {...register("email")} />
    </>
  );
}

const LOCALES = [{ value: "tr-TR", label: "Türkçe" }];

function ConfigFields() {
  const { control } = useFormContext<WizardValues>();
  return (
    <>
      <Controller control={control} name="role" render={({ field, fieldState }) => (
        <SelectField label="Rol" required value={field.value} options={ROLE_OPTIONS}
          onChange={(next) => field.onChange(next ?? "")} error={fieldState.error?.message} />
      )} />
      <Controller control={control} name="locale" render={({ field, fieldState }) => (
        <SelectField label="Dil" required value={field.value} options={LOCALES}
          onChange={(next) => field.onChange(next ?? "")} error={fieldState.error?.message} />
      )} />
    </>
  );
}

const teamsQuery = { queryKey: ["teams", "options"], staleTime: 600_000,   // a lookup: 10 minutes, no refetch on mount
  queryFn: ({ signal }: { signal: AbortSignal }) => api.get<Array<{ value: string; label: string }>>("/teams/options", { signal }) };

function AccessFields() {
  const { control } = useFormContext<WizardValues>();
  const teams = useQuery(teamsQuery);
  return (
    <Controller control={control} name="teamIds" render={({ field, fieldState }) => (
      <MultiCombobox label="Ekipler" required value={field.value} onChange={field.onChange} options={teams.data ?? []}
        isLoading={teams.isPending} error={fieldState.error?.message} placeholder="Ekip arayın"
        emptyMessage={teams.isError ? "Ekipler okunamadı." : "Ekip yok."} />
    )} />
  );
}

function ReviewStep({ onEdit }: { onEdit: (step: Step) => void }) {
  const { getValues } = useFormContext<WizardValues>();   // reads the form: no copied state to drift
  const v = getValues();
  const facts: Array<{ step: Step; items: Array<{ label: string; value: string }> }> = [
    { step: "details", items: [{ label: "Ad soyad", value: v.name }, { label: "E-posta", value: v.email }] },
    { step: "config", items: [{ label: "Rol", value: ROLE_LABELS[v.role] }, { label: "Dil", value: v.locale }] },
    { step: "access", items: [{ label: "Ekipler", value: `${v.teamIds.length} ekip` }] },
  ];
  return facts.map((group) => (
    <section key={group.step} className="flex items-start justify-between gap-4 border-b border-border-subtle pb-4 last:border-b-0">
      <DefinitionList labels="plain" items={group.items} className="min-w-0 flex-1" />
      <Button size="sm" variant="quiet" onClick={() => onEdit(group.step)}>Düzenle</Button>
    </section>
  ));
}
```

Editing jumps to that step with `returnToReview`; the next successful Next returns straight to the review instead of marching through the remaining steps.

## State machine

| State | Event | Guard | Next state | Effect |
|---|---|---|---|---|
| details / config / access | Next | client `trigger(stepFields[step])`, then the server's validate | next step, or review when `returnToReview` | `reached` moves on |
| details / config / access | Next | server refuses | same step | `setError` per field; a refusal with no field is a `Banner` |
| config / access / review | Back | none: Back never validates | previous step | values kept by the single form |
| review | Edit(step) | none | that step | `returnToReview = true` |
| review | Submit | `handleSubmit` re-parses `wizardSchema` | submitting | `create` runs |
| submitting | success | none | the list | close-then-sync, the toast names the record |
| submitting | server field error | none | first offending step | `setError` inline, no toast |
| any | leave | dirty, not ours | confirm dialog | stay or discard |

## Exit guard

`useUnsavedChangesGuard` catches in-app navigation and a `beforeunload` covers a closed tab; a `search`-only change is not a departure. `useBlocker` holds the predicate of the last commit, so a success that navigates in the same tick says so through a ref, and the guard reads it at navigation time. Never `window.confirm`.

```ts
// src/hooks/useUnsavedChangesGuard.ts: a search-only change is not a departure; `leaving` exempts a move the form makes itself
import { useEffect, type RefObject } from "react";
import { useBlocker } from "react-router";

export function useUnsavedChangesGuard(isDirty: boolean, leaving?: RefObject<boolean>) {
  const blocker = useBlocker(({ currentLocation, nextLocation }) =>
    isDirty && !leaving?.current && currentLocation.pathname !== nextLocation.pathname);
  useEffect(() => {
    if (!isDirty) return;
    const warn = (event: BeforeUnloadEvent) => event.preventDefault();
    window.addEventListener("beforeunload", warn);
    return () => window.removeEventListener("beforeunload", warn);
  }, [isDirty]);
  return blocker;
}
```

## Why this reads human-designed

- Back never validates: punishing someone for reviewing their own input is a machine's idea of rigor.
- Edit-jumps return straight to the review; re-walking completed steps is wizard theater.
- Close-then-sync means the reward for finishing is instant, not a progress bar.
- Fixed button labels with `loading` keep the footer width stable: no jumps.

See also: [standards/forms-and-validation.md](standards/forms-and-validation.md) · [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) · [standards/kit-easy-to-miss.md](standards/kit-easy-to-miss.md) · [standards/routing-and-navigation.md](standards/routing-and-navigation.md)
