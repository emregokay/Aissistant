# List state: `useListParams`

> Template note (delete on generation): instantiated as `standards/kit-list-params.md`.

The kit's catalogue prints `hooks/useListParams` and the package does not ship it: this project writes it, and this is the code. It ran behind the list page's sort, filter, search, paging and page-size checks in a real browser.

Filters, search, sort and page live in the URL. A value equal to its default leaves the URL; any change but paging returns to page one. `query` is what the API takes: `sortBy` and `sortOrder`, never one `sort` key, because the API drops an unknown param without an error.

```ts
// src/hooks/useListParams.ts
import { useMemo } from "react";
import { useSearchParams } from "react-router";

export interface ListParamsConfig<F extends Record<string, string>> {
  defaultSort: string;
  defaultOrder?: "asc" | "desc";
  defaultLimit?: number;
  filters: F;
}

export function useListParams<F extends Record<string, string>>(config: ListParamsConfig<F>) {
  const [params, setParams] = useSearchParams();
  const defaultOrder = config.defaultOrder ?? "asc";
  const defaultLimit = config.defaultLimit ?? 25;
  const signature = JSON.stringify(config.filters);
  const defaults = useMemo(() => JSON.parse(signature) as F, [signature]);

  // From the URL as it is NOW, not as this render saw it: SearchInput's debounce fires a callback from the
  // render it began in, and React Router's functional setter starts from that render's params.
  const write = (changes: Record<string, string | number | undefined>, keepPage = false) => {
    const next = new URLSearchParams(window.location.search);
    for (const [key, value] of Object.entries(changes)) {
      if (value === undefined) next.delete(key);
      else next.set(key, String(value));
    }
    if (!keepPage) next.delete("page");
    setParams(next, { replace: true });
  };

  const filters = Object.fromEntries(
    Object.keys(defaults).map((name) => [name, params.get(name) ?? defaults[name] ?? ""]),
  ) as F;
  const search = params.get("q") ?? "";
  const pageRaw = Number.parseInt(params.get("page") ?? "1", 10);
  const limitRaw = Number.parseInt(params.get("limit") ?? String(defaultLimit), 10);
  const order = params.get("sortOrder");

  const page = Number.isFinite(pageRaw) && pageRaw > 0 ? pageRaw : 1;
  const limit = Number.isFinite(limitRaw) && limitRaw > 0 ? Math.min(limitRaw, 100) : defaultLimit;
  const sortBy = params.get("sortBy") ?? config.defaultSort;
  const sortOrder: "asc" | "desc" = order === "asc" || order === "desc" ? order : defaultOrder;

  return {
    page,
    limit,
    search,
    sortBy,
    sortOrder,
    /** What the API takes: sortBy + sortOrder, never one `sort` key. */
    query: { page, limit, q: search, sortBy, sortOrder, ...filters },
    filters,
    hasActiveFilters:
      search.trim() !== "" || Object.keys(defaults).some((name) => (filters[name] ?? "") !== (defaults[name] ?? "")),
    setPage: (page: number) => write({ page: page > 1 ? page : undefined }, true),
    setSize: (next: { limit: number; page: number }) =>
      write({ limit: next.limit === defaultLimit ? undefined : next.limit, page: next.page > 1 ? next.page : undefined }, true),
    setSearch: (value: string) => write({ q: value.trim() === "" ? undefined : value }),
    setSort: (sortBy: string, sortOrder: "asc" | "desc") =>
      write({ sortBy: sortBy === config.defaultSort ? undefined : sortBy, sortOrder: sortOrder === defaultOrder ? undefined : sortOrder }),
    setFilter: (name: keyof F & string, value: string) =>
      write({ [name]: value === (defaults[name] ?? "") ? undefined : value }),
    setFilters: (changes: Partial<Record<keyof F & string, string>>) =>
      write(Object.fromEntries(Object.entries(changes).map(([name, value]) => [name, value === (defaults[name] ?? "") ? undefined : (value as string)]))),
    clearFilters: () => {
      const next = new URLSearchParams(window.location.search);
      for (const name of [...Object.keys(defaults), "q", "page"]) next.delete(name);
      setParams(next, { replace: true });
    },
  };
}
```

HARD RULE: `write` starts from `window.location.search`, not from React Router's functional setter. `SearchInput`'s debounce fires a callback from the render it began in, and the functional setter starts from that render's params: a filter removed during the debounce comes back.

See also: [examples/admin-users-page.md](examples/admin-users-page.md) · [standards/kit-pitfalls.md](standards/kit-pitfalls.md)
