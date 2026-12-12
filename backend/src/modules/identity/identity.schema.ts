import { z } from "zod";

// Bodies are strict (standards/validation.md). The username is normalised exactly as bootstrap:owner stores it.
export const loginSchema = z.strictObject({
  username: z.string().trim().toLowerCase().min(1).max(64),
  password: z.string().min(1).max(256),
});
export type LoginInput = z.infer<typeof loginSchema>;

export const refreshSchema = z.strictObject({ refreshToken: z.string().min(1).max(4096) });
export type RefreshInput = z.infer<typeof refreshSchema>;
