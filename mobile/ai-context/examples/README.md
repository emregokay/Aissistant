# Examples

Reference implementations of the standards: the concrete "what done looks like" that the architecture
and standards docs point at. An example shows code; it never states a rule. When an example and a standard
disagree, the standard wins and the example is a defect to fix in the same PR.

## How to use an example

| Step | Action |
|---|---|
| 1 | Open the example named in the task-routing table of [../INDEX.md](../INDEX.md) or in the owning standard's `See also:` line |
| 2 | Copy the file skeleton under `lib/features/<feature>/` exactly as the tree in [../architecture/project-structure.md](../architecture/project-structure.md) shows it |
| 3 | Rename every placeholder together: `task` (file and variable stem, e.g. `order`), `tasks` (folder, route path, list names, e.g. `orders`), `Task` (class stem, e.g. `Order`) |
| 4 | Change only the domain: fields, endpoint paths, filter shape, copy keys. Keep the shape: layers, `Result<T>`, guards, `App*` widgets, typed routes |
| 5 | Run `dart run build_runner build --delete-conflicting-outputs`, then the tests the example lists |

HARD RULE: an example is copied and renamed, never re-designed; a feature that "simplifies" the layering
(skips the repository, swaps `App*` widgets for raw Material, adds a second state library) is rejected
in review regardless of size.

## Catalog

| Example | Shows | Rules owned by |
|---|---|---|
| [feature-example.md](feature-example.md) | one `task` feature through every layer: DTO, entity, sources, repository, view model, screens, routes, tests | [../architecture/architecture.md](../architecture/architecture.md) · [../standards/repositories-and-caching.md](../standards/repositories-and-caching.md) · [../architecture/state-management.md](../architecture/state-management.md) |
| [app-bootstrap-and-router.md](app-bootstrap-and-router.md) | `main.dart`, `bootstrap()`, `App`, `GoRouter` with shell, guards, observers, restoration, DI wiring | [../architecture/app-startup.md](../architecture/app-startup.md) · [../architecture/navigation-and-deep-links.md](../architecture/navigation-and-deep-links.md) · [../architecture/dependency-injection.md](../architecture/dependency-injection.md) |
| [api-client.md](api-client.md) | `ApiClient`, interceptor chain, refresh single-flight, retry, redaction, `Failure` mapping | [../standards/networking.md](../standards/networking.md) · [../standards/error-handling.md](../standards/error-handling.md) |
| [theme-and-tokens.md](theme-and-tokens.md) | `AppTheme.build()`, `AppTokens`, `AppStyle` slots, text theme, dark mode | [../standards/design-tokens.md](../standards/design-tokens.md) |
| [style-pack-swap.md](style-pack-swap.md) | replacing `AppStyle` values only — zero widget diffs | [../standards/design-tokens.md](../standards/design-tokens.md) · [../standards/design-language.md](../standards/design-language.md) |
| [list-screen-with-pagination.md](list-screen-with-pagination.md) | sliver list, skeleton over the real layout, cursor pagination, refresh outside the skeleton, empty/error/offline | [../standards/loading-empty-error-states.md](../standards/loading-empty-error-states.md) · [../standards/screen-anatomy-and-patterns.md](../standards/screen-anatomy-and-patterns.md) |
| [form-screen.md](form-screen.md) | validation timing, dependent field, submit contract, server field errors | [../standards/forms-and-validation.md](../standards/forms-and-validation.md) |
| [testing-recipes.md](testing-recipes.md) | repository unit test with a fake source, view-model test, widget test with overrides, golden, Patrol smoke | [../development/testing.md](../development/testing.md) |
| [offline-sync-queue.md](offline-sync-queue.md) | Drift outbox table, sync worker, conflict handling | [../standards/offline-first-sync.md](../standards/offline-first-sync.md) |

## Which standard owns a value you see in an example

