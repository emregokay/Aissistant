import type { ReactNode } from "react";

/** Application-owned. The lab grants everything except what a test denies through this global. */
declare global {
  interface Window {
    __LAB_DENIED__?: readonly string[];
  }
}

const can = (permission: string) => !(window.__LAB_DENIED__ ?? []).includes(permission);

export function usePermissions() {
  return { can };
}

export function Can({ permission, children }: { permission: string; children: ReactNode }) {
  return usePermissions().can(permission) ? <>{children}</> : null;
}
