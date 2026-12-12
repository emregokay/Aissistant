import { z } from "zod";
export const publicUserSchema = z.object({ id: z.uuid(), displayName: z.string() }).meta({ id: "PublicUser" });
export const userMapper = { toPublic: (u: { id: string; displayName: string }) => ({ id: u.id, displayName: u.displayName }) };
