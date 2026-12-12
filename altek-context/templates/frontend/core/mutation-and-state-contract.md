# Mutation & State Contract

The single contract that kills the "Saving… and then the button stays disabled"
bug and every mutation-feedback inconsistency.

## 1. Single pending source

HARD RULE: `mutation.isPending` (TanStack Query `useMutation`) is the ONLY owner
of "is this running". No second source exists.

- **FORBIDDEN:** `const [saving, setSaving] = useState(false)` alongside a
  mutation — two sources drift; the flag sticks on error or early return.
- **FORBIDDEN:** flipping the button label (`{isPending ? "Saving…" : "Save"}`)
  — layout shift + inconsistent copy. Label stays fixed; spinner via `loading`.
- **CORRECT:** `<Button loading={mutation.isPending}>Save</Button>`.

Form dirty/valid state belongs to RHF `formState`; async pending belongs to the
mutation. Submit state is `mutation.isPending`, never `formState.isSubmitting`
([standards/forms-and-validation.md](standards/forms-and-validation.md)).

## 2. Four simultaneous effects while pending

| Effect | What | Where |
|--------|------|-------|
| Button spinner | `Button loading={isPending}` (focusable `aria-disabled` lock + fixed label — [component-system.md](standards/component-system.md)) | submit/save/delete button |
| Body dim | `ContentDim`: opacity + `pointer-events-none` + `aria-busy` | form / list / drawer body |
| Close lock | `Modal`/`Drawer` `busy={isPending}` — Esc/overlay do not close while pending | modal / drawer |
| Settle feedback | `toast.success` / `toast.error` (subject + verb) via `@/lib/utils/toast` | onSuccess / onError |

Standardize all four in one `useResourceMutation`-style hook taking
`successMessage`, `errorFallback`, `invalidateKeys`, `onSuccess` (close/reset),
`onError` (`setError` binding). Form fields are NOT disabled during submit — the
dim suffices, and on error the inputs remain untouched.

## 3. Optimistic UI — 4-step contract

HARD RULE: never optimistic: operations that move money, change stock or an order's state, change a cart total, or touch a host, a lock, a secret or a role. A row that later fails leaves someone believing a refund was issued. Feedback is the button's pending state; on success close, toast, refetch. Versioned rows, drafts and response rules: [standards/versioned-writes.md](standards/versioned-writes.md). Double press and refusals: [standards/write-safety.md](standards/write-safety.md).

For fast actions with predictable results (toggle, delete, reorder, star): show
no loading; the UI updates instantly.

1. **onMutate** — `cancelQueries` for affected keys, snapshot, patch the cache.
2. **onError** — rollback from snapshot + `toast.error`.
3. **onSettled** — `invalidateQueries` to verify in the background.
4. While optimistic is active: `refetchType: "none"` — no UI jump; the
   invalidation confirms silently.

```tsx
// features/{{DOMAIN_A}}/queries.ts exports a queryOptions() factory per domain.
const listKey = {{DOMAIN_A}}Queries.list(filters).queryKey;

const toggle = useMutation({
  mutationFn: toggleActive,
  onMutate: async (vars) => {
    await queryClient.cancelQueries({ queryKey: listKey });
    const prev = queryClient.getQueryData(listKey);
    queryClient.setQueryData(listKey, (old) => patchRow(old, vars));
    return { prev };
  },
  onError: (_err, _vars, ctx) => {
    queryClient.setQueryData(listKey, ctx?.prev);
    toast.error("Could not update {{RESOURCE}}");
  },
  onSettled: () =>
    queryClient.invalidateQueries({ queryKey: listKey, refetchType: "none" }),
});
```

**Optimistic without rollback is forbidden** — on error the UI lies.
Uncertain or long operations (report generation, bulk import) are never
optimistic; they show pending UI.

### queryOptions-aware invalidation

Keys come from the domain's `queryOptions()` factory, never hand-typed inline:

```tsx
// Narrow: the one visible list
queryClient.invalidateQueries({ queryKey: {{DOMAIN_A}}Queries.list(filters).queryKey });
// Prefix: every list of the domain (keys are array, domain-first)
queryClient.invalidateQueries({ queryKey: {{DOMAIN_A}}Queries.lists() });
```

