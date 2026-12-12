// npm run bootstrap:owner — creates the one user from OWNER_USERNAME / OWNER_PASSWORD (operations/scripts.md §Bootstrap).
// Idempotent: a second run with the same values changes nothing; a new OWNER_PASSWORD re-hashes and revokes every session.
// The password is hashed with argon2id (#core/hash) and never stored, printed or logged.
import { env } from "#config/env.js";
import { buildClient } from "#db/index.js";
import { bootstrapOwner } from "#modules/identity/index.js";

if (!env.OWNER_USERNAME || !env.OWNER_PASSWORD) {
  console.error("OWNER_BOOTSTRAP_REFUSED: set OWNER_USERNAME and OWNER_PASSWORD (min 12 chars) in the environment");
  process.exit(1);
}
const db = buildClient();
try {
  const outcome = await bootstrapOwner(db, { username: env.OWNER_USERNAME, password: env.OWNER_PASSWORD });
  console.log(`OWNER_${outcome.toUpperCase()} username=${env.OWNER_USERNAME}`);
} catch (error) {
  console.error("OWNER_BOOTSTRAP_FAILED", error instanceof Error ? error.message : error);
  process.exitCode = 1;
} finally {
  await db.$disconnect();
}
process.exit(process.exitCode ?? 0);
