import { useEffect, type RefObject } from "react";

/** standards/admin-shell.md §Sticky rules. Application-owned: the kit has no such hook. */
export function useSmartSticky(ref: RefObject<HTMLElement | null>, gap = 24) {
  useEffect(() => {
    const element = ref.current;
    const scroller = element?.closest("main");
    if (!element || !scroller) return;
    const place = () => {
      element.style.position = "sticky";
      element.style.top = `${Math.min(gap, scroller.clientHeight - element.offsetHeight - gap)}px`;
    };
    place();
    const observer = new ResizeObserver(place);
    observer.observe(element);
    observer.observe(scroller);
    return () => observer.disconnect();
  }, [ref, gap]);
}
