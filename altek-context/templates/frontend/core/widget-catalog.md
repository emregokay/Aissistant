# Widget Catalog — Rich Component Contracts

Normative contracts for the rich widgets in the canonical catalog
([standards/component-system.md](standards/component-system.md)): props, states
(loading / empty / error), a11y, motion. Shared invariants — linked, never restated:
async states obey [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md)
(200ms delay guard; skeleton mirrors real layout); writes obey
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md)
(`mutation.isPending` only; optimistic 4-step with rollback); motion uses tokens +
`useMotionSafe`; overlays animate via the `open` prop ([standards/motion-system.md](standards/motion-system.md)).

## 1. CommandPalette

`cmdk` inside the Modal overlay. Global shortcut ⌘K / Ctrl+K, registered once in the app shell.

```ts
type Command = {
  id: string; label: string;
  group: "navigation" | "actions" | "search";
  icon?: LucideIcon; shortcut?: string; // e.g. "g s"
  keywords?: string[]; permission?: string;
  perform: () => void;
};
```

- Group render order fixed: **Recents → Navigation → Actions → Search**. Recents = last 5 executed command ids (`cmdk:recents` in localStorage), shown while input is empty.
<!-- IF:auth.rbac -->
- Permission-gated: commands whose `permission` the user lacks are **filtered out** —
  never rendered disabled (an admin palette must not leak capability names).
<!-- /IF -->
- States: async search group → 3 skeleton rows (`SkLine` at option height); no matches → inline `no-results` row with hint text. Never an empty silent list.
- A11y: cmdk provides combobox/listbox semantics; input labelled "Command menu"; Esc closes; focus returns to the trigger.
- Motion: modal contract (fade + scale from 0.98, `base`). List filtering is instant — never animate row reflow while typing.

## 2. Combobox (async select)

Props: `value`, `onChange`, `queryOptions` (factory per
[standards/data-fetching.md](standards/data-fetching.md)), `placeholder`, `creatable?`, `multiple?`.

```tsx
const debounced = useDebouncedValue(term, 250);
const options = useQuery({ ...optionQueries.search(debounced),
  enabled: debounced.length >= 2,
  placeholderData: keepPreviousData }); // list never flashes empty between keystrokes
```

- HARD RULE: the search query fires only after a 250ms debounce AND ≥2 typed characters. Below the threshold render a hint row ("Type 2+ characters to search").
- Loading: 3 skeleton option rows at real option height — never a spinner-only dropdown.
- No results: `no-results` row; when `creatable`, append a `Create "{term}"` row that runs the create mutation and optimistically inserts + selects the new option.
- Virtualize the list at >50 options (§9).
- A11y: `role="combobox"` + `aria-expanded` + `aria-activedescendant`; selection changes announced via the global live region.
- Motion: popover scales from the trigger (`fast`); reduced motion → instant open.

## 3. TagInput

Props: `value: string[]`, `onChange`, `suggestions?`, `maxTags?`, `validateTag?` (Zod refinement).

- Enter or comma commits a tag; Backspace on an empty input removes the last tag; paste splits on comma / newline / tab and commits each valid part.
- Field traps of every widget here: [standards/field-behaviours.md](standards/field-behaviours.md). A duplicate is said in a sentence, never swallowed. At `maxTags`: input disabled + hint "Max {maxTags} tags".
- Suggestions dropdown reuses the Combobox contract (§2) including debounce and skeletons.
- A11y: each chip's remove control is a button labelled "Remove {tag}"; add/remove announced politely.

## 4. DatePicker & DateRangePicker

Props: `value`, `onChange`, `min?`, `max?`, `presets?`; range value is `{ from, to }`.

- Presets column on the left: **Today · Last 7 days · Last 30 days · Custom** (default set; projects may extend, never remove Custom).
- HARD RULE: `value` is a `YYYY-MM-DD` string (range `{ from, to }`, both inclusive); a date-time field emits a UTC ISO instant built from the local day + time.
  Never locale-formatted strings. Encoding, today and display: [standards/i18n.md](standards/i18n.md) §Dates.
