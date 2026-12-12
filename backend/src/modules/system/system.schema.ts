import { z } from "zod";

export const healthSchema = z.object({ status: z.literal("ok"), uptime: z.number() }).meta({ id: "Health" });
export const readySchema = z.object({
  status: z.enum(["ready", "unavailable"]),
  checks: z.object({ db: z.boolean(), redis: z.boolean(), migrations: z.enum(["ok", "pending", "ahead", "unknown"]) }),
}).meta({ id: "Ready" });
export type ReadyData = z.infer<typeof readySchema>;
