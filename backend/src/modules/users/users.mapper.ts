import { z } from "zod";
export const publicUserSchema = z.object({ id: z.uuid(), displayName: z.string() }).meta({ id: "PublicUser" });
/** The caller's own account (`GET /me`, login and refresh bodies). Never the password hash. */
export const meSchema = z.object({ id: z.uuid(), username: z.string(), displayName: z.string(), createdAt: z.iso.datetime() }).meta({ id: "Me" });
export type MeDto = z.infer<typeof meSchema>;
export const userMapper = {
  toPublic: (u: { id: string; displayName: string }) => ({ id: u.id, displayName: u.displayName }),
  toMe: (u: { id: string; username: string; displayName: string; createdAt: Date }): MeDto =>
    ({ id: u.id, username: u.username, displayName: u.displayName, createdAt: u.createdAt.toISOString() }),
};
