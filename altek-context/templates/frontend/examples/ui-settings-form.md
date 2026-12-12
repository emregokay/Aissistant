# Example: Settings Form (ui profile)

Reference implementation of the {{PROJECT_NAME}} account settings page. Normative rules
live in `standards/forms-and-validation.md` and `standards/mutation-and-state-contract.md`
— this file shows how they compose across autosave and explicit-submit surfaces.

## Page anatomy

| Tab (`?tab=`) | Save model | Demonstrates |
|---|---|---|
| `profile` (default) | Autosave, 800ms debounce | "Saved · just now" status · async username check · avatar upload |
| `security` | Explicit submit | Unsaved-guard · password change with reauth |
| `danger` | Confirm-gated | Type-to-confirm account deletion |

## Tabs in the URL

```tsx
// src/features/settings/pages/SettingsPage.tsx
import { useSearchParams } from "react-router";
import { AsyncBoundary, PageSkeleton } from "@/components/feedback";

const TABS = ["profile", "security", "danger"] as const;
type Tab = (typeof TABS)[number];

export function SettingsPage() {
  const [params, setParams] = useSearchParams();
  const raw = params.get("tab") as Tab | null;
  const tab: Tab = raw && TABS.includes(raw) ? raw : "profile";
  const profileQuery = useQuery(settingsQueries.profile());

  return (
    <AsyncBoundary query={profileQuery} skeleton={<PageSkeleton variant="form" fields={6} />}>
      {(profile) => (
        <Tabs value={tab} onValueChange={(t) => setParams((p) => { p.set("tab", t); return p; }, { replace: true })}>
          {/* TabsList + one TabsContent per tab */}
        </Tabs>
      )}
    </AsyncBoundary>
  );
}
```

Tabs are shareable/refresh-safe URLs. The page renders `PageSkeleton` until the profile
query resolves — no tab panel ever mounts on undefined data (`standards/loading-and-skeleton.md`).

## Profile tab — autosave (800ms debounce)

```tsx
// src/features/settings/components/profile-tab.tsx
const form = useForm<ProfileInput>({ resolver: zodResolver(profileSchema), values: profile });
const save = useMutation({
  mutationFn: settingsApi.updateProfile,
  onMutate: async (patch) => { /* cancelQueries + snapshot + patch cache (4-step optimistic) */ },
  onError: (_e, _p, ctx) => { rollback(ctx); toast.error("Couldn't save changes"); },
  onSuccess: () => setLastSaved(Date.now()),
  onSettled: () => qc.invalidateQueries({ queryKey: settingsKeys.profile() }),
});
const debouncedSave = useDebouncedCallback(form.handleSubmit((v) => save.mutate(v)), 800);
useEffect(() => {
  const sub = form.watch(() => debouncedSave());
  return () => sub.unsubscribe();
}, [form, debouncedSave]);
```

```tsx
function SaveStatus({ isPending, lastSaved }: { isPending: boolean; lastSaved?: number }) {
  if (isPending) return <span className="text-xs text-muted"><Loader2 size={14} className="animate-spin" /> Saving…</span>;
  if (lastSaved) return <span role="status" className="text-xs text-muted">Saved · {relTime(lastSaved)}</span>; // "just now" under 10s
  return null;
}
```

HARD RULE: `save.isPending` is the only pending source — no `useState(saving)`, and the
debounce timer is not a loading state.

## Async username uniqueness

```tsx
const username = useDebouncedValue(form.watch("username"), 400);
const availability = useQuery({
  ...settingsQueries.usernameAvailable(username), // queryFn receives { signal } — stale checks abort
  enabled: /^[a-z0-9-]{3,24}$/.test(username) && username !== profile.username,
});
useEffect(() => {
  if (availability.data?.available === false)
    form.setError("username", { type: "server", message: "That username is taken" });
}, [availability.data, form]);
```

The field suffix shows a 14px spinner while `availability.isFetching`; a server 409 on
save also lands via `setError` — the same message slot, never a toast-only error.

