# Example: Admin Settings Hub

Reference implementation of the ONE Settings entry: a grouped, permission-filtered section menu and one section screen of annotated cards: a single Save for its fields, autosaving switches in their own card, the Danger zone last. Where settings live: [standards/navigation-ia.md](standards/navigation-ia.md) §3–§4; the anatomy: [standards/page-types.md](standards/page-types.md); the save contract: [standards/page-anatomy.md](standards/page-anatomy.md) §Save contract. A later block leaves out what the first block shows and the imports between this project's own files.

HARD RULE: a generated settings screen deviating from this file's save split (one explicit Save for the fields, autosave only for switches), card order or role handling is a defect, not a variation.

The kit has no section menu, annotated card or sticky footer bar: each is small and lives in `src/components/local/`, below. Application-owned as well: `src/hooks/useSmartSticky.ts`, `src/hooks/useSingleFlight.ts`, `usePermissions`, `api`, `useNav` ([examples/admin-hub-page.md](examples/admin-hub-page.md)), `useUnsavedChangesGuard` ([examples/wizard-flow.md](examples/wizard-flow.md)).

## 1. A section screen: annotated cards, one form, one Save

```tsx
// src/features/settings/pages/GeneralSettingsPage.tsx
// FOCAL: the footer Save, the page's one primary. PATTERN: annotated cards, heading ⅓ | fields ⅔. RHYTHM: 24 px between cards.
import { zodResolver } from "@hookform/resolvers/zod";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { Controller, useForm } from "react-hook-form";
import { Banner } from "@altek/ui/components/feedback/Banner";
import { ConfirmDialog } from "@altek/ui/components/feedback/ConfirmDialog";
import { AsyncBoundary, ContentSection } from "@altek/ui/components/feedback/DataStates";
import { FieldListSkeleton } from "@altek/ui/components/feedback/PageSkeleton";
import { SwitchField } from "@altek/ui/components/form/ChoiceControls";
import { SelectField } from "@altek/ui/components/form/Select";
import { TextField } from "@altek/ui/components/form/TextField";
import { PageShell } from "@altek/ui/components/layout/PageShell";
import { SaveIndicator } from "@altek/ui/components/notebook/SaveIndicator";
import { Button } from "@altek/ui/components/ui/Button";
import { fieldErrorsFrom, messageFor } from "@altek/ui/lib/problem";
import { toast } from "@altek/ui/lib/utils/toast";
import { AnnotatedSection, FooterBar } from "@/components/local/settings-surfaces";
import { TypedConfirmDialog } from "@/components/local/TypedConfirmDialog";
import { useSingleFlight } from "@/hooks/useSingleFlight";
import { useUnsavedChangesGuard } from "@/hooks/useUnsavedChangesGuard";
import { api } from "@/lib/api/client";
import { Can, usePermissions } from "@/lib/permissions/Can";
import { siteSettingsSchema, type SiteSettings, type SiteSettingsInput } from "../forms/site-settings.schema";
import { generalSettingsQuery, settingsKeys, type Automations, type GeneralSettings } from "../queries";

const TIME_ZONES = [{ value: "Europe/Istanbul", label: "İstanbul (UTC+3)" }, { value: "UTC", label: "UTC" }];

export function Component() {
  const settings = useQuery(generalSettingsQuery());
  return (
    <PageShell title="Genel">
      <AsyncBoundary data={settings.data} isPending={settings.isPending} error={settings.error} onRetry={() => void settings.refetch()}
        skeleton={<FieldListSkeleton fields={6} />} emptyVariant="no-data" emptySize="md">
        {(data) => <GeneralSettingsBody data={data} />}
      </AsyncBoundary>
    </PageShell>
  );
}

function GeneralSettingsBody({ data }: { data: GeneralSettings }) {
  const canEdit = usePermissions().can("settings.update");
  const qc = useQueryClient();
  const form = useForm<SiteSettingsInput, unknown, SiteSettings>({ resolver: zodResolver(siteSettingsSchema), values: data.site,
    resetOptions: { keepDirtyValues: true } });          // a background refetch never overwrites typing
  const { errors, isDirty } = form.formState;
  const save = useMutation({ mutationFn: (values: SiteSettings) => api.patch<GeneralSettings>("/settings/general", values),
    onSuccess: (saved) => { qc.setQueryData(settingsKeys.general(), saved); form.reset(saved.site); } });   // no toast: the page stays open
  const submit = useSingleFlight((values: SiteSettings) => save.mutateAsync(values).catch((err: unknown) => {
    for (const field of ["name", "contactEmail"] as const) {
      const message = fieldErrorsFrom(err)[field];
      if (message) form.setError(field, { type: "server", message });
    }
  }));
  const blocker = useUnsavedChangesGuard(isDirty);
  const refused = save.error && Object.keys(fieldErrorsFrom(save.error)).length === 0;
  return (
    <div className="flex flex-col gap-6">
      {refused ? <Banner tone="danger" title="Kaydedilemedi">{messageFor(save.error)}</Banner> : null}
      <form id="general-settings" noValidate onSubmit={form.handleSubmit((values) => submit(values))} className="flex flex-col gap-6">
        <AnnotatedSection id="identity" title="Site kimliği" description="Tarayıcı sekmesinde, e-postalarda, arama sonuçlarında görünür.">
          <TextField label="Site adı" required locked={!canEdit} error={errors.name?.message} {...form.register("name")} />
          <TextField label="İletişim e-postası" type="email" required locked={!canEdit} error={errors.contactEmail?.message} {...form.register("contactEmail")} />
        </AnnotatedSection>
        <AnnotatedSection id="regional" title="Bölgesel biçim" description="Tarih, sayı, para panelde böyle görünür.">
          <Controller control={form.control} name="timeZone" render={({ field }) => (
            <SelectField label="Saat dilimi" required locked={!canEdit} value={field.value ?? null} options={TIME_ZONES} onChange={(next) => field.onChange(next ?? "")} />
          )} />
        </AnnotatedSection>
      </form>
      <AutomationsCard values={data.automations} canEdit={canEdit} />
      <Can permission="site.delete"><DangerCard siteName={data.site.name} /></Can>
      {canEdit ? (
        <FooterBar status={<SaveIndicator state={save.isPending ? { kind: "saving" } : save.isSuccess && !isDirty ? { kind: "saved", at: save.data.updatedAt } : { kind: "clean" }} />}>
          <Button variant="secondary" onClick={() => form.reset()}>Vazgeç</Button>
          <Button type="submit" form="general-settings" loading={save.isPending}>Kaydet</Button>
        </FooterBar>
      ) : null}
      <ConfirmDialog open={blocker.state === "blocked"} onOpenChange={(open) => { if (!open) blocker.reset?.(); }}
        title="Değişiklikler kaybolsun mu?" impact="Kaydedilmemiş değişiklikler silinir." confirmLabel="Çık" cancelLabel="Kal"
        onConfirm={() => blocker.proceed?.()} />
    </div>
  );
}
```

