# NestJS rules

Stack: NestJS 12 on the Fastify 5 adapter, Prisma with the driver adapter, Zod v4 for
validation (never class-validator), pino for logs. What is true of this framework and of no doc's subject in particular lives here: the pipeline, the module rules, decorator metadata.

## Request pipeline — execution order

```text
Fastify plugins (registration order): helmet → cors → compress → cookie → [multipart]
onRequest hook        RequestContext (requestId, ip, userAgent) → AsyncLocalStorage; echoes x-request-id
preValidation hook    NUL characters stripped from body, query and params
route match           global prefix; /health and /ready excluded
APP_GUARD order       API_GUARD_CHAIN (backend/middlewares.md)
interceptors          Idempotency → Audit (a replay writes no second audit row)
param decorators      @Validated(...) parses with Zod (400 VALIDATION_ERROR); @Ctx() injects the context
handler → service     envelope returned; status from @HttpCode
any throw             → GlobalExceptionFilter → { error: { code, message, details?, requestId? } }
onResponse hook       the access row, for answered and refused requests alike
```

HARD RULE: guards fail closed — a route that carries neither `@Public()` nor
`@RequirePermission` fails at boot (`check:endpoint-coverage`), it does not run open.

## Module rules

- HARD RULE: a domain folder IS a Nest module: `<domain>.module.ts` declares its controllers
  and providers; `index.ts` exports the module class and public service types only. A provider
  registered nowhere does not exist at runtime.
- Cross-module calls import the other module and inject its EXPORTED service — never its
  repository, never its table.
- `@Global()` is reserved for the shared kernel (`DbModule`, config, logger, cache, outbox);
  domain modules are never global.
- Process roles are separate root modules (`ApiModule`, `WorkerModule`, …) composed from the
  same domain modules.
  <!-- IF:backend.multi_process -->
  Role topology: [architecture/process-roles.md](architecture/process-roles.md).
  <!-- /IF -->
  HARD RULE: each root module registers, directly or through an imported module, every provider
  its process resolves. A provider registered only under `ApiModule` fails in the worker alone.
- A worker root that omits business modules leaves `onModuleInit` registries empty there: never fill
  a registry from a module's `onModuleInit` when another role reads it.
- Every route carries exactly one of `@Public()`, `@Authenticated()`, `@RequirePermission(key)`, or
  boot fails. Guards are listed in ONE `API_GUARD_CHAIN` constant and check possession, never row
  ownership. Set the status explicitly: Nest answers POST with 201.
- Scheduler: pure `defineJob` entries plus `@HandlesJob(key)` providers found by `DiscoveryService`.

## Decorator metadata — the silent `undefined`

Constructor injection by class type reads `design:paramtypes`, which `tsc` and SWC emit from
the two tsconfig flags below. esbuild emits none, so `tsx` and Vitest on Vite ≤ 7 drop it
(verified 2026-10-11: tsx 4.23, Vitest 3.2 on Vite 7.3, NestJS 11.2; Vitest 5 on Vite 8.3
transforms with Oxc). The app boots, Nest sees zero dependencies,
and the first call on an injected field throws on `undefined`. An explicit `@Inject(Token)`
on every parameter works without metadata, but one missed parameter fails the same silent
way, so it never licenses `tsx`.

| Concern | Setting |
|---|---|
| `tsconfig.json` | `experimentalDecorators: true`, `emitDecoratorMetadata: true`, no `erasableSyntaxOnly` (constructor parameter properties are the injection idiom). Nest parameter decorators are legacy decorators; TC39 decorators have no parameter form |
| Dev runner | `node --watch --conditions=development --import @swc-node/register/esm-register {{ENTRY_FILE}}` (@swc-node/register 1.12, run 2026-11-04 on NestJS 12), or `tsc --watch` beside `node --watch` on `dist/`; never `tsx watch` |
| Scripts (`openapi:export`, seeds, maintenance) | `node --conditions=development --import @swc-node/register/esm-register scripts/<category>/<name>.ts`, never `tsx` |
| Build | `tsc` (or the Nest CLI with SWC) |
| TypeScript | 6.0, pinned. The code compiles on 7.0, but `@swc-node/register` 1.12 and `typescript-eslint` 8.72 refuse it (peers `<7`, `<6.1`, read 2026-11-04), and `npm install` fails. Move when both lift the range |
| Vitest | on Vite 8, `oxc: { decorator: { legacy: true, emitDecoratorMetadata: true } }` in `vitest.config.ts`: the tsconfig flags alone cover `src/`, and a decorated class written in a test file is a `SyntaxError` (measured 2026-11-04: Vitest 5.1, Vite 8.3). On Vite ≤ 7, `unplugin-swc`. Never a hand-written `Reflect.defineMetadata("design:paramtypes", …)` in a test |

HARD RULE: a class injected through a constructor is imported as a value, never
`import type { XService }`.

A type-only import leaves `Object` (SWC) or `Function` (`tsc`) in the metadata, and boot fails
to resolve the parameter. `@typescript-eslint/consistent-type-imports` runs decorator-aware
(`parserOptions.experimentalDecorators` and `emitDecoratorMetadata` true, or typed linting
reading the tsconfig) so its autofix cannot turn the import into a type-only import.

## Anti-patterns

- `throw new HttpException(...)` or `new Error(...)` anywhere outside the filter.
- `@Body()`, `@Query()`, `@Param()`, `@Req()`, `@Res()` in a domain controller (greppable).
- A request-scoped provider "to carry the user" — the context lives in AsyncLocalStorage.
- A controller or provider registered in no module; a domain module marked `@Global()`.
- Business logic in a guard or interceptor.
- `import type` of a class that appears in a constructor; `tsx watch`, `tsx` or `npx tsx` in a
  package script or compose command; `Reflect.defineMetadata("design:paramtypes"` in a test.
- `app.enableShutdownHooks()` alongside the entry-file signal handler; a DB or Redis disconnect
  in `onModuleDestroy`.
- `forwardRef(` between domain modules: the circular-import ban
  ([architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md)).
  Move the shared concept to the kernel or invert the call with a domain event.
- `moduleRef.get(` inside a service: a service locator. Only the job/consumer runner resolving
  handlers by key may call it.

See also: [architecture/architecture.md](architecture/architecture.md) ·
[architecture/request-flow.md](architecture/request-flow.md) ·
[backend/middlewares.md](backend/middlewares.md) · [standards/validation.md](standards/validation.md)
