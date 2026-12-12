import { createHash, randomBytes } from "node:crypto";

// UUID v7 (RFC 9562): 48-bit Unix ms timestamp, version 7, variant 10, the rest random. Devices mint the ids of
// syncable rows; the server only mints them for seed data and tests.
function format(timestampMs: number, rest: Buffer): string {
  const bytes = Buffer.alloc(16);
  bytes.writeUIntBE(timestampMs, 0, 6);
  rest.copy(bytes, 6, 0, 10);
  bytes[6] = (bytes[6]! & 0x0f) | 0x70;
  bytes[8] = (bytes[8]! & 0x3f) | 0x80;
  const hex = bytes.toString("hex");
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

export const uuidv7 = (now: number = Date.now()): string => format(now, randomBytes(10));

/** A stable v7-shaped id for seed rows: the same `key` always gives the same id, so a re-run finds its rows. */
export const uuidv7From = (key: string, timestampMs: number): string =>
  format(timestampMs, createHash("sha256").update(key).digest());
