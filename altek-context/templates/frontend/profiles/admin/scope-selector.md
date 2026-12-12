# Scope selector

> Template note (delete on generation): generate this doc when `frontend.scope_selector` is true.

One sign-in works inside several companies, branches or stores.

A multi-company user on a tablet could neither see nor change the company, because the slot was hidden below 1024 px. A scope remembered only in storage made every pasted link a lie.

HARD RULE: the active scope is part of every scoped query key AND request, so cache and request can never disagree. Otherwise a switch shows the previous scope's rows from cache: a data-leak class of bug.

## The value

- ONE URL parameter, written with `replace`, validated on every read against the session's grants. A stale bookmark naming a scope the user can no longer read is ignored, not sent.
- A remembered default in `localStorage` is only a default; the URL wins.

## Changing it

Clears `page` and selection, invalidates scoped queries and re-enters skeletons, with no previous data.

## Visible

| Scopes held | Topbar |
|---|---|
| None | Nothing |
| One | A plain name |
| Several | A select; same-name scopes told apart by code |

It stays visible at all times, with a home in the mobile drawer header.

## Scope is not a filter

- It is never a filter chip, never counted by `hasActiveFilters`, never cleared by clear-all and never stored in saved views.
- An empty scoped list names its scope.
- Exports state it.
- Time ranges evaluate in the scope's timezone, not the browser's.

"All / Mine" is the same idea at a smaller size: a segmented control bound to its own param (`?scope=mine`), announced by the screen, not a chip.

## Anti-patterns

- A query key without the scope.
- A scope in context state only.
- Saved views that restore a scope the person no longer holds.

See also: [standards/admin-shell.md](standards/admin-shell.md) · [standards/filters-and-search.md](standards/filters-and-search.md) · [standards/data-fetching.md](standards/data-fetching.md)
