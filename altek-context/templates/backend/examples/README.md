# Examples

At least one full end-to-end feature example is **REQUIRED** in this folder — it is not
optional. AI agents rely on it as the concrete reference that ties all the layer docs
together.

## The required example

[`feature-example.md`](examples/feature-example.md) walks one feature through every layer in the
canonical feature order (see [`development/feature-checklist.md`](development/feature-checklist.md)):

- Endpoint table → Zod schemas + inferred input DTOs → OpenAPI registration.
- Controller with its decorators, including `@Idempotent()` on the create.
- Thin controller: `@Validated`, `@Ctx()`, response helpers, mapper application, no try/catch.
- Service: `timeAsync` + `withTx` + outbox event + cache invalidation.
- Repository signatures (`db: DbClient` first parameter) + mapper with an exported
  `...ResponseDto` interface.
- Test list: unit + integration, cookie AND bearer auth cases, soft-delete case.

## Core modules are canonical

HARD RULE: the implementations under [`core-modules/`](examples/core-modules/README.md) are
canonical. Agents COPY them into `src/` and adapt names to the domain —
they never re-design, re-order, or re-invent these modules.

## Replace with a real domain example

`feature-example.md` starts as a generic comments-on-{{RESOURCE}} walkthrough. Once the
target project has a mature real feature (its own orders, bookmarks, reviews flow),
**replace or supplement it with a doc derived from that real code** — real file paths,
real schema names, real permission constants. A real example beats a generic one; keep
it updated when the feature changes.

Add one additional example doc per genuinely complex feature (multi-step pipelines,
cross-domain flows) and register each in `../INDEX.md`.

See also: [examples/feature-example.md](examples/feature-example.md) ·
[examples/core-modules/README.md](examples/core-modules/README.md) ·
[development/feature-checklist.md](development/feature-checklist.md)