```ts
// src/features/settings/forms/site-settings.schema.ts: every setting ships a default
import { z } from "zod";
export const siteSettingsSchema = z.object({
  name: z.string().trim().min(2, "Site adını girin"),                 // no default: set at create
  contactEmail: z.email("name@example.com gibi bir e-posta girin"),    // set at create
  timeZone: z.string().default("UTC"),
});
export type SiteSettingsInput = z.input<typeof siteSettingsSchema>;   // `.default()` splits input and output: useForm takes both
export type SiteSettings = z.output<typeof siteSettingsSchema>;
```

```ts
// src/features/settings/queries.ts
import { queryOptions } from "@tanstack/react-query";
export interface Automations { weeklyReport: boolean; failureAlerts: boolean }
export interface GeneralSettings { site: SiteSettings; automations: Automations; updatedAt: string }
export const settingsKeys = { general: () => ["settings", "general"] as const };
export const generalSettingsQuery = () => queryOptions({ queryKey: settingsKeys.general(),
  queryFn: ({ signal }) => api.get<GeneralSettings>("/settings/general", { signal }) });
```

## 2. Switches autosave in their own card

`SwitchField` takes the SAVED value and holds the flip itself while `isPending`: the knob moves at once, a failed write slides it back, and a second flip waits. So a flip is its write, with no local copy of the value. `SaveIndicator`, from the `notebook` family, says "kaydedildi" only about a write that returned.

