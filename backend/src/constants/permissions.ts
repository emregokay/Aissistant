// Permission catalog. Domain permissions are added with the domain modules; one placeholder keeps PermKey a real union.
export const PERMS = {
  SYSTEM_ADMIN: "system.admin",
} as const;
export type PermKey = (typeof PERMS)[keyof typeof PERMS];
export const DANGEROUS_PERMS: ReadonlySet<PermKey> = new Set<PermKey>();
