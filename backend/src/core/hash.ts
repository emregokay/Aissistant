import { argon2, randomBytes, timingSafeEqual } from "node:crypto";

// The single hash service (security/auth.md): argon2id from node:crypto, no native addon. Parameters: OWASP's
// argon2id baseline (19 MiB, 2 passes, 1 lane). Output is a PHC string, so the parameters travel with the hash
// and a later raise re-hashes on the next successful login without breaking existing rows.
const PARAMS = { memory: 19_456, passes: 2, parallelism: 1, tagLength: 32 } as const;
const PREFIX = `$argon2id$v=19$m=${PARAMS.memory},t=${PARAMS.passes},p=${PARAMS.parallelism}$`;
const b64 = (buf: Buffer) => buf.toString("base64").replace(/=+$/u, "");

const derive = (message: string, nonce: Buffer, p: { memory: number; passes: number; parallelism: number; tagLength: number }) =>
  new Promise<Buffer>((resolve, reject) => {
    argon2("argon2id", { message, nonce, ...p }, (error, key) => (error ? reject(error) : resolve(key)));
  });

export async function hash(plain: string): Promise<string> {
  const salt = randomBytes(16);
  return PREFIX + b64(salt) + "$" + b64(await derive(plain, salt, PARAMS));
}

const PHC = /^\$argon2id\$v=19\$m=(\d+),t=(\d+),p=(\d+)\$([A-Za-z0-9+/]+)\$([A-Za-z0-9+/]+)$/u;

/** Constant-time compare; a malformed hash verifies nothing and never throws. */
export async function verify(plain: string, stored: string): Promise<boolean> {
  const m = PHC.exec(stored);
  if (!m) return false;
  const expected = Buffer.from(m[5] ?? "", "base64");
  const actual = await derive(plain, Buffer.from(m[4] ?? "", "base64"),
    { memory: Number(m[1]), passes: Number(m[2]), parallelism: Number(m[3]), tagLength: expected.length });
  return actual.length === expected.length && timingSafeEqual(actual, expected);
}

/** A hash made with weaker parameters than today's: re-hash after the next successful verify. */
export const needsRehash = (stored: string): boolean => !stored.startsWith(PREFIX);

/** Login always verifies, also for an unknown name, against this constant (security/account-flows.md): timing reveals nothing. */
export const DUMMY_PASSWORD_HASH = "$argon2id$v=19$m=19456,t=2,p=1$edn7mnXHTNmPkeRWhJyE6Q$2X4gRbSniq+YhdjN5MoUWF4iJ4uhAEWjBmT0o/WP8xM";