HARD RULE: no keyless/global `invalidateQueries()` after a mutation.

## 3b. Close-then-sync

HARD RULE (perceived-speed contract): **the user never waits for a refetch.**
A successful mutation inside a drawer/dialog flows as:

1. `mutationFn` resolves → `onSuccess` closes the surface **immediately**
   (`onClose()`) + fires the toast. Closing is never coupled to a refetch.
2. The list is already updated before the user sees the close: either by
   **optimistic patch** (preferred — toggle/delete/status change) or by writing
   the server's returned record into the cache with `setQueryData`.
3. `invalidateQueries` verifies **in the background** (`refetchType: "none"`
   while optimistic is active — no jump, data confirmed silently).

**FORBIDDEN:**

- `await refetchQueries(...)` before `onClose()` in `onSuccess` — the user waits
  a server round-trip; the panel feels slow.
- Coupling close to `isFetching`.
- Closing without an optimistic patch and dropping the list into a full-page
  skeleton — list rows are preserved; the update shows via shimmer/row flash.

Layer separation: **what the user sees** comes from the optimistic cache;
**correctness** comes from the background invalidate. Both run together
(Instant + Honest simultaneously).

## 4. React 19 `useOptimistic` positioning

`useOptimistic` is **view-layer sugar only** — an ephemeral echo for local view
state (e.g. a just-sent chat message rendered in the thread before the server
acks). It never replaces the Query-cache 4-step contract above.

HARD RULE: never both patterns on one mutation — data in the Query cache uses
the 4-step contract; purely local view state may use `useOptimistic`. Pick one.

## 5. View-state mutations (filter / sort / page)

Filter, sort, and page changes mutate view state → the same honesty rule
applies: the surface shows a fresh skeleton or an `isFetching` dim.
`placeholderData: keepPreviousPage(...)` ([standards/data-fetching.md](standards/data-fetching.md)) keeps
rows for pagination steps only; keeping them across filter changes on analytics surfaces is
FORBIDDEN — showing old numbers under a new filter is a lie ([standards/loading-and-skeleton.md](standards/loading-and-skeleton.md)).

## 6. Bulk actions

- One orchestrating mutation over N items — never N unmanaged parallel mutations.
- Progress via a single updating toast (`toast.loading` with a stable id):
  "3/12 processed". The trigger button stays `loading` for the whole run.
- Partial failure → settle summary toast: "9 archived, 3 failed" + a
  retry-failed action; failed rows remain selected.
- Invalidate ONCE at the end, never per item.

## 7. Destructive actions

- `ConfirmDialog` mandatory (delete/reset); its confirm button also takes
  `loading={isPending}`; the dialog cannot close while pending.
- Double-confirm forbidden — one confirm is enough.
- If the action is reversible, prefer an "Undo" action on the toast.

## 8. Post-mutation sync

- Narrow `invalidateQueries` prefixes from the factory (§3); nothing keyless.
- If the deleted record is open in a detail surface: close it + clear the URL
  params (`?panel=…&id=…`).
- List-row success feedback: brief tone flash (~600ms).

## Anti-patterns

- `useState<saving>` next to a mutation; text-flip button.
- Awaiting a refetch in `onSuccess` before closing (close-then-sync violation).
- Pending modal without the `busy` lock (closes by accident, work left hanging).
- Optimistic patch without rollback.
- No toast in `onSuccess` (the user cannot tell the operation finished).
- No invalidation after a mutation (list goes stale).
- No spam-click guard (`mutate` must be a no-op while `isPending`).
- `useOptimistic` AND an onMutate cache patch on the same mutation.
- Hand-typed query-key arrays beside an existing `queryOptions()` factory.
- Per-item toasts in a bulk action (12 stacked toasts instead of one progress).

See also: [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[standards/notification-and-feedback.md](standards/notification-and-feedback.md) ·
[standards/forms-and-validation.md](standards/forms-and-validation.md) ·
[standards/data-fetching.md](standards/data-fetching.md)
