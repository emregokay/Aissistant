<!-- Mirror of CLAUDE.md — keep both in sync -->
# mobile: agent instructions

Read `ai-context/INDEX.md` before generating code: it routes every task to the docs that govern it.
Flutter 3.47 · profile enterprise · state bloc · style cupertino-native

## Rules digest (subset of the INDEX Rules summary)

- **Layers:** a widget never imports `package:dio`, `package:drift`, a `*Source` or a `*Repository`; feature → feature imports are forbidden, shared code moves to `core/` ([architecture/architecture.md](ai-context/architecture/architecture.md)).
- **State:** one immutable state per view model; a response is applied only when its request id is current; liveness is checked after every `await`; an error never drops loaded data ([architecture/state-management.md](ai-context/architecture/state-management.md)).
- **Navigation:** typed route classes only — no `context.go('/...')` outside `lib/app/router/`; every external location passes `ExternalRouteResolver` and `PendingNavigation` ([architecture/navigation-and-deep-links.md](ai-context/architecture/navigation-and-deep-links.md)).
- **Data:** exactly one `Dio` in `api_client.dart`; `ApiClient` returns `Result<T>`; repositories never throw and map DTOs only in `*_repository_impl.dart`; no hard cast on server data ([standards/networking.md](ai-context/standards/networking.md), [standards/repositories-and-caching.md](ai-context/standards/repositories-and-caching.md)).
- **Errors:** `Failure` has exactly nine leaves; presentation renders `messageKey` → `AppLocalizations`, never `toString()`; every loading state has a terminal transition ([standards/error-handling.md](ai-context/standards/error-handling.md)).
- **Tokens:** no `Color(0x…)`, literal `EdgeInsets`, `Duration(` or `fontSize:` outside `lib/core/theme/`; a style pack edits only `style_pack.dart`; widgets never branch on a style name ([standards/design-tokens.md](ai-context/standards/design-tokens.md)).
- **Widgets:** features never instantiate a raw widget for a catalog role (`Scaffold(`, `TextField(`, `showDialog(`…); a catalog widget takes no `Color`/`TextStyle` parameter ([standards/component-system.md](ai-context/standards/component-system.md)).
- **Screens:** one `CustomScrollView` per screen; `AppRefresh > AppSkeleton > scroll view`; the skeleton waits 200 ms; an error is never rendered as an empty state ([standards/screen-anatomy-and-patterns.md](ai-context/standards/screen-anatomy-and-patterns.md), [standards/loading-empty-error-states.md](ai-context/standards/loading-empty-error-states.md)).

## Maintenance

Architecture or contract changed → update the relevant ai-context doc in the same task (triggers: `ai-context/MAINTENANCE_NOTES.md`).