## Avatar — FileUpload with crop + optimistic preview

```tsx
<FileUpload
  accept="image/png,image/jpeg,image/webp" maxSize={5 * 1024 * 1024}
  crop={{ aspect: 1, shape: "round" }} // crop Modal opens before upload starts
  progress={avatar.progress}           // determinate bar during upload
  onUpload={(file) => avatar.mutate(file)}
/>
```

`onMutate` swaps the avatar in cache to `URL.createObjectURL(file)` — the new face appears
instantly. `onError` rolls back + toasts; `onSettled` invalidates and revokes the object URL.

<!-- IF:auth.enabled -->
## Security tab — explicit submit, unsaved-guard, reauth

Password change is a dangerous action: submit opens the reauth dialog
(`standards/auth-and-security.md`); the mutation runs only after fresh credentials.

```tsx
const changePassword = useMutation({
  mutationFn: settingsApi.changePassword, // carries the short-lived reauth token
  onSuccess: () => { setReauthOpen(false); securityForm.reset(); toast.success("Password updated"); },
  onError: (e) => applyServerFieldErrors(e, securityForm.setError),
});

const blocker = useBlocker(securityForm.formState.isDirty); // covers ?tab= switches too — they are navigations
{blocker.state === "blocked" && (
  <ConfirmDialog open title="Discard password changes?" tone="destructive"
    confirmLabel="Discard" onConfirm={blocker.proceed} onCancel={blocker.reset} />
)}
```

A `beforeunload` listener (registered only while dirty) guards hard reloads. On success
the reauth Modal closes immediately — close-then-sync, the user never watches a refetch.
<!-- /IF -->

## Danger zone — type-to-confirm deletion

```tsx
<ConfirmDialog
  open={deleteOpen} tone="destructive"
  title="Delete account"
  description="Permanently deletes your account and all {{RESOURCES}}. This cannot be undone."
  typeToConfirm={profile.username} // confirm stays disabled until the input matches exactly
  confirmLabel="Delete my account"
  busy={deleteAccount.isPending}   // close-locked while pending
  onConfirm={() => deleteAccount.mutate()}
/>
```

`onSuccess`: sign out, `navigate("/goodbye", { replace: true })`. No optimistic path —
deletion is never optimistic.

## The 4-effect contract on this page

Every mutation shows all four effects; autosave maps them to ambient equivalents:

| Effect | Explicit submit (security/danger) | Autosave (profile) |
|---|---|---|
| Button spinner | `Button loading` on submit, fixed label | Field-row spinner replaces "Saved" badge |
| ContentDim | Form body dims while pending | The saving field group only |
| Busy close-lock | Reauth Modal / ConfirmDialog `busy` | Tab switch blocked while `save.isPending` |
| Toast on settle | Success + error toasts | Error toast only — success is "Saved · just now" (`standards/notification-and-feedback.md`) |

## Why this reads human-designed

Ties to `standards/design-craft.md`:

- **Save model matches stakes** — low-risk profile fields autosave silently; passwords and
  deletion demand ceremony (submit, reauth, type-to-confirm). One page, two tempos, chosen
  deliberately.
- **Status lives where the eye is** — "Saved · just now" sits beside the field that
  changed, not in a global toast that yanks attention to a corner.
- **Nothing lies** — optimistic avatar rolls back on failure; the username error arrives
  in the field's own error slot; the delete button never pretends to be undoable.
- **Guard rails feel authored** — the unsaved-guard fires only on the one tab where losing
  input hurts, instead of a blanket "are you sure?" on every navigation.
- **URLs are honest state** — `?tab=security` restores exactly what was on screen; a
  support agent can send a user a direct link.

See also: `standards/forms-and-validation.md` · `standards/mutation-and-state-contract.md` ·
`standards/loading-and-skeleton.md` · `standards/notification-and-feedback.md` ·
`standards/routing-and-navigation.md` · `standards/auth-and-security.md` ·
`examples/wizard-flow.md`