| Value in the code | Owner — change it there, then update the example |
|---|---|
| Timeouts, retry counts, header names, envelope shape | [../standards/networking.md](../standards/networking.md) |
| `Failure` leaves, `Result<T>`, which `Failure` a status maps to | [../standards/error-handling.md](../standards/error-handling.md) |
| DTO annotations, `unknown` enum members, mapper placement | [../standards/models-and-serialization.md](../standards/models-and-serialization.md) |
| Cache TTLs, `CacheKey`, invalidation on mutation, `PagedResult`, page size `20` | [../standards/repositories-and-caching.md](../standards/repositories-and-caching.md) |
| `StorageKeys`, Drift tables, wipe-on-logout list | [../standards/local-storage-and-offline.md](../standards/local-storage-and-offline.md) |
| Request-id guard, `mounted`/`isClosed` check, optimistic rollback, `AsyncValue` mapping | [../architecture/state-management.md](../architecture/state-management.md) |
| Provider / registration kind and lifetime | [../architecture/dependency-injection.md](../architecture/dependency-injection.md) |
| Route paths, guard order, `restorationScopeId`, observers | [../architecture/navigation-and-deep-links.md](../architecture/navigation-and-deep-links.md) |
| `bootstrap()` step order, `navigationReady`, deferred init | [../architecture/app-startup.md](../architecture/app-startup.md) |
| Spacing, radius, colors, durations (`context.tokens`, `context.style`, `AppMotion`) | [../standards/design-tokens.md](../standards/design-tokens.md) · [../standards/motion-and-haptics.md](../standards/motion-and-haptics.md) |
| `App*` widget names and variants | [../standards/component-system.md](../standards/component-system.md) |
| Skeleton guard 200 ms, empty-state variants, keep-last-data | [../standards/loading-empty-error-states.md](../standards/loading-empty-error-states.md) |
| ARB keys, `context.l10n`, formatters | [../standards/i18n-and-formatting.md](../standards/i18n-and-formatting.md) |
| Test file names, fakes, golden scenarios, coverage gate | [../development/testing.md](../development/testing.md) |

## Growing the examples with real features

The generic `task` examples are scaffolding. They are replaced, not accumulated.

| Rule | Value |
|---|---|
| Replace, do not add | when the first real feature ships, `examples/feature-example.md` is rewritten as a walk-through of that feature's actual files; the `task` version is deleted |
| Floor | one example per screen type that ships (List, Detail, Form, ModalFlow — [../standards/screen-anatomy-and-patterns.md](../standards/screen-anatomy-and-patterns.md)); one per cross-cutting mechanism (bootstrap, API client, theme) |
| Header | every real-feature example starts with `Source of truth: <paths>` and `Verified: <YYYY-MM-DD> @ <short sha>` — the reader can diff the example against the code |
| Freshness | an example whose snippets no longer match the files in its `Source of truth` line for more than one release is a defect, fixed in the same PR as the next change to that feature ([../development/dev-workflow.md](../development/dev-workflow.md)) |
| Extension recipe | each feature example ends with "Extending it: add `<verb> <noun>`" — the ordered file list for one more endpoint, following [../development/feature-checklist.md](../development/feature-checklist.md) |
| Length | an example stays ≤ 250 lines (320 absolute); a longer one is split by layer (data vs presentation), never truncated |

HARD RULE: an example never documents a rule violation as acceptable ("the cache lives in the source here,
tolerated"); the code is fixed first, then the example is written from the fixed code.

## Anti-patterns

- A "Deviations from the rules" table in an example — fix the code, then document.
- `examples/feature-example-v2.md` or `examples/<feature>-example.md` added beside the generic one instead of replacing it.
- An example with a rule sentence that the owning standard does not contain — the standard is updated first.
- A snippet with `Color(0x`, `EdgeInsets.all(13)`, `Duration(milliseconds:`, `Scaffold(`, `context.go('/` — the example teaches the violation.
- A real-feature example without `Verified: <date> @ <sha>`.
- A copied example whose `task` placeholders were half-renamed (`OrderDto` next to `task_remote_source.dart`).

See also: [../INDEX.md](../INDEX.md) · [../PROJECT_MAP.md](../PROJECT_MAP.md) · [../development/feature-checklist.md](../development/feature-checklist.md) · [../development/ai-rules.md](../development/ai-rules.md) · [../standards/design-craft.md](../standards/design-craft.md)