- Range: two-month grid on desktop; single month inside a `Sheet` on mobile.
- A11y: calendar is a grid with roving focus — arrows move by day, PageUp/PageDown by month, Home/End to week bounds; today and selection announced.
- Dates outside `min`/`max` render `aria-disabled`, not removed from the grid. Cleared value → placeholder "Select dates", never an invented default range.
- Motion: popover scale (`fast`); month transition slides 150ms; reduced motion → instant.

## 5. FileUpload

Props: `accept`, `maxSizeMB`, `multiple?`, `maxFiles?`, `onUpload(file, onProgress)`, `value` / `onChange`.

- Zone: drag-drop + click-to-browse; the zone is a real button (keyboard opens the picker); drag-over highlights with border/surface tokens.
- HARD RULE: validate type and size BEFORE any upload starts. Invalid files get a per-file error row with the reason; valid files proceed independently.
- Per-file row: optimistic thumbnail (`URL.createObjectURL`, revoked on unmount), name,
  size, progress bar, cancel. On failure → per-file **Retry** (re-uploads only that
  file). Success: progress resolves to a check; thumbnail swaps to the server URL.
- A11y: `role="progressbar"` + `aria-valuenow` per file; completion and failure announced.
- Motion: rows enter with height + fade (`base`). Progress-width updates are state, not decoration — they persist under reduced motion.

## 6. Rich text (TipTap)

`RichTextField` wraps TipTap and conforms to the form-field contract
([standards/forms-and-validation.md](standards/forms-and-validation.md)).

- Toolbar allowlist (default): bold, italic, link, bulleted list, numbered list, H2, H3, blockquote, undo/redo. Anything beyond it is a product decision recorded here.
- Sanitization: server sanitizes on write; client sanitizes on render with an allowlist mirroring the toolbar exactly — tags/attributes outside it are stripped.
- HARD RULE: `dangerouslySetInnerHTML` only ever receives sanitized output. No exceptions.
- Paste-from-Word cleanup: strip `mso-*` styles, `class`/`style` attributes, `<o:p>` tags,
  HTML comments, empty spans; normalize `<b>/<i>` → `<strong>/<em>`. ⌘⇧V pastes plain text.
- States: editor skeleton = toolbar ghost + 3 `SkLine`; read-only rendering uses the same token-driven typography styles as the editor.
- A11y: toolbar is `role="toolbar"` with arrow-key roving focus; toggle buttons expose `aria-pressed`; editor is labelled by the field label.

## 7. Drag & drop (dnd-kit)

Use dnd-kit for every reorder/kanban/sortable surface. Native HTML5 DnD is forbidden — no keyboard or touch story.

- Keyboard: Space/Enter lifts → arrows move → Space drops → Esc cancels (dnd-kit keyboard sensor). Provide `announcements`: "Picked up X", "X moved over Y", "X dropped".
- Visuals: lifted item in `DragOverlay` (scale 1.02, `--shadow-2`); source slot becomes a
  drop-preview ghost (dashed border, `--surface-2`); on drop the item settles with
  `spring.gentle`. Reduced motion: no scale, no spring — the item snaps into place.
- Touch: activation constraint 8px movement or 150ms hold, so lists still scroll.
- Persisting order is a mutation: optimistic reorder + rollback per the mutation contract.

## 8. Infinite scroll vs pagination

| Surface | Pattern |
|---|---|
| Admin tables, anything with totals, export, shareable URL state | **Pagination** — {{DEFAULT_PAGE_SIZE}}/page, state in searchParams |
| Feeds, activity streams, chat history, media galleries | **Infinite** — `useInfiniteQuery` |

- HARD RULE: infinite scroll on admin data tables is forbidden.
- Mechanics: `IntersectionObserver` sentinel with `rootMargin: "400px"` fetches the next
  page early; `isFetchingNextPage` → 3 skeleton items appended (real item layout); scroll
  position restored on back-navigation from cache.
- Always render a "Load more" button at the list end too — the keyboard and screen-reader
  path, and the fallback when the observer fails. Announce "Loaded N more items" politely after each page.

## 9. Virtualization

- HARD RULE: >100 rows in a table/list or >50 options in any picker → TanStack Virtual
  is mandatory. Do not virtualize below the thresholds — complexity without payoff.
- Fixed `estimateSize` per row (measured once from the real row), `overscan: 8`. Skeleton
  rows render at the real row height and column widths so the swap is CLS-free.
