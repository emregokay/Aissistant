export const PERMS = {
  COMMENT_READ: "comment.read",
  COMMENT_WRITE: "comment.write",
  COMMENT_MODERATE: "comment.moderate",
  CONTACT_MERGE: "contacts.merge",
} as const;
export type PermKey = (typeof PERMS)[keyof typeof PERMS];
export const DANGEROUS_PERMS: ReadonlySet<PermKey> = new Set([PERMS.CONTACT_MERGE]);
