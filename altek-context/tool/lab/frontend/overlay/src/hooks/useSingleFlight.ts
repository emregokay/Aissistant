import { useCallback, useRef } from "react";

/** standards/write-safety.md: a second press in the same tick is dropped. `isPending` flips one render late. */
export function useSingleFlight<A extends unknown[], R>(run: (...args: A) => Promise<R>) {
  const busy = useRef(false);
  const latest = useRef(run);
  latest.current = run;
  return useCallback(async (...args: A): Promise<R | undefined> => {
    if (busy.current) return undefined;
    busy.current = true;
    try {
      return await latest.current(...args);
    } finally {
      busy.current = false;
    }
  }, []);
}
