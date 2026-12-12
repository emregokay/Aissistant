<!-- Mirror of CLAUDE.md — keep both in sync -->
# backend: agent instructions

Read `ai-context/INDEX.md` before generating code: it routes every task to the docs that govern it.

## Rules digest (subset of the INDEX Rules summary)

- Input enters a handler only through `@Validated(schema, source)`; `@Body`, `@Query`, `@Param`, `@Req` are banned in domain controllers; bodies are `z.strictObject()`
- Controllers thin; services business-logic only (`method(input, ctx)`, no HTTP/ORM); repositories own ALL DB access; DTO mapping happens in the controller via mappers
- Throw `Errors.*` only; respond via `success`/`created`/`noContent`/`paginated`; pagination meta is exactly `{ page, limit, total, totalPages, hasNext, hasPrev }`
- Auth is dual-transport: `X-App-Platform` vs `AUTH_WEB_PLATFORMS` picks cookie or Bearer; CSRF enforced only when write method AND auth cookie present AND no Bearer header
- Multi-step writes run inside `withTx`; cross-process singleness via `tryAdvisoryXactLock`/`withJobLock`
- HARD RULE: a route without `@Returns` does not exist: it is absent from the spec, and the boot check fails
- Writes flagged non-idempotent-safe require `Idempotency-Key` (`@Idempotent()`); must-deliver events go through the outbox — direct publish only for ephemeral UI pings
- Exactly one `new PrismaClient` in the codebase (`src/db/prisma.service.ts`); services and repositories are stateless `@Injectable()` singletons

## Maintenance

Architecture or contract changed → update the relevant ai-context doc in the same task (triggers: `ai-context/MAINTENANCE_NOTES.md`).
