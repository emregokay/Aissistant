import "reflect-metadata";
import { setTimeout as sleep } from "node:timers/promises";
import { ERROR_MESSAGE, Errors } from "#core/errors/index.js";
import { clearAttempts, hitAttempt, readAttempts } from "#core/security/attempts.js";
import { isRedisUp, redis } from "#infra/redis.js";

// The counters of security/account-flows.md, against Redis and with Redis stopped.
const mode = process.argv[2];
let fails = 0, passes = 0;
const check = (name: string, ok: boolean, got?: unknown) => {
  if (ok) passes += 1; else fails += 1;
  console.log(`${ok ? "PASS" : "FAIL"} [attempts ${mode}] ${name}${ok ? "" : "  ::  " + JSON.stringify(got)?.slice(0, 300)}`);
};
const key = `lab:attempts:${Date.now()}`;

if (mode === "redis") {
  for (let i = 0; i < 100 && !isRedisUp(); i += 1) await sleep(50);
  check("Redis is up: this run measures the shared store", isRedisUp());
  check("the first hit counts one", (await hitAttempt(key, 100)) === 1);
  const first = await redis.ttl(key);
  check("the first hit arms the window", first > 0 && first <= 100, first);
  check("the second hit counts two", (await hitAttempt(key, 900)) === 2);
  const second = await redis.ttl(key);
  check("a later hit does not move the window: nobody keeps a cooldown shut by asking", second > 0 && second <= first, [first, second]);
  check("another process's read sees the count", (await readAttempts(key)) === 2);
  check("the count lives in Redis, not in this process", (await redis.get(key)) === "2");
  await clearAttempts(key);
  check("clear empties it", (await readAttempts(key)) === 0 && (await redis.get(key)) === null);
  const stuck = `${key}:stuck`;
  await redis.set(stuck, "3");
  check("a key left with no TTL gets one at its next hit", (await hitAttempt(stuck, 100)) === 4 && (await redis.ttl(stuck)) > 0);
  await redis.del(stuck);
  const locked = Errors.forbidden("USER_LOCKED");
  check("USER_LOCKED is a 403 with its own sentence", locked.statusCode === 403 && ERROR_MESSAGE.USER_LOCKED.length > 0, locked.statusCode);
}
if (mode === "redis-down") {
  check("Redis is down: this run measures the stand-in", !isRedisUp());
  check("a hit does not throw and counts", (await hitAttempt(key, 100)) === 1 && (await hitAttempt(key, 100)) === 2);
  check("the read follows", (await readAttempts(key)) === 2);
  await clearAttempts(key);
  check("clear empties it", (await readAttempts(key)) === 0);
  const short = `${key}:short`;
  await hitAttempt(short, -1);
  await sleep(5);
  check("the stand-in's window ends too", (await readAttempts(short)) === 0);
}
console.log(`[attempts ${mode}] ${passes} passed, ${fails} failed`);
process.exit(fails ? 1 : 0);
