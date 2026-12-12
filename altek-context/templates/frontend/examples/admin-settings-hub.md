# Example: Admin Settings Hub

Reference implementation of the ONE Settings entry: a grouped, permission-filtered section menu and one
section screen of annotated `SectionCard`s — a single Save for its fields, autosaving switches in their
own card, the Danger zone last. Where settings live and how the menu behaves is
[standards/navigation-ia.md](standards/navigation-ia.md) §3–§4; the Settings anatomy is
[standards/page-types.md](standards/page-types.md); the save contract is
[standards/page-anatomy.md](standards/page-anatomy.md) §Save contract.

HARD RULE: a generated settings screen deviating from this file's save split (one explicit Save for the
fields, autosave only for switches), card order or role handling is a defect, not a variation.

## 1. Nav config and routes

```tsx
// src/app/nav.config.ts (excerpt) — ONE Settings entry, last in the sidebar; its menu is the overview
{
  id: "settings", label: "Settings", icon: Settings, layout: "menu",
  screens: [
    { group: "Site", label: "General", to: "/settings/general", permission: "settings.read" },
    { group: "Site", label: "Domains", to: "/settings/domains", permission: "settings.read" },
    { group: "Structure", label: "Menus", to: "/settings/menus", permission: "structure.read" },
    { group: "Structure", label: "Redirects", to: "/settings/redirects", permission: "structure.read" },
    { group: "Languages", label: "UI texts", to: "/settings/ui-texts", permission: "i18n.read" },
    { group: "Team", label: "Users", to: "/settings/users", permission: "users.read" },
    { group: "Team", label: "Roles", to: "/settings/roles", permission: "roles.read" },
    { group: "System", label: "Logs", to: "/settings/logs", permission: "system.read" },
  ],
},

// src/features/settings/routes.tsx — a layout route for the menu; every leaf declares its own type
export const settingsRoutes: RouteObject[] = [{
  path: "/settings",
  lazy: () => import("./SettingsLayout"),                  // section menu + <Outlet />, not a page
  children: [
    { index: true, handle: { pageType: "settings" } satisfies RouteHandle,
      Component: FirstPermittedSection },                   // bare /settings: never a fixed child
    { path: "general", handle: { pageType: "settings" } satisfies RouteHandle,
      lazy: () => import("./pages/GeneralSettingsPage") },
    { path: "users", handle: { pageType: "list" } satisfies RouteHandle,
      lazy: () => import("./pages/UsersListPage") },
    // …one child per nav-config screen
  ],
}];

// the menu's own filter picks the target (standards/role-simplification.md §7); a role with no
// Settings screen lands on the first configured one, which renders `no-permission` in place
function FirstPermittedSection() {
  const first = useNavEntry("settings")?.screens[0]?.to ?? "/settings/general";
  return <Navigate to={first} replace />;
}
```

## 2. Section menu — grouped, sticky, a native select below 52rem

```tsx
// src/features/settings/SettingsLayout.tsx
export function Component() {
  const entry = useNavEntry("settings");        // NavItem after the permission filter (admin-shell)
  return (
    <div className="section-split">
      <div className="section-split-grid grid gap-8">
        <SectionMenu entry={entry} label="Settings sections" />
        <div className="min-w-0"><Outlet /></div>
      </div>
    </div>
  );
}

// src/components/layout/SectionMenu.tsx — the section menu of standards/navigation-ia.md §3
export function SectionMenu({ entry, label }: { entry: NavItem; label: string }) {
  const menu = useRef<HTMLElement>(null);
  useSmartSticky(menu);                                   // standards/admin-shell.md §Sticky rules
  const navigate = useNavigate();
  const { pathname } = useLocation();
  if (entry.screens.length < 2) return null;              // one screen left → no menu at all
  const groups = [...new Set(entry.screens.map((s) => s.group ?? ""))]      // config order kept
    .map((g) => ({ label: g, screens: entry.screens.filter((s) => (s.group ?? "") === g) }));
  return (
    <>
      <nav ref={menu} aria-label={label} className="section-menu self-start">
        {groups.map((g) => (
          <div key={g.label} role="group" aria-label={g.label} className="mb-6">
            <p aria-hidden className="px-3 text-xs font-medium text-fg-muted">{g.label}</p>
            <ul>{g.screens.map((s) => <li key={s.to}><NavLink to={s.to}>{s.label}</NavLink></li>)}</ul>
          </div>
        ))}
      </nav>
      <label className="section-select grid gap-1">
        <span className="text-sm font-medium">{label}</span>
        <select value={pathname} onChange={(e) => navigate(e.target.value)}>
          {groups.map((g) => (
            <optgroup key={g.label} label={g.label}>
              {g.screens.map((s) => <option key={s.to} value={s.to}>{s.label}</option>)}
            </optgroup>
          ))}
        </select>
      </label>
    </>
  );
}
```

