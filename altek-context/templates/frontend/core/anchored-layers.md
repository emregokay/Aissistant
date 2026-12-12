# Overlays and anchored layers

Eight layers are all "something on top of something". Choosing wrong is a behaviour bug, not a style bug.

## Which layer

Two questions decide. Will the user want to COME BACK to it? Then it is a page: only a page has a URL. Is it READ, or SELECTED from? A panel is read; a menu is selected from, and its keyboard model is wrong for prose.

| Surface | Sizes (closed set) | Below 768 px |
|---|---|---|
| Drawer | 480 reading, 640 editing; wider is a page | Bottom sheet |
| Modal | 420 question, 560 short form, 720 stepped form | Bottom sheet |
| Popover, menu, select list | Trigger-anchored, min 180 px | Same, or a sheet for long lists |

A modal never contains a modal: a follow-up question becomes a step.

## Dismissal

- Every overlay closes on outside press AND Escape.
- A pending write locks ALL exits at once (Esc, ×, outside) through one flag.
- Escape stays when outside-press closing is turned off: outside press is an accident, Escape is intent.
- With an anchored list open inside a panel, Escape closes the list first.
- A confirmation states the effect with numbers; "Are you sure?" is never the message.
- A reason field validates its minimum on the client too: a round trip to learn "10 characters" is wasted.

## Toasts over panels

Toasts live in their own portal region, outside every dialog's DOM, so a dialog library counts a press on a toast, including its ×, as an OUTSIDE press and closes the Drawer. The user loses an open form right after saving.

HARD RULE: every overlay's outside-press handler asks one helper (`isToastPress(event)`) and exempts only the toast region. The scrim and the page must still close the panel: test both.

## Anchored layers

Every list or menu that hangs off a trigger and is portalled to `body` (select, combobox, date picker, menu, popover, mention list) takes position, state and lifecycle from ONE hook, never hand arithmetic.

```ts
const { mounted, state, placement, position, layerProps } = useAnchoredLayer(triggerRef, { open });
// render on `mounted`, spread `layerProps`; never write data-state or inline position by hand
```

- The hook offers no raw `top`: when a layer flips upward the number means its BOTTOM. One call site wrote `top` and opened off-screen.
- Clamp width to ≥ 180 px and ≤ viewport. Never clamp vertical position.
- While closing (overlay-exit × dial) the layer is `inert`, `aria-hidden`, `pointer-events: none`, focus returns to the trigger first, and dismissal listeners are removed.

## Four traps inside a modal

Each is invisible to keyboard-driven tests, because focus stays on the trigger.

| # | Trap | Fix |
|---|---|---|
| 1 | The modal writes `pointer-events: none` on `body`; the portal inherits it. Options highlight, the click does nothing | `layerProps.style` carries `pointer-events: auto` while open |
| 2 | The modal's scroll lock cancels `wheel` for targets outside its subtree: the list never scrolls | A non-passive `wheel` listener on the layer calling `stopPropagation()`, NOT `preventDefault()`, plus `overscroll-behavior: contain` |
| 3 | The z rung is below the modal: a row menu inside a drawer is invisible | `--z-anchored` above `--z-modal` |
| 4 | Escape closes the panel behind the list | The panel declines to close while an anchored layer is open (`anchoredLayerIsOpen()`) |

HARD RULE: the layer-in-modal test CLICKS an option with a real mouse and scrolls with a real wheel. A report that a status could not be changed turned out to be every picker in every drawer ignoring clicks.

## Motion

An overlay arrives where the eye already is, so any duration past recognition is waiting. Panel products use short values; numbers per profile in [standards/motion-system.md](standards/motion-system.md).

## Anti-patterns

- `{open && <Modal/>}`.
- A custom dropdown with hand-computed `top`.
- A destructive confirm whose default focus is the destructive button.
- A dialog wider than its set, "just this once".
- A drawer that closes when a toast is dismissed.

See also: [standards/component-system.md](standards/component-system.md) · [standards/design-tokens.md](standards/design-tokens.md) · [standards/notification-and-feedback.md](standards/notification-and-feedback.md)
