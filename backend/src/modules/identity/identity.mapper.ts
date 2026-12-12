import { z } from "zod";
import { meSchema, userMapper } from "#modules/users/index.js";
import type { SessionBundle } from "./identity.service.js";

/** Bearer-mode login/refresh body (security/auth.md §Mobile flow). */
export const sessionBundleSchema = z.object({
  user: meSchema,
  tokenDelivery: z.literal("json"),
  accessToken: z.string(),
  refreshToken: z.string(),
  accessTokenExpiresAt: z.number().int(),          // epoch ms
}).meta({ id: "SessionBundle" });

export const identityMapper = {
  toSessionBundle: (b: SessionBundle): z.infer<typeof sessionBundleSchema> => ({
    user: userMapper.toMe(b.user), tokenDelivery: "json",
    accessToken: b.accessToken, refreshToken: b.refreshToken, accessTokenExpiresAt: b.accessTokenExpiresAt,
  }),
};
