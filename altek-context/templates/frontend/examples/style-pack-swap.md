# Example: Style-Pack Swap — Proof of Mechanics

One composition — Card + Input + Button + Modal — rendered under four style packs.
The TSX appears ONCE and never changes; each reskin is nothing but a different
`src/styles/style-pack.css` filling the same slot set. Your project ships one pack
({{DESIGN_STYLE}} → `standards/design-language.md`); the other three prove the contract.

HARD RULE: components never branch on style name.
HARD RULE: if a new style needs a component TSX change, the slot contract is being
violated — stop, extend the slot set (normative home: `standards/design-tokens.md`)
so EVERY pack gains the new slot, then fill it in every pack.
<!-- template-maintainers: in the kit, the slot set lives in design-styles/_catalog.md — extend it there before touching any component. -->

## The composition (written once, inside the settings form provider — elided)

```tsx
// features/settings/components/AccountCard.tsx — zero style-specific code
import { useState } from "react";
import { Button, Card, Modal, TextField } from "@/components/ui";
import { useUpdateAccount } from "../queries";

export function AccountCard() {
  const [confirmOpen, setConfirmOpen] = useState(false);
  const save = useUpdateAccount();
  return (
    <Card>
      <Card.Header title="Account" description="How your name appears across {{PROJECT_NAME}}" />
      <Card.Body className="space-y-4">
        <TextField name="displayName" label="Display name" hint="Visible to your team" />
        <TextField name="email" label="Email" type="email" />
      </Card.Body>
      <Card.Footer>
        <Button variant="secondary" onClick={() => setConfirmOpen(true)}>Reset</Button>
        <Button loading={save.isPending}>Save changes</Button>
      </Card.Footer>
      <Modal open={confirmOpen} onClose={() => setConfirmOpen(false)} title="Reset profile?">
        <p>This restores the defaults. Your email is kept.</p>
      </Modal>
    </Card>
  );
}
```

## enterprise-clean

```css
/* src/styles/style-pack.css */
:root {
  --surface-1: oklch(1 0 0); --surface-2: oklch(0.98 0.004 255); --surface-3: oklch(0.955 0.006 255);
  --surface-overlay: oklch(1 0 0);
  --shadow-1: 0 1px 2px oklch(0 0 0 / 0.05); --shadow-2: 0 2px 8px oklch(0 0 0 / 0.07);
  --shadow-3: 0 8px 24px oklch(0 0 0 / 0.1);
  --blur-surface: 0px; --border-w: 1px; --border-color: oklch(0.9 0.008 255);
  --radius-sm: 6px; --radius-md: 8px; --radius-lg: 12px; --radius-xl: 16px;
  --texture: none;
  --type-display: "Inter", system-ui, sans-serif; --type-body: "Inter", system-ui, sans-serif;
  --type-mono: "JetBrains Mono", monospace; --motion-character: 1;
}
[data-theme="dark"] {
  --surface-1: oklch(0.205 0.01 255); --surface-2: oklch(0.23 0.01 255);
  --surface-3: oklch(0.26 0.012 255); --border-color: oklch(0.32 0.012 255);
}
```

## glassmorphism

```css
/* src/styles/style-pack.css — dark ramp + reduced-transparency fallback: pack spec.
   Glass lives ONLY in --surface-overlay (shell + overlays); body content stays on
   the opaque --surface-1..3 tier — pack HARD RULE. */
:root {
  --surface-1: oklch(0.985 0.004 255); --surface-2: oklch(0.96 0.006 255);
  --surface-3: oklch(0.935 0.008 255);
  --surface-overlay: rgba(255, 255, 255, 0.55); /* glass fill band 0.40–0.60; ≥0.55 under text */
  --shadow-1: 0 4px 12px oklch(0 0 0 / 0.06); --shadow-2: 0 8px 24px oklch(0 0 0 / 0.1);
  --shadow-3: 0 16px 48px oklch(0 0 0 / 0.14);
  --blur-surface: 16px; --border-w: 1px; --border-color: rgba(255, 255, 255, 0.35);
  --radius-sm: 10px; --radius-md: 14px; --radius-lg: 20px; --radius-xl: 28px;
  --texture: none; /* the backdrop gradient lives on body, not in the slots */
  --type-display: "Sora", sans-serif; --type-body: "Inter", sans-serif;
  --type-mono: "JetBrains Mono", monospace; --motion-character: 1.15;
  --sp-glass-highlight: inset 0 1px 0 rgba(255, 255, 255, 0.45); /* optional extra, namespaced */
}
```