```tsx
// src/features/settings/pages/GeneralSettingsPage.tsx: autosave, then the Danger zone
const SWITCHES = [
  { name: "weeklyReport", label: "Yöneticilere haftalık rapor" }, { name: "failureAlerts", label: "Hata olunca sahibine e-posta" },
] as const;

function AutomationsCard({ values, canEdit }: { values: Automations; canEdit: boolean }) {
  const qc = useQueryClient();
  const save = useMutation({ mutationFn: (patch: Partial<Automations>) => api.patch<GeneralSettings>("/settings/automations", patch),
    onSuccess: (saved) => qc.setQueryData(settingsKeys.general(), saved) });
  return (
    <AnnotatedSection id="automations" title="Otomasyonlar" description="Anahtarlar değiştirildiği anda geçerli olur.">
      {SWITCHES.map((s) => canEdit
        ? <SwitchField key={s.name} label={s.label} checked={values[s.name]} isPending={save.isPending} onChange={(next) => save.mutate({ [s.name]: next })} />
        : <p key={s.name} className="text-sm text-fg">{s.label}: {values[s.name] ? "Açık" : "Kapalı"}</p>)}
      <SaveIndicator state={save.isPending ? { kind: "saving" } : save.isError ? { kind: "error", failed: 1, message: messageFor(save.error) }
        : save.isSuccess ? { kind: "saved", at: save.data.updatedAt } : { kind: "clean" }} />
    </AnnotatedSection>
  );
}

function DangerCard({ siteName }: { siteName: string }) {
  const [confirming, setConfirming] = useState(false);
  const remove = useMutation({ mutationFn: () => api.del("/site"), onError: (err) => toast.error(err, "Site silinemedi"),
    onSuccess: () => { setConfirming(false); toast.success("Site silindi"); } });
  return (
    <ContentSection id="danger" title="Tehlikeli bölge" className="border-danger/60">
      <div className="flex flex-wrap items-center justify-between gap-4">
        <p className="min-w-0 text-sm text-fg-muted">Bütün sayfalar, kayıtlar, kullanıcılar silinir. Geri alınamaz.</p>
        <Button variant="destructive-outline" onClick={() => setConfirming(true)}>Siteyi sil</Button>
      </div>
      <TypedConfirmDialog open={confirming} onOpenChange={setConfirming} title="Site silinsin mi?" phrase={siteName}
        impact="Bu işlem geri alınamaz." confirmLabel="Siteyi sil" isPending={remove.isPending} onConfirm={() => remove.mutate()} />
    </ContentSection>
  );
}
```

```tsx
// src/components/local/TypedConfirmDialog.tsx: requested upstream; ConfirmDialog has no typed gate and no confirmDisabled
import { useEffect } from "react";
import { Modal } from "@altek/ui/components/feedback/Modal";

export function TypedConfirmDialog({ open, onOpenChange, title, impact, phrase, confirmLabel, isPending, onConfirm }: {
  open: boolean; onOpenChange: (open: boolean) => void; title: string; impact: string;
  phrase: string; confirmLabel: string; isPending: boolean; onConfirm: () => void;
}) {
  const [typed, setTyped] = useState("");
  useEffect(() => { if (open) setTyped(""); }, [open]);
  return (
    <Modal open={open} onOpenChange={(next) => { if (!isPending) onOpenChange(next); }} width={420} title={title} description={impact} isPending={isPending}
      footer={<>
        <Button variant="secondary" disabled={isPending} onClick={() => onOpenChange(false)}>Vazgeç</Button>
        <Button variant="destructive" loading={isPending} disabled={typed !== phrase} disabledReason="Önce adı yazın" onClick={onConfirm}>{confirmLabel}</Button>
      </>}>
      <TextField label={`Onaylamak üzere «${phrase}» yazın`} autoComplete="off" value={typed} onChange={(event) => setTyped(event.target.value)} />
    </Modal>
  );
}
```