- Virtualized listboxes keep `aria-setsize` / `aria-posinset` for true counts.

## 10. NotificationCenter

Bell `IconButton` in the shell header + unread badge (caps at "99+"; `aria-label="Notifications, {n} unread"`).

- Popover list grouped **Today / Earlier**; item = icon, title, relative time, unread dot; clicking deep-links to the subject and marks read optimistically.
- **Mark all read**: optimistic — badge drops to 0 instantly; rollback + error toast on failure.
- Persistence rule: **toast = ephemeral** (result of the user's own just-now action);
  **center = persistent** (async jobs, system events, other actors — anything the user
  could miss). One event may do both: a finished export toasts if the user is present AND lands in the center.
- Data: list query `staleTime: 60s`.
<!-- IF:modules.realtime -->
- Live updates push over the socket per [standards/realtime.md](standards/realtime.md); polling is the reconnect fallback only.
<!-- /IF -->
- States: popover skeleton = 4 ghost rows; empty → `EmptyState no-data` ("You're all caught up"); load failure → `error-loading` with retry.
- Motion: popover contract; new item enters with fade + 8px slide (`base`); badge pulses ONCE with `spring.snappy` — infinite pulse forbidden.

## 11. Onboarding Tour

Spotlight overlay masking the target element (box-shadow cutout), step card anchored to it.

- HARD RULE: max 5 steps per tour. Each step: target ref, title, body ≤2 sentences, Back/Next, step dots, and an always-visible "Skip tour".
- Dismiss-forever: completing or skipping persists `tour:{id}:dismissed` (localStorage,
  mirrored to the user profile when the API supports it). A dismissed tour never
  reappears — no exceptions, no "remind me later" resurrection.
- Triggering: first visit after the feature ships; never auto-start two tours in one session; never start while a mutation is pending or an overlay is open.
- A11y: focus moves into the step card; Esc skips; "Step 2 of 5" announced; target text keeps AA contrast against the scrim.
- Motion: spotlight travels between targets with `spring.gentle`; card fades + scales; reduced motion → instant reposition, no pulse.

## 12. Undo toast (destructive actions)

For recoverable destructives with no cascade and no audit meaning. Anything that cascades or is on record uses a typed confirm and a trash. A 5-second undo window.

1. Optimistically remove the item from the cache (mutation 4-step).
2. Toast "{Subject} deleted" with an **Undo** action; window = 5s. Hover or focus pauses the countdown.
3. Undo → cancel the timer, restore the snapshot; no server delete was sent.
4. Timeout or toast dismissal → commit the server delete (commit-late default; APIs with
   soft-delete may commit early and restore on undo).

HARD RULE: non-recoverable operations (permanent purge, account deletion) still use
`ConfirmDialog` with typed confirmation — the undo toast is for recoverable ops only.
A11y: announced politely; Undo is keyboard-reachable via the Toaster's focus hotkey.

## Anti-patterns

| Violation | Where it breaks |
|---|---|
| Spinner-only dropdown while options load | §2 — skeleton option rows required |
| Search query on every keystroke | §2 — 250ms debounce + 2-char minimum |
| A calendar date sent as a UTC instant or a locale-formatted string | §4 → i18n §Dates |
| Upload starts before type/size validation | §5 |
| "Retry all" as the only recovery for one failed file | §5 — per-file retry |
| Unsanitized `dangerouslySetInnerHTML` | §6 |
| Native HTML5 drag & drop | §7 — no keyboard/touch path |
| Infinite scroll on an admin table | §8 |
| 1000 DOM rows without virtualization | §9 |
| Persistent-worthy event surfaced as toast only | §10 |
| Tour with 6+ steps, or a dismissed tour reappearing | §11 |
| Undo toast on a non-recoverable purge | §12 |

See also: [standards/component-system.md](standards/component-system.md) · [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) · [standards/motion-system.md](standards/motion-system.md) ·
[standards/data-fetching.md](standards/data-fetching.md) · [standards/notification-and-feedback.md](standards/notification-and-feedback.md) ·
[standards/accessibility.md](standards/accessibility.md) · [standards/i18n.md](standards/i18n.md)