```css
/* src/styles/globals.css — the menu sits beside the body from a 52rem container (navigation-ia §3) */
.section-split { container-type: inline-size; }
.section-split .section-menu { display: none; }
@container (min-width: 52rem) {
  .section-split-grid:has(> .section-menu) { grid-template-columns: minmax(0, 1fr) minmax(0, 3fr); }
  .section-split .section-menu { display: block; }
  .section-split .section-select { display: none; }
}
```

The menu is built from the permission-filtered config, so a group whose screens are all filtered out
never renders. `NavLink` marks the open section `aria-current="page"`; switching sections keeps focus on
the newly active row, entering Settings focuses the `h1`
([standards/navigation-ia.md](standards/navigation-ia.md) §3).

## 3. A section screen — annotated cards, one form, one Save

```ts
// src/features/settings/forms/site-settings.schema.ts — every setting ships a default
export const siteSettingsSchema = z.object({
  name: z.string().trim().min(2, "Enter the site name"),              // no default: set at create
  contactEmail: z.string().email("Enter an email address like name@example.com"), // set at create
  locale: z.string().default("{{PRIMARY_LOCALE}}"),
  timeZone: z.string().default("UTC"),
});
export type SiteSettings = z.infer<typeof siteSettingsSchema>;
```

```tsx
// src/features/settings/pages/GeneralSettingsPage.tsx
// FOCAL: the footer Save — the page's one primary. PATTERN: annotated cards, heading ⅓ | fields ⅔.
// RHYTHM: 48px between cards, 16px between fields; the footer bar sticks while the page is tall.
export function Component() {
  const settings = useQuery(settingsQueries.general());
  return (
    <PageShell title="General">                            {/* a section-menu screen: its own name */}
      <AsyncBoundary query={settings} skeleton={<PageSkeleton variant="form" fields={6} />}
        error={(retry) => <EmptyState variant="error-loading" onRetry={retry} />}>
        {(data) => <GeneralSettings data={data} />}
      </AsyncBoundary>
    </PageShell>
  );
}

function GeneralSettings({ data }: { data: GeneralSettingsDto }) {
  const form = useForm<SiteSettings>({ resolver: zodResolver(siteSettingsSchema), values: data.site,
    resetOptions: { keepDirtyValues: true } });        // a background refetch never overwrites typing
  const save = useMutation({ mutationFn: settingsApi.updateSite });   // no toast on this page
  const blocker = useBlocker(form.formState.isDirty);   // + beforeunload while dirty (forms-and-validation)
  const onSubmit = form.handleSubmit((values) =>
    save.mutateAsync(values)
      .then((saved) => { form.reset(saved); announce("General settings saved"); })
      .catch((err) => applyServerFieldErrors(err, form.setError)));
  return (
    <div className="space-y-12">
      <form id="general-settings" onSubmit={onSubmit} noValidate className="space-y-12">
        <SectionCard id="identity" layout="annotated" heading="Site identity"
          description="Shown in the browser tab, in emails and in search results.">
          <TextField control={form.control} name="name" label="Site name" />
          <TextField control={form.control} name="contactEmail" label="Contact email" type="email" />
        </SectionCard>
        <SectionCard id="regional" layout="annotated" heading="Regional format"
          description="How dates, numbers and money appear across the admin.">
          <SelectField control={form.control} name="locale" label="Default locale" options={LOCALES} />
          <SelectField control={form.control} name="timeZone" label="Time zone" options={TIME_ZONES} />
        </SectionCard>
      </form>
      <AutomationsCard values={data.automations} />
      <DangerZoneCard siteName={data.site.name} />
      <FooterBar status={save.isSuccess && !form.formState.isDirty    // sticky while the page is tall
        ? `Saved · ${formatTimestamp(save.data.updatedAt)}` : undefined}>
        <Button variant="secondary" onClick={() => form.reset()}>Cancel</Button>
        <Button type="submit" form="general-settings" variant="primary" loading={save.isPending}>Save</Button>
      </FooterBar>
      <ConfirmDialog open={blocker.state === "blocked"} title="Discard changes?" cancelLabel="Stay"
        confirmLabel="Discard" onConfirm={() => blocker.proceed?.()} onCancel={() => blocker.reset?.()} />
    </div>
  );
}
```

