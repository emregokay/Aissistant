# Testing

Stack: Vitest + React Testing Library + MSW (unit/component) · Playwright (E2E) ·
vitest-axe (a11y). Tests assert BEHAVIOR and STATES, never markup.

## Test states, not markup

Every data-bound component ships a 4-state test: loading / empty / error / success.
MSW drives the states; the component renders through real providers
(`renderWithProviders` from `@/lib/api/mocks/test-utils` — a QueryClient built from the app
client's `getDefaultOptions()` (`src/lib/query/queryClient.ts`), overriding only `retry: false`;
ThemeProvider; router stub).

```tsx
// features/users/components/UserList.test.tsx
import { renderWithProviders as render, screen } from "@/lib/api/mocks/test-utils";
import { http, HttpResponse } from "msw";
import { server } from "@/lib/api/mocks/server";
import { makeUser, paginated } from "@/lib/api/mocks/factories";
import { UserList } from "./UserList";

test("loading: skeleton, then rows", async () => {
  render(<UserList />);
  expect(await screen.findByRole("status")).toBeInTheDocument(); // skeleton
  expect(await screen.findByText("Ada Lovelace")).toBeVisible();
});

test("empty: no-data variant", async () => {
  server.use(http.get("/api/users", () => HttpResponse.json(paginated([]))));
  render(<UserList />);
  expect(await screen.findByText(/no users yet/i)).toBeVisible();
});

test("error: error-loading variant with retry", async () => {
  server.use(http.get("/api/users", () => HttpResponse.error()));
  render(<UserList />);
  expect(await screen.findByRole("button", { name: /retry/i })).toBeVisible();
});
```

Query by role/label/text — the way a user finds things. `data-testid` is the last
resort, not the default.

## What a test cannot see

Green tests say the code agrees with itself. Defect classes, source fences and the lean tier: [development/browser-proof.md](development/browser-proof.md).

## MSW — the single mock layer

- Handlers are co-located in `src/lib/api/mocks/`: `handlers/<domain>.ts`,
  `server.ts` (node/Vitest), `browser.ts` (dev + Playwright), `factories.ts`,
  `test-utils.tsx`.
- HARD RULE: MSW is the ONLY mock layer. No `vi.mock("./api")`, no hand-rolled fetch
  stubs — module mocks hide envelope and parsing bugs.
- The same handlers seed Playwright runs (via `browser.ts`), so component tests and
  E2E exercise one shared contract.
- Handlers return the real wire body `Envelope<T>` (lists carry `meta.pagination`) —
  standards/types-dtos-and-codegen.md.

## Fixture factories

One factory per DTO in `src/lib/api/mocks/factories.ts`; overrides via `Partial<T>`.

```ts
export function makeUser(o: Partial<UserDto> = {}): UserDto {
  return { id: "usr_1", name: "Ada Lovelace", status: "active", ...o };
}

export const paginated = <T,>(data: T[]): Envelope<T[]> => ({
  data,
  meta: { pagination: { page: 1, limit: 20, total: data.length,
    totalPages: 1, hasNext: false, hasPrev: false } },
});
```

HARD RULE: tests never inline raw DTO literals — factories only, so a DTO change is a
one-file fix.

## Playwright smoke pack

Three journeys minimum, run in CI on every PR:

| Journey | Must assert |
|---|---|
| Auth | login → landing page; logout → redirect; protected route bounces to login |
| CRUD round-trip | create via Drawer → drawer closes IMMEDIATELY on save → new row visible → edit → delete behind ConfirmDialog |
| Table filter + pagination | apply filter → `expect(page).toHaveURL(/status=active/)` → next page → URL page param updates → reload restores table state |

The close-then-sync assertion is non-negotiable: assert the drawer is hidden BEFORE
the list refetch resolves — a delayed MSW list handler makes this deterministic
(standards/mutation-and-state-contract.md).

## Accessibility tests

Every catalog component (standards/widget-catalog.md) gets a vitest-axe test:

```tsx
import { axe } from "vitest-axe";

test("Drawer has no axe violations", async () => {
  const { container } = render(<Drawer open side="right">content</Drawer>);
  expect(await axe(container)).toHaveNoViolations();
});
```

## What NOT to test

- Styles, class names, token values — visual concerns are reviewed, not asserted.
- Radix internals (focus trap, portal placement) — the library already tests those.
- Motion frames or animation timing — assert the final state only.
- Generated API types (`lib/api/generated/`) — codegen output is not unit-tested.
- Whole-page snapshots — they assert markup, which this doc forbids.

## Coverage & CI

- Coverage gate: 70% lines on `src/lib/` (`vitest --coverage`). Features are covered
  by state tests + the smoke pack, not a numeric bar.
- CI order: typecheck → lint → vitest → Playwright smoke → size-limit
  (development/dev-workflow.md).
- Flake policy: no `waitForTimeout` / arbitrary sleeps — await roles, URL states, or
  network idles. A test that needs a sleep is asserting the wrong thing.

## Anti-patterns

- `vi.mock` of an API module instead of an MSW handler.
- Asserting `className` or computed CSS values.
- `getByTestId` where a role/label query exists.
- A data component merged with only its success-state test.

See also: standards/api-client.md · standards/mutation-and-state-contract.md ·
standards/loading-and-skeleton.md · standards/empty-states.md ·
development/dev-workflow.md
