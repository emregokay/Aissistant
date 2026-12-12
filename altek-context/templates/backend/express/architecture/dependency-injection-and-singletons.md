# Dependency injection and singletons

The pattern has a name: **module singleton** — Node's module cache IS the registry.
Importing a module twice returns the same instance; that is all the "container" this
backend needs. No awilix/tsyringe/decorators — except the escape hatch at the bottom.

## Rule 1 — one PrismaClient, in one file

HARD RULE: `new PrismaClient()` appears exactly once, in `src/db/client.ts`.

```ts
// src/db/client.ts — the ONLY `new PrismaClient()` in the codebase
import { PrismaClient } from "@prisma/client";
import { env } from "#config/env.js";
import { softDelete, queryLogging } from "./extensions.js";

const createClient = () => new PrismaClient().$extends(softDelete).$extends(queryLogging);

// Dev hot-reload guard: tsx watch re-imports modules; reuse the client across reloads
// to avoid exhausting the connection pool.
const globalForDb = globalThis as unknown as { db?: ReturnType<typeof createClient> };

export const db = globalForDb.db ?? createClient();
if (env.NODE_ENV !== "production") globalForDb.db = db;
```

`#db/client` also re-exports the `Prisma` namespace and `DbClient` type — repositories
get every Prisma type from there, never from `@prisma/client` directly.

## Rule 2 — services and repositories are stateless const objects

```ts
// src/services/{{RESOURCE}}.service.ts
import type { CreateInput } from "#validations/{{RESOURCE}}.schema.js"; // z.infer DTO

export const {{RESOURCE}}Service = {
  async create(input: CreateInput, ctx: RequestContext) { /* … */ },
};
```

HARD RULE: no mutable module-level state in services or repositories — no `let`
counters, no module-scope `Map` caches. State lives in {{DB_ENGINE}} or Redis (via
the [cache facade](infrastructure/cache.md)), never in module scope: module scope
is per-process, lost on restart, and wrong the moment a second process exists.
<!-- IF:backend.multi_process -->
See [architecture/process-roles.md](architecture/process-roles.md).
<!-- /IF -->

## Rule 3 — construction-with-deps only where a seam is needed

Default: import collaborators directly. Introduce a factory ONLY when something must
actually vary (per-env provider, hexagonal port binding):

```ts
// src/services/payment.service.ts
export const makePaymentService = (deps: { provider: PaymentProviderPort }) => ({
  async charge(input: ChargeInput, ctx: RequestContext) { /* deps.provider… */ },
});
export const paymentService = makePaymentService({ provider: stripeProvider });
```

A factory with exactly one caller and one deps value ever is noise — delete it.

## Rule 4 — tests replace modules, not constructor args

Unit tests swap collaborators with `vi.mock` at the module boundary; integration tests
use the real singletons against Testcontainers ([development/testing.md](development/testing.md)).

```ts
vi.mock("#repositories/{{RESOURCE}}.repository.js", () => ({
  {{RESOURCE}}Repository: { findById: vi.fn() },
}));
```

## When a DI container IS justified

| Situation | Container? |
|---|---|
| Per-request scoping — e.g. a tenant-bound client built per request | Yes |
| ≥3 implementations behind one interface, selected at runtime | Yes |
| Cross-cutting decoration applied to many services (metrics/tracing wrappers) | Yes |
| Anything else | NO — forbidden |

If one row applies, write a decision record in `architecture.md` first, scope the
container to the smallest subsystem that needs it, and keep module singletons
everywhere else. Never pass the container around as a service locator.

## ESLint enforcement

```ts
// eslint.config.ts (excerpt) — Rule 1 is machine-checked
{
  files: ["src/**"],
  ignores: ["src/db/**"],
  rules: {
    "no-restricted-imports": ["error", {
      paths: [{ name: "@prisma/client",
        message: "Import db / DbClient / Prisma from #db/client instead." }],
    }],
  },
},
```

## Anti-patterns

- `new PrismaClient(` anywhere outside `src/db/client.ts` — greppable.
- `class XxxService` with constructor injection as the house style — use const objects.
- Module-scope `let` / `Map` holding request or business state.
- Importing `awilix` / `tsyringe` without a matching row in the table above.
- A `container.resolve(...)` call inside a service — service-locator smell.

See also: [architecture/architecture.md](architecture/architecture.md), [architecture/folder-structure.md](architecture/folder-structure.md),
[backend/services.md](backend/services.md), [backend/repositories.md](backend/repositories.md),
[database/data-access.md](database/data-access.md), [development/testing.md](development/testing.md)
