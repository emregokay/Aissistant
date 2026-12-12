# Dependency injection and singletons

The Nest container is the registry. A provider is `@Injectable()`, singleton-scoped, stateless, and resolved by constructor injection.

## Rule 1: one PrismaClient, behind one provider

HARD RULE: `new PrismaClient(` appears exactly once, in `src/db/prisma.service.ts`. Nest code injects `PrismaService`; a script outside Nest calls `buildClient()` once. The code: [examples/core-modules/db-client-tx-and-locks.md](examples/core-modules/db-client-tx-and-locks.md).

Prisma types come from `#generated/prisma/*.js`, the client type from `#db/index.js`, never from `@prisma/client`.

## Rule 2: services and repositories are stateless providers

```ts
@Injectable()
export class {{RESOURCE_CLASS}}Service {
  constructor(private readonly prisma: PrismaService, private readonly repo: {{RESOURCE_CLASS}}Repository) {}
  async create(input: Create{{RESOURCE_CLASS}}Input, ctx: RequestContext) { /* … */ }
}
```

HARD RULE: no mutable instance or module-level state in a service or repository: no counters, no `Map` caches. State lives in {{DB_ENGINE}} or Redis, through the cache facade ([infrastructure/cache.md](infrastructure/cache.md)). Module scope is per-process, lost on restart, and wrong the moment a second process exists ([architecture/process-roles.md](architecture/process-roles.md)).

## Rule 3: scope and construction

- Singleton scope only. No `Scope.REQUEST`: the request lives in AsyncLocalStorage, and a request-scoped provider bubbles up its whole dependency chain.
- No `new` of a provider, and no `moduleRef.get(` in a service: that is a service locator. Only the job or consumer runner resolving handlers by key may call it.
- A port is a token: `{ provide: SESSION_RESOLVER, useExisting: SessionService }`. The kernel declares it, the owning module binds it, and the kernel never imports a module.

## Rule 4: `@Global()` is for the kernel

`@Global()` is reserved for `DbModule`, `ConfigModule`, the logger, `CacheModule` and the outbox. A domain module is never global.

## Rule 5: every root module registers what its process resolves

A provider registered only under `ApiModule` fails in the worker alone. A worker root that omits business modules leaves `onModuleInit` registries empty there: never fill a registry from a module's `onModuleInit` when another role reads it ([architecture/process-roles.md](architecture/process-roles.md)).

## Rule 6: no circular imports

`forwardRef(` between domain modules is banned. Move the shared concept to the kernel, or invert the call with a domain event ([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)).

## Rule 7: constructor classes are value imports

HARD RULE: a class injected through a constructor is imported as a value, never `import type { XService }`: the metadata would hold `Object`, and boot fails to resolve the parameter ([architecture/nestjs-mapping.md](architecture/nestjs-mapping.md)).

## Testing seam

Override at the module: `Test.createTestingModule(…).overrideProvider(X).useValue(fake)`. A boot smoke test per root module compiles it with infrastructure overridden and calls one method through an injected field ([development/testing.md](development/testing.md)).

## Anti-patterns

- `new PrismaClient(` outside `src/db/prisma.service.ts` (greppable).
- `export const service = new Service()` beside an `@Injectable()`.
- A request-scoped provider "to carry the user".
- `forwardRef(` between domain modules; `moduleRef.get(` inside a service.
- A domain module marked `@Global()`.

See also: [architecture/nestjs-mapping.md](architecture/nestjs-mapping.md) · [architecture/folder-structure.md](architecture/folder-structure.md) · [backend/services.md](backend/services.md) · [backend/repositories.md](backend/repositories.md) · [database/data-access.md](database/data-access.md)
