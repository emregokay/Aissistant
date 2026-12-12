# State Management

Every piece of state has exactly one home. Decide with this table, in order:

| State kind | Home | Tool | Never |
|---|---|---|---|
| Server data (lists, details, KPIs, lookups) | Query cache | TanStack Query — [standards/data-fetching.md](standards/data-fetching.md) | stores, context, `useState` |
| URL state (filters, page, sort, tab, `?panel`) | `searchParams` | router — normative: [standards/routing-and-navigation.md](standards/routing-and-navigation.md) | `useState` on list pages |
| Local ephemeral (open flag, draft text, hover) | component | `useState` / `useReducer` | global store |
| Shared client (session summary, theme, UI flags) | Zustand slices | selectors only | server data copies |
| Derived (totals, canSubmit, filtered views) | computed in render | expression / `useMemo` | `useEffect` + `setState` mirror |

HARD RULE: server data lives in the Query cache only — never copied into Zustand or context.
HARD RULE: list filters/page/sort/tabs live in `searchParams` (shareable, refresh-proof)
per [standards/routing-and-navigation.md](standards/routing-and-navigation.md); local `useState` filters on
list/analytics pages are forbidden.

## Zustand — narrow global state only

Allowed contents: auth/session summary, theme, UI flags (sidebar collapsed, density).
Anything else needs written justification in the PR.

- One slice per concern in `src/lib/stores/` (`auth.store.ts`, `ui.store.ts`).
- Read via selectors — whole-store subscription re-renders on every change:

```ts
const user = useAuthStore((s) => s.user);      // re-renders on user change only
const { user } = useAuthStore();               // FORBIDDEN — whole-store subscribe
```

- Actions live inside the store (`set`/`get`), components never `setState` a store
  field directly.

## Context — stable data only

Context holds **stable, rarely changing** values: theme, locale, session summary,
feature flags. Fast-changing data in context re-renders every consumer —
server data belongs to Query, high-frequency client data to a store selector.

- Split contexts (`ThemeContext`, `AuthContext`) — one mega-context object that
  changes every tick is forbidden.
- Memoize object values with `useMemo`; with a reducer, split state and dispatch
  into two contexts.
- Every context ships a `useX()` hook that throws when the provider is missing:

```ts
const ThemeContext = createContext<ThemeContextValue | null>(null);

export function useTheme(): ThemeContextValue {
  const ctx = useContext(ThemeContext);
  if (!ctx) throw new Error("useTheme must be used inside <ThemeProvider>");
  return ctx;
}
```

HARD RULE: consumers import the hook; the raw Context object is never exported.

## Provider tree (fixed order)

```tsx
// src/app/providers.tsx
<AppErrorBoundary>            {/* outermost: provider crashes still render a fallback */}
  <QueryClientProvider client={queryClient}>
    <ThemeProvider>           {/* tokens ready before anything paints */}
      <AuthProvider>          {/* session bootstrap uses Query; gates children */}
        <RealtimeProvider>    {/* realtime projects only: needs auth + query cache */}
          <RouterProvider router={router} />
          <Toaster />         {/* inside ThemeProvider so toasts get tokens */}
        </RealtimeProvider>
      </AuthProvider>
    </ThemeProvider>
  </QueryClientProvider>
</AppErrorBoundary>
```

<!-- IF:modules.realtime -->
`RealtimeProvider` subscribes sockets and writes into the Query cache — contract in
[standards/realtime.md](standards/realtime.md).
<!-- /IF -->

## Persistence

`localStorage` holds device preferences only (theme key, layout flags, a device hint), each read schema-parsed with a default. NEVER in storage or `history.state`: session value, CSRF token, one-time token, TOTP secret, recovery code, permission set, person record, draft of sensitive text. A secret shown once is the RESULT of the mutation that produced it (`gcTime: 0`), held by the component that shows it. A remembered ghost `rows:line` per viewer is a preference, never a row's content.

A small panel may hold the session as a query (`['session']`): logout clears the cache, any 401 sets it to null.

## Derived state, not synced state

No `setState` in an effect to mirror props or query data: compare during render and set once, or re-key by id. `eslint-plugin-react-hooks` 7 `recommended` runs as errors with `--max-warnings 0`, even when the Compiler is not in the build. Memo dependencies are stable: destructure `mutate` from `useMutation`, never the result object.


If a value can be computed from props, query data, or the URL — compute it in render.
A `useEffect` that mirrors one state into another is a defect (extra render + drift window):

```tsx
const [total, setTotal] = useState(0);                                   // FORBIDDEN
useEffect(() => setTotal(items.reduce((s, i) => s + i.amount, 0)), [items]);

const total = useMemo(() => items.reduce((s, i) => s + i.amount, 0), [items]); // correct
```

`useMemo`/`useCallback` are not blanket-applied — only for measured hot paths or
referential stability (context values, effect/selector deps).

## Next variant

Client state is client-only: providers live in a `"use client"` file; RSC never reads
stores or context. Create the Zustand store per-request (factory + context, not a
module-scope singleton) so SSR requests cannot leak state into each other.

## Anti-patterns

- Query data mirrored into a store or context ("cache fork").
- `useState` filters/page/sort on list pages — belongs in `searchParams`.
- `useAuthStore()` with no selector — whole-store subscription.
- One mega-context carrying auth + theme + ui + data.
- Exporting the raw `Context` object instead of the `useX()` hook.
- `useEffect` + `setState` mirroring derived values.
- Module-scope mutable singletons holding per-user state under SSR.

See also: [standards/data-fetching.md](standards/data-fetching.md) ·
[standards/routing-and-navigation.md](standards/routing-and-navigation.md) ·
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) ·
[standards/performance-budgets.md](standards/performance-budgets.md)