```tsx
// src/components/local/settings-surfaces.tsx: ContentSection stacks its heading; a settings card is heading ⅓ | body ⅔
import type { ReactNode } from "react";
import { Card } from "@altek/ui/components/ui/Card";

export function AnnotatedSection({ id, title, description, children }: { id: string; title: string; description: string; children: ReactNode }) {
  return (
    <Card as="section">
      <div id={id} className="grid gap-4 p-5 md:grid-cols-3">
        <div>
          <h2 className="text-md font-semibold text-fg">{title}</h2>
          <p className="mt-1 text-sm text-fg-muted">{description}</p>
        </div>
        <div className="flex max-w-xl min-w-0 flex-col gap-4 md:col-span-2">{children}</div>
      </div>
    </Card>
  );
}

export function FooterBar({ status, children }: { status: ReactNode; children: ReactNode }) {
  return (
    <div className="sticky bottom-0 z-(--z-sticky) flex flex-wrap items-center justify-end gap-3 rounded-lg border border-border bg-surface p-3 shadow-e1">
      <div className="mr-auto min-w-0">{status}</div>
      {children}
    </div>
  );
}
```

## 3. Nav config, routes and the section menu

```ts
// src/app/nav.config.ts (excerpt)
import { Globe, ShieldCheck, SlidersHorizontal } from "lucide-react";
{ title: "Site", panel: "settings", aboutOthers: true, items: [
  { label: "Genel", to: "/settings/general", icon: SlidersHorizontal, permissions: ["settings.read"] },
  { label: "Alan adları", to: "/settings/domains", icon: Globe, permissions: ["settings.read"] },
] },
{ title: "Ekip", panel: "settings", aboutOthers: true, items: [{ label: "Roller", to: "/settings/roles", icon: ShieldCheck, permissions: ["roles.read"] }] },
```

```tsx
// src/features/settings/routes.tsx (excerpt)
{ path: "/settings", lazy: () => import("./SettingsLayout"), children: [
  { index: true, handle: { pageType: "settings" } satisfies RouteHandle,
    lazy: async () => ({ Component: (await import("./SettingsLayout")).FirstPermittedSection }) },
  { path: "general", handle: { pageType: "settings" } satisfies RouteHandle, lazy: () => import("./pages/GeneralSettingsPage") },
  // ...one child per nav-config screen
] },
```

```tsx
// src/features/settings/SettingsLayout.tsx: a layout route, not a page
import { Navigate, Outlet } from "react-router";
import { SectionMenu } from "@/components/local/SectionMenu";
import { useNav } from "@/hooks/useNav";

export function Component() {
  return (
    <div className="@container">
      <div className="grid @[52rem]:grid-cols-[minmax(0,1fr)_minmax(0,3fr)]">
        <SectionMenu groups={useNav("settings")} label="Ayar bölümleri" />
        <div className="min-w-0"><Outlet /></div>
      </div>
    </div>
  );
}

export function FirstPermittedSection() {   // the menu's own filter picks the target
  return <Navigate to={useNav("settings")[0]?.items[0]?.to ?? "/settings/general"} replace />;
}
```

