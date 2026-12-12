# Clean code and structure

Project-wide rules for readability, maintainability, performance, and consistent architecture.

## 1. Clean code

- **Names express intent:** `findNewBatch`, `markAsProcessed` — the reader knows what it does without opening it.
- **Single responsibility, short functions:** split 30+ line functions into named helpers (slug building, hashing, excerpting each get their own helper).
- **Early returns / guard clauses:** validate and bail out first; keep the happy path unindented at the bottom.
- **Explicit parameters:** pass dependencies as arguments (`(input, ctx)`, `(db, filters)`) instead of hidden module state.
- **DRY with judgment:** extract shared logic once it repeats *and* has a clear owner (`#core/utils/*`, shared Zod rules in `#core/validation/rules`). Don't abstract two coincidentally similar lines.
- **Comments explain "why", not "what";** the code itself must explain what.

## 2. Types are contracts

HARD RULE: never `as`-cast a value across a layer boundary — if types don't line up, the contract is wrong; fix the type (schema, DTO interface, repository return type), never the call site.

- `satisfies` and `as const` are fine; `as SomeDto` on service output is not.
- A cast hides exactly the bug the compiler catches: missing field, leaked secret column, drifted DTO.

## 3. Module structure

- **One file = one main responsibility;** domain grouping per layer with layer suffixes (`.service.ts`, `.repository.ts`) — see [development/coding-style.md](development/coding-style.md).
- **Cross-cutting code** lives in `#core/*`, `#core/validation/rules` — never copy-pasted per domain.

## 4. Dependency direction (never backwards)

```
routes → controllers → services → repositories
                          ↓
                    integrations
```

- Controllers never touch repositories or the ORM. Repositories never call services. Mappers are called from controllers (documented exceptions: `../backend/services.md`).
- **Integration isolation:** external SDKs and HTTP providers live behind `#integrations/*` and are called only by services and jobs — never controllers.

## 5. Performance checklist

- **Batch DB access:** `createMany`/`updateMany` over per-row loops; fetch relations with `include` or one bulk query — **no N+1** queries inside loops.
- **Indexes:** frequently filtered/sorted columns and unique constraints declared in the schema (`../database/indexing-and-performance.md`).
- **Select projections:** fetch only needed columns on hot list endpoints.
- **Pagination always:** never load whole tables; `{{DEFAULT_PAGE_SIZE}}` default, `{{MAX_PAGE_SIZE}}` cap (`../standards/pagination.md`).
- **Caching:** read-heavy public endpoints use the namespaced cache facade with invalidation on every write path (`../infrastructure/cache.md`).
- Heavy work (external AI calls, large exports) goes to background jobs, not request handlers.

## 6. Security checklist

- **Validate at the boundary:** every input passes `@Validated`; services trust their inputs after that (`../standards/validation.md`).
- **Errors only via `Errors.*`** — consistent status codes, no leaked internals (`../standards/error-handling.md`).
- **Sensitive data redacted in logs** (`password`, tokens) per `../logging/logger.md`.
<!-- IF:not auth.step_up_levels -->
- **Audit on admin mutations:** every admin write route carries `@Audit`; dangerous actions add `@RequireReauth()` (`../security/audit-and-reauth.md`).
<!-- /IF -->
<!-- IF:auth.step_up_levels -->
- **Audit on admin mutations:** every admin write route carries `@Audit`; a dangerous action is a HIGH or CRITICAL key (`../security/step-up.md`).
<!-- /IF -->
- Integrations define timeouts and retries; respect provider rate limits.

## 7. Summary checklist

- [ ] Names express intent; functions short and single-purpose?
- [ ] Layer responsibilities respected (route → controller → service → repository)?
- [ ] No `as` casts across layers; DTOs and inferred input types only?
- [ ] DB access only through repositories; responses only via mapper + helper?
- [ ] Batch queries, no N+1, pagination on all lists?
- [ ] Guard clauses first; pure helpers side-effect free?
- [ ] Validation at boundary, audit on admin writes, secrets redacted?

See also: [development/coding-style.md](development/coding-style.md) · [backend/services.md](backend/services.md) ·
[database/indexing-and-performance.md](database/indexing-and-performance.md) · [infrastructure/cache.md](infrastructure/cache.md)