`SectionCard layout="annotated"` owns the ⅓ | ⅔ split and caps the field column at `--content-narrow`;
pages set no widths.

## 4. Switches autosave in their own card

```tsx
// imperative controls only: no Save button, status text inside the card (forms-and-validation §Autosave)
function AutomationsCard({ values }: { values: Automations }) {
  const form = useForm<Automations>({ values, resetOptions: { keepDirtyValues: true } });   // own state
  const save = useMutation({ mutationFn: settingsApi.patchAutomations,
    onSuccess: () => { form.reset(form.getValues()); announce("Automations saved"); },
    onError: () => form.reset(values) });                 // the switch flips back; the status says why
  const { dirtyFields } = form.formState;                 // read in render: subscribes RHF's proxy
  const commit = useDebouncedCallback(() =>               // 800 ms after the last change, dirty subset only
    save.mutate(pickDirty(form.getValues(), dirtyFields)), 800);
  useEffect(() => {
    const sub = form.watch((_, { type }) => { if (type === "change") commit(); });
    return () => sub.unsubscribe();
  }, [form, commit]);
  return (
    <SectionCard id="automations" layout="annotated" heading="Automations"
      description="Switches apply as soon as you change them.">
      <SwitchField control={form.control} name="weeklyReport" label="Weekly report to admins" />
      <SwitchField control={form.control} name="failureAlerts"
        label="Email the owner when a {{RESOURCE}} fails" />
      <AutosaveStatus mutation={save} />   {/* feature-local: spinner · "Saved · just now" · "Not saved" */}
    </SectionCard>
  );
}
```

## 5. Danger zone — last, marked, typed name

```tsx
function DangerZoneCard({ siteName }: { siteName: string }) {
  const [confirming, setConfirming] = useState(false);
  const remove = useDeleteSite();                          // success: close, then leave with `replace`
  return (
    <SectionCard id="danger" tone="danger" heading="Danger zone">
      <div className="flex items-center justify-between gap-4">
        <div>
          <p className="font-medium">Delete this site</p>
          <p className="text-sm text-fg-muted">
            Removes every page, {{RESOURCE}} and user. This cannot be undone.
          </p>
        </div>
        <Button variant="destructive" onClick={() => setConfirming(true)}>Delete site</Button>
      </div>
      <ConfirmDialog open={confirming} onOpenChange={setConfirming} tone="destructive"
        title="Delete this site?" description={`Type ${siteName} to confirm.`} typeToConfirm={siteName}
        confirmLabel="Delete site" busy={remove.isPending} onConfirm={() => remove.mutate()} />
    </SectionCard>
  );
}
```

<!-- IF:auth.enabled -->
## 6. Roles — hidden or read-only, never greyed out

- `useAccess({ action: "settings.update", view: "settings.read" })` returning `read-only` renders every
  value as text or a `readOnly` field, switches as "On" / "Off", and no footer bar or autosave.