```tsx
// src/components/local/SectionMenu.tsx: grouped, sticky, a picker below 52rem
import { useRef } from "react";
import { Link, useLocation, useNavigate } from "react-router";
import { SelectControl } from "@altek/ui/components/form/Select";
import type { NavGroup } from "@altek/ui/models/layout/nav-catalog";
import { useSmartSticky } from "@/hooks/useSmartSticky";

export function SectionMenu({ groups, label }: { groups: NavGroup[]; label: string }) {
  const menu = useRef<HTMLElement>(null);
  useSmartSticky(menu);
  const navigate = useNavigate();
  const { pathname } = useLocation();
  const options = groups.flatMap((g) => g.items.map((item) => ({ value: item.to, label: item.label, description: g.title ?? "" })));
  if (options.length < 2) return null;                  // one screen left: no menu at all
  return (
    <>
      <nav ref={menu} aria-label={label} className="hidden self-start p-6 pe-0 @[52rem]:block">
        {groups.map((g) => (
          <div key={g.title} role="group" aria-label={g.title} className="mb-6">
            <p aria-hidden="true" className="mb-1 px-3 text-xs font-medium text-fg-muted">{g.title}</p>
            <ul>{g.items.map((item) => <li key={item.to}><Link to={item.to} aria-current={pathname === item.to ? "page" : undefined}
              className="block rounded-sm px-3 py-1.5 text-sm text-fg aria-[current]:bg-brand-soft aria-[current]:font-medium">{item.label}</Link></li>)}</ul>
          </div>
        ))}
      </nav>
      <div className="px-6 pt-6 @[52rem]:hidden">
        <SelectControl ariaLabel={label} value={pathname} options={options} onChange={(to) => { if (to) void navigate(to); }} />
      </div>
    </>
  );
}
```

`visibleNav` drops a group whose screens are all filtered out, so nothing is greyed; `Link` with an explicit `aria-current`, because `NavLink` drops it on a view. `SelectControl` has no option groups, so a group is an option's `description`.

## 4. Every state, rendered

| Surface | Condition | Render |
|---|---|---|
| Bare `/settings` | index route | `replace` to the first section this role may open |
| Section loading | `settings.isPending` | real title and menu; `FieldListSkeleton` after the 200 ms guard |
| Load failed | `settings.error` | `error-loading` + "Tekrar dene"; the menu stays usable |
| Invalid submit | schema errors | inline errors, focus on the first; Save stays enabled |
| Saving / saved / refused | `save` | Save `loading`, fields never disabled / "kaydedildi" beside Save, no toast / `Banner` above the cards, typed values stay |
| Unsaved, then another section | `isDirty` + navigation | `ConfirmDialog` Kal / Çık; `beforeunload` guards reloads |
| Switch changed / failed | autosave | one PATCH per flip, `SwitchField` holds it / the switch slides back, the status says why |
| View-only role / container < 52rem | | fields `locked`, switches as words, no footer, no Danger zone / the menu becomes the picker above the section |

## Anti-patterns

- Settings screens as top-level sidebar rows; a hub or tabs for Settings; `disabled={!isDirty}` or `disabled={!isValid}` on Save; a Save in every card; a `toast.success(` after a settings save.
- A text field in the autosave card; a `SwitchField` inside the explicit `<form>`; `.optional()` without `.default(` in a settings schema.
- A card after the Danger zone; `window.confirm(`; a delete without the typed name; a greyed menu row for a role.

## Why this reads human-designed

- **Two tempos, chosen on purpose.** Text fields wait for one Save; switches take effect at once, and each card says which kind it is.
- **Feedback where the eye is.** "Kaydedildi" sits beside the button just pressed; a failed switch explains itself in its own card. Every role sees a finished page.
- **Danger has a place and a price.** Last, marked, one sentence of consequence, then the typed name.

See also: [standards/navigation-ia.md](standards/navigation-ia.md) · [standards/page-anatomy.md](standards/page-anatomy.md) · [standards/forms-and-validation.md](standards/forms-and-validation.md) · [standards/role-simplification.md](standards/role-simplification.md) · [examples/admin-hub-page.md](examples/admin-hub-page.md)
