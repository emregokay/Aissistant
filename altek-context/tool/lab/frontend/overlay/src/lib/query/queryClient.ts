import { QueryClient } from "@tanstack/react-query";
import { ApiError } from "@altek/ui/lib/problem";

/** The defaults of standards/data-fetching.md: Query is the only retry owner, a 4xx is not retried. */
const transient = (error: unknown) =>
  error instanceof ApiError && (error.status === 0 || [408, 429, 502, 503, 504].includes(error.status));

export const queryClient = new QueryClient({
  defaultOptions: {
    queries: {
      retry: (count, error) => transient(error) && count < 2,
      refetchOnWindowFocus: false,
    },
  },
});

/**
 * `placeholderData` for a page step: keeps the rows only when the previous key's last element equals
 * `params` ignoring page and limit. A filter, search or sort change drops them and the skeleton returns.
 */
export function keepPreviousPage(params: Record<string, unknown>) {
  const same = (value: unknown) => {
    const { page: _page, limit: _limit, ...rest } = (value ?? {}) as Record<string, unknown>;
    return JSON.stringify(rest);
  };
  return <TData,>(previous: TData | undefined, query: { queryKey: readonly unknown[] } | undefined): TData | undefined => {
    const last = query?.queryKey.at(-1);
    return previous !== undefined && same(last) === same(params) ? previous : undefined;
  };
}