## neubrutalism

```css
/* src/styles/style-pack.css — dark ramp: pack spec */
:root {
  --surface-1: oklch(1 0 0); --surface-2: oklch(0.97 0.02 95); --surface-3: oklch(0.93 0.04 95);
  --surface-overlay: oklch(1 0 0);
  --shadow-1: 2px 2px 0 0 oklch(0 0 0); --shadow-2: 4px 4px 0 0 oklch(0 0 0);
  --shadow-3: 6px 6px 0 0 oklch(0 0 0);
  --blur-surface: 0px; --border-w: 2px; --border-color: oklch(0 0 0);
  --radius-sm: 0px; --radius-md: 2px; --radius-lg: 4px; --radius-xl: 4px; /* 4px ceiling — pack spec */
  --texture: none;
  --type-display: "Archivo Black", sans-serif; --type-body: "Space Grotesk", sans-serif;
  --type-mono: "Space Mono", monospace; --motion-character: 0.6;
}
```

## dark-aurora (dark-first — `[data-theme="dark"]` is the primary theme)

```css
/* src/styles/style-pack.css — light fallback ramp: pack spec */
[data-theme="dark"] {
  --surface-1: oklch(0.18 0.025 275); --surface-2: oklch(0.21 0.03 278); --surface-3: oklch(0.25 0.035 282);
  --surface-overlay: oklch(0.2 0.03 278 / 0.92);
  --shadow-1: 0 2px 8px oklch(0.1 0.05 290 / 0.5); --shadow-2: 0 8px 24px oklch(0.1 0.05 290 / 0.55);
  --shadow-3: 0 0 32px oklch(0.55 0.18 300 / 0.25); /* glow — top layer only */
  --blur-surface: 8px; --border-w: 1px; --border-color: oklch(0.38 0.06 285 / 0.6);
  --radius-sm: 8px; --radius-md: 12px; --radius-lg: 16px; --radius-xl: 24px;
  --texture: radial-gradient(120% 80% at 80% 0%, oklch(0.3 0.09 310 / 0.35), transparent 60%);
  --type-display: "Space Grotesk", sans-serif; --type-body: "Inter", sans-serif;
  --type-mono: "IBM Plex Mono", monospace; --motion-character: 1.0;
}
```

## What actually changed

| Surface | enterprise-clean | glassmorphism | neubrutalism | dark-aurora |
|---|---|---|---|---|
| Card face | solid white, hairline | opaque body card; glass shell/modal 55% white + 16px blur | flat white, 2px black frame | deep violet + aurora texture |
| Shadow | soft 1–8px | large diffuse | hard offset, zero blur | glow on the top layer |
| Radius md | 8px | 14px | 2px | 12px |
| Motion feel | 1.0 | 1.15 — floatier | 0.6 — snap | 1.0 — ambient drift instead |

Zero lines of TSX changed. Every pack also ships a quiet variant for data-dense
surfaces (tables, forms) — defined in the pack spec, consumed the same way.

## Why this reads human-designed

- Personality lives in tokens; craft lives in components — the separation is what
  lets each pack commit fully (`standards/design-craft.md`). Neubrutalism kills
  radius, blur, AND softness together; glass slows motion as it softens surfaces.
- The optional `--sp-*` extras give packs signature details without ever leaking
  a style name into component code.

See also: `standards/design-tokens.md` · `standards/design-language.md` ·
`standards/component-system.md` · `standards/motion-system.md`