- The Danger zone renders inside `<Can action="site.delete">`: hidden without it, never disabled.
- Menu rows, then empty groups, leave with their screens; one screen left removes the menu
  ([standards/role-simplification.md](standards/role-simplification.md) — the removal cascade).
<!-- /IF -->

## 7. Every state, rendered

| Surface | Condition | Render |
|---|---|---|
| Bare `/settings` | index route | `replace` to the first section this role may open |
| Section loading | `settings.isPending` | real title and menu; `PageSkeleton variant="form"` after the 200 ms guard |
| Load failed | `settings.isError` | full-page `error-loading` + Retry; the section menu stays usable |
| Invalid submit | schema errors | inline errors, the error summary from 2 errors, focus on the first; Save stays enabled |
| Saving | `save.isPending` | Save shows `loading` — its only lock; fields are never disabled |
| Saved | success, form pristine | "Saved · just now" beside Save + `announce()`; no toast |
| Unsaved, then another section | `isDirty` + navigation | "Discard changes?" — Stay / Discard; `beforeunload` guards reloads |
| Switch changed | autosave | one PATCH of the changed switches 800 ms after the last change; status line in the card |
| Switch save failed | PATCH error | the switch flips back; the card's status line says it was not saved |
| Delete site | Danger zone | typed-name `ConfirmDialog`; confirm `loading`, dialog close-locked while pending |
| Container < 52rem | container query | the menu becomes the grouped `<select>` above the section |

## Anti-patterns

- Settings screens as top-level sidebar rows; profile, theme or password inside the Settings hub.
- `disabled={!isDirty}` or `disabled={!isValid}` on Save; a Save in every card; a header primary as well.
- `toast.success(` after a settings save — the inline "Saved · …" plus `announce()` carry it.
- A text field in the autosave card; a switch inside the explicit `<form>`.
- `.optional()` without `.default(` in `forms/*settings*.schema.ts`.
- A card after the Danger zone; `window.confirm(`; a delete without the typed name.
- `disabled` on a section-menu row for a role — the row is hidden.
- A hub page for Settings, or tabs for its 8 sections — the grouped menu is its overview.

## Why this reads human-designed

- **Two tempos, chosen on purpose.** Text fields wait for one Save; switches take effect at once, and
  each card says which kind it is.
- **Feedback where the eye is.** "Saved · just now" sits beside the button just pressed; a failed switch
  explains itself inside its own card.
- **Every role sees a finished page.** The menu shrinks, empty groups vanish, view-only values read as
  text — nothing is greyed out.
- **Danger has a place and a price.** Last, marked, one sentence of consequence, then the typed name.
- **Defaults do the work.** Every setting ships one, so a new site runs before anyone opens this page.

## Sources

Saving and defaults — [Primer saving](https://primer.style/product/ui-patterns/saving/) ·
[NN/g the power of defaults](https://www.nngroup.com/articles/the-power-of-defaults/).
Danger zone — [GitHub Docs: deleting a repository](https://docs.github.com/en/repositories/creating-and-managing-repositories/deleting-a-repository) ·
[NN/g confirmation dialogs](https://www.nngroup.com/articles/confirmation-dialog/).
Layout and roles — [Polaris section](https://shopify.dev/docs/api/app-home/latest/web-components/layout-and-structure/section) ·
[NN/g local navigation](https://www.nngroup.com/articles/local-navigation/) ·
[Cloudscape disabled and read-only states](https://cloudscape.design/patterns/general/disabled-and-read-only-states/).

See also: [standards/navigation-ia.md](standards/navigation-ia.md) ·
[standards/page-anatomy.md](standards/page-anatomy.md) ·
[standards/forms-and-validation.md](standards/forms-and-validation.md) ·
[standards/role-simplification.md](standards/role-simplification.md) ·
[standards/admin-ux-conventions.md](standards/admin-ux-conventions.md) ·
[examples/admin-hub-page.md](examples/admin-hub-page.md)
