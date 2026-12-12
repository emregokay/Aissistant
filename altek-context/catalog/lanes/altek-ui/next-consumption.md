# Consuming the kit on Next App Router

> Template note (delete on generation): instantiated as `standards/kit-next-consumption.md` when `frontend.rendering=next`. Read in source at v3.39.0; the lab build, 51 kit renders on Next 16.4.2 with Turbopack, ran at v3.37.0.

The kit ships source with no `"use client"` in any file. Each failure below appeared only at prerender or in the browser, with typecheck, lint and compile green.

| Step | Failure when skipped |
|---|---|
| `transpilePackages: ["@altek/ui"]` in `next.config.ts` | The kit's TypeScript source fails to parse |
| Every `.tsx` under `src/components` and `src/features` starts with `"use client"`; route files import no kit path. A contract test plus a lint rule hold it | `Event handlers cannot be passed to Client Component props` at prerender |
| `ThemeProvider` only through an SSR-safe wrapper plus a first-paint seed: it reads `matchMedia` while rendering | `window is not defined` on every server render |
| Overlays driven by URL state open only after mount: `open={isClient && panel === "edit"}`. `useReturnFocusToOpener` reads `activeElement` while rendering, and `CommandPalette` calls it itself since v3.38.0 | `document is not defined` on the first server render of `?panel=` |
| `setNonce` in the client providers, and CSP `style-src-attr 'unsafe-inline'` | A Modal or Drawer opens with its scroll-lock style blocked |
| Charts through `next/dynamic` with `ssr: false` | They size themselves after mount |

HARD RULE: never render `Sidebar`, `Header` or `MobileNavScrim` on Next: they read `react-router`. `react-router` stays an installed peer that no project file imports, and the shell is built from `renderLink` parts.

`import.meta.env.DEV`, used at about 40 kit call sites, works: Turbopack shims it, so do not add `compiler.define`. Webpack was not tested.

See also: [standards/kit-lane.md](standards/kit-lane.md) · [standards/kit-pitfalls.md](standards/kit-pitfalls.md) · [standards/ui-kit-consumption.md](standards/ui-kit-consumption.md)
