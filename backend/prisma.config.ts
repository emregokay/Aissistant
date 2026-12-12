import "dotenv/config";
import { defineConfig } from "prisma/config";

// Prisma 7: the datasource URL lives here, not in schema.prisma. `prisma migrate deploy` runs in the
// deploy step with the migrate role's connection string read from its root-owned 0400 file
// (database/roles-and-probes.md); the processes run with their own role's DATABASE_URL. `prisma generate`
// (postinstall, build, CI install) needs no database, and prisma's `env()` helper throws when the
// variable is unset — so the URL is passed only when present; a migrate command without it fails in Prisma.
const url = process.env.DATABASE_URL;

export default defineConfig({
  schema: "prisma/schema.prisma",
  migrations: {
    path: "prisma/migrations",
  },
  ...(url ? { datasource: { url } } : {}),
});
