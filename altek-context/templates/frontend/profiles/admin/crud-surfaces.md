# CRUD Surfaces

How every {{PROJECT_NAME}} admin resource is created, edited, and deleted. One
decision table, one factory pair, one URL contract — never bespoke CRUD wiring
per feature.

## Surface decision table

| Situation | Surface | Notes |
|---|---|---|
| 1 editable field (status, name, flag) | Inline edit in the table cell | Optimistic + undo toast — see [standards/data-table-standard.md](standards/data-table-standard.md) |
| Standard form (2–12 fields) | **Drawer**, right side, ≤2/3 viewport width | The DEFAULT. List stays visible behind it |
| Short confirm-style create (≤3 fields, e.g. "New folder") | Modal | Centered, no scroll; anything longer graduates to Drawer |
| >12 fields, or a multi-entity form, groups independent of each other | Full-page **Editor** ([standards/page-types.md](standards/page-types.md)) | No `Stepper`; ≤ 5 field groups; outline per §Long edit pages |
| Later steps depend on earlier answers, or > 5 field groups | Full-page **Wizard** + `Stepper` | Create only — never to edit a record; see [examples/wizard-flow.md](examples/wizard-flow.md) |

HARD RULE: Drawer is the default CRUD surface. Modal or full page must meet the
table's criteria — never preference.

## Factory components: `ResourceDrawer` / `ResourceDialog`

Mounting, closing and the discard guard: [standards/drawer-lifecycle.md](standards/drawer-lifecycle.md).

One generic pair in `src/components/data/` drives all create/edit surfaces. A
feature supplies data, not chrome:

```tsx
// features/{{RESOURCES}}/components/{{RESOURCE}}-drawer.tsx
interface ResourceDrawerProps<S extends z.ZodType> {
  mode: "create" | "edit";               // one component, both modes
  open: boolean;                          // overlay animates via `open` prop
  schema: S;                              // from features/{{RESOURCES}}/forms/*.schema.ts
  defaultValues: DefaultValues<z.infer<S>>; // create: statics · edit: detail query data
  mutationFn: (values: z.infer<S>) => Promise<{{RESOURCE_CLASS}}Dto>;
  renderFields: (form: UseFormReturn<z.infer<S>>) => ReactNode;
  title: string;                          // "New {{RESOURCE}}" / "Edit {{RESOURCE}}"
}
```

The factory owns: RHF setup (`zodResolver(schema)`), submit via `useMutation`,
`Drawer(side, resetKey, busy)` wiring, footer buttons (`Button loading={mutation.isPending}`),
server field errors → `setError` — per [standards/forms-and-validation.md](standards/forms-and-validation.md).

- Create vs edit reuse: same component, same `renderFields`; only `defaultValues`,
  `mutationFn`, and `title` differ. Two thin wrappers per feature, zero duplicated forms.
- Edit mode renders `PageSkeleton variant="form" fields={n}` until the detail query
  resolves — never a form seeded with `undefined`.
- `ResourceDialog` is the Modal twin with the identical prop contract.

HARD RULE: `mutation.isPending` is the only pending source and the Drawer `busy`
prop locks close while pending — contract in
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md).

## Drawer URL contract

Panel state lives in searchParams, never in `useState`:

```
/{{RESOURCES}}?panel=create
/{{RESOURCES}}?panel=edit&id={{RESOURCE}}_123
/{{RESOURCES}}?panel=detail&id={{RESOURCE}}_123
```

- Refresh restores the open panel (id → detail query → form).
- Browser Back closes the panel (open = push, close = replace-strip of the params).
- Deep links are shareable; invalid `id` → close panel + error toast.

HARD RULE: a Drawer opened by local state only (`const [open, setOpen] = useState`)
is a defect on list pages — it dies on refresh and breaks Back.

## Stale data in detail/edit drawers

Reopening a drawer must never flash the previous record. The 3-layer protection
(keyed remount via `resetKey`, `staleTime: 0` + `refetchOnMount: "always"` +
`removeQueries` on close, render guard) is normative in
[standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) — apply it to every
detail and edit drawer without exception.

## Save flow: close-then-sync

On success the surface closes IMMEDIATELY; the list is patched optimistically;
invalidation runs in the background (`refetchType: "none"` pattern). The user
never watches a refetch through an open drawer. Normative home:
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md).

## Delete flows

