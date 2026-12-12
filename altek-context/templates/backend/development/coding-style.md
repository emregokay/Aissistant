# Coding style

Language-level rules for all TypeScript in this repo. Layer responsibilities live in
the `backend/` docs; folder layout in `../architecture/folder-structure.md`.

## Modules

- **ESM only** — `import` / `export`. No `require`, no CommonJS. If a dependency is
  CJS-only, isolate the interop in `#infra/*`.
- **Async/await only** — no `.then()` chains, no callback style.
- Import specifiers ALWAYS end in `.js` (NodeNext resolution; the alias map remaps
  them to `.ts` sources in dev).

## tsconfig baseline (non-negotiable flags)

```json
{
  "compilerOptions": {
    "target": "ES2023",
    "module": "NodeNext",
    "moduleResolution": "NodeNext",
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "verbatimModuleSyntax": true,
    "experimentalDecorators": true,
    "emitDecoratorMetadata": true,
    "rootDir": "src",
    "outDir": "dist"
  }
}
```

- `noUncheckedIndexedAccess` — index access yields `T | undefined`; handle it, never `!` it away.
- `verbatimModuleSyntax` — type-only imports must be written `import type { X } from "...js"`, except a class injected through a constructor, which is a value import ([architecture/nestjs-mapping.md](architecture/nestjs-mapping.md)).
- The two decorator flags are required: Nest parameter decorators are legacy decorators, and constructor injection reads the emitted metadata. No `erasableSyntaxOnly`: constructor parameter properties are the injection idiom. No `enum`, no `namespace`: `as const` object maps + union types.
- Dev runs `node --watch --conditions=development --import @swc-node/register/esm-register src/main.ts`, never `tsx`; prod runs compiled `dist/`.

## Type discipline

HARD RULE: `any` is forbidden — use `unknown` and narrow (type guards or Zod parsing).
HARD RULE: non-null assertion `!` requires a same-line comment proving the invariant.

- Input DTO types come from Zod inference (`z.infer`), response DTOs from mapper
  interfaces — never hand-written duplicates (`../standards/validation.md`).
- Types are contracts; casting across layers is forbidden — [development/clean-code-and-structure.md](development/clean-code-and-structure.md).

## Import aliases (package.json `imports`)

Aliases everywhere — never deep relative paths (`../../..`). Each alias has a
conditional target: dev resolves to `src/*.ts`, prod to `dist/*.js`:

```json
{
  "imports": {
    "#core/*.js": { "development": "./src/core/*.ts", "default": "./dist/core/*.js" },
    "#config/*.js": { "development": "./src/config/*.ts", "default": "./dist/config/*.js" },
    "#db/*.js": { "development": "./src/db/*.ts", "default": "./dist/db/*.js" }
  }
}
```

Full alias set (`#core`, `#config`, `#db`, `#constants`, `#modules`,
`#infra`, `#jobs`, `#integrations`, `#generated`) lives in `../PROJECT_MAP.md`.

## Naming conventions

| Thing | Convention | Example |
|-------|-----------|---------|
| Variables / functions | `camelCase` | `listItems`, `buildOrder` |
| Classes | `PascalCase` | `AppError` |
| Types / interfaces | `PascalCase`, **no `I` prefix** | `ItemResponseDto` |
| Constants | `UPPER_SNAKE` | `MAX_PAGE_SIZE` |
| Zod schemas | `camelCase` + `Schema` | `createItemSchema` |
| Files | `<domain>.<layer>.ts` | `item.service.ts`, `item.controller.ts`, `item.repository.ts`, `item.mapper.ts`, `item.schema.ts`, `item.queries.ts` |
| Route paths | `kebab-case` | `/forgot-password` |
| Error codes / log tags | `UPPER_SNAKE` | `REFRESH_TOKEN_REUSED` |

HARD RULE: every name is English ASCII — files, folders, modules, route paths, JSON fields, query
params, DB tables, columns and enum values, env vars, job/queue/event names, cache tags, permission
keys, error codes. Localized text lives only in content: seed data, e-mail templates and message
catalogs.

## Exports

- **Named exports** everywhere: `export class ItemService`, `export const itemMapper = { ... }`. No default exports.

## No magic values

- No inline magic numbers/strings — named constants or config values from `#config/env`.
- **Single source of truth:** each constant (permission names, cache namespaces,
  status unions) is defined in exactly one module and imported everywhere.

## Import order

`node:` builtins → external packages → aliased internal (`#core/...`) → relative.
Enforced by ESLint import ordering; do not fight the formatter.

## ESLint

Flat config with type-aware rules:

```ts
// eslint.config.ts
export default tseslint.config(
  eslint.configs.recommended,
  tseslint.configs.strictTypeChecked,
  { languageOptions: { parserOptions: { projectService: true } } },
);
```

Flagship rule: `@typescript-eslint/no-floating-promises` (**error**) — every promise
is `await`ed, returned, or explicitly discarded with `void` + a comment. Also on:
`no-misused-promises`, `no-explicit-any`.

## Anti-patterns (greppable)

`: any` · `as unknown as` · `require(` · `.then(` · `../../` in imports · `enum ` ·
`process.env.` outside `#config/env` · `!` without an invariant comment.

See also: [development/clean-code-and-structure.md](development/clean-code-and-structure.md) ·
[development/testing.md](development/testing.md) · [standards/validation.md](standards/validation.md) ·
[architecture/folder-structure.md](architecture/folder-structure.md)