Which dialog an action needs, reasons, corrections and the record action matrix: [standards/critical-actions.md](standards/critical-actions.md). Trash views: [standards/trash-and-restore.md](standards/trash-and-restore.md). An undo toast only with no cascade and no audit meaning.

| Delete kind | Flow |
|---|---|
| Soft-delete (restorable) | No dialog. Delete immediately, optimistic list removal, undo toast (5s) that restores on click |
| Hard delete, single record | `ConfirmDialog` destructive tone: danger icon, consequence sentence, verb button "Delete {{RESOURCE}}" (never "OK") |
| Cascade delete (children/relations die too) | `ConfirmDialog` + type-name-to-confirm: user types the resource name into an input; delete button disabled until exact match; dialog lists what gets deleted with counts |

- Delete button inside the dialog uses `loading={mutation.isPending}`; the dialog
  closes on success (close-then-sync), then toast "{{RESOURCE_CLASS}} deleted".
- Bulk delete from row selection follows the same tiers, with the selected count
  in the confirmation copy ("Delete 14 {{RESOURCES}}?").

HARD RULE: destructive `ConfirmDialog` never has the destructive action as the
default-focused button — focus lands on Cancel.

## A record with child collections

No "create it first" wall: every tab works on a new record. One Create validates the whole draft, POSTs the parent, then runs
each child write from the created record, one after another, never `Promise.all`: each success bumps `version`, so a parallel pair
answers 409. A step that fails after the POST opens the created record with the unsaved part carried in navigation state (cleared
from history at once), dirty, so Save retries exactly that. A lookup the form needs is created in place in a small dialog and
selected. An owner refused the first such editor: a 6 300 px page, 36 inputs in a price grid, about 49 actions for a minimal record.
When no child is ever addressed alone, keep the children as columns of the record instead: one POST, one PATCH.

## Long edit pages: "On this page"

A full-page editor taller than 1.5 screens with 3+ sections gets an outline of its sections —
measured, not counted (a form that fits a desktop runs to three phone screens).

| Width | Where | Behaviour |
|---|---|---|
| side column present | first block of the side column: a `nav` of links | marks the section in view (`aria-current="location"`); an error count per section |
| narrower | one sticky row above the form: label + native `<select>` | names the section in view; parts of a section sit under an `optgroup` |

- Scroll-spy by position against a reading line near the top of the scroller; the last section
  at the very bottom.
- A jump scrolls the section to the top (`scroll-margin-top` clears the sticky row), focuses it
  (`tabIndex={-1}`) and pins the mark until the user scrolls again after the jump has landed —
  a short last section never reaches the reading line. Reduced motion → instant.
- Keep the side column short (outline, publishing, a one-line record note) so the smart-sticky
  column fits the screen ([standards/admin-shell.md](standards/admin-shell.md) §Sticky rules).

<!-- IF:auth.enabled -->
## Permission-gated actions

Hidden vs read-only vs disabled-with-reason per action, and a `?panel=` deep link without permission
(the panel shows `no-permission`; the form never mounts), are normative in
[standards/role-simplification.md](standards/role-simplification.md) §1, §2 and §6.
<!-- /IF -->

## Anti-patterns

- `useState(saving)` / `formState.isSubmitting` as pending source — grep for both.
- `{open && <Drawer/>}` conditional mount — kills the exit animation; use the `open` prop.
- Panel/drawer open state in component state on a list page (breaks refresh + Back).
- A second bespoke edit form for the same resource instead of reusing the factory in `mode="edit"`.
- `window.confirm()` anywhere — `ConfirmDialog` is the only confirm surface.
- Awaiting `invalidateQueries` before closing the drawer (violates close-then-sync).
- Cascade delete behind a plain two-button confirm — type-name-to-confirm is mandatory.
- An outline on an editor that fits the screen; a record card of ids and version numbers.

See also: [standards/data-table-standard.md](standards/data-table-standard.md) ·
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) ·
[standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[standards/forms-and-validation.md](standards/forms-and-validation.md) ·
[standards/admin-ux-conventions.md](standards/admin-ux-conventions.md) ·
[standards/page-types.md](standards/page-types.md) · [standards/page-anatomy.md](standards/page-anatomy.md) ·
[examples/admin-users-page.md](examples/admin-users-page.md) · [examples/admin-record-page.md](examples/admin-record-page.md)
