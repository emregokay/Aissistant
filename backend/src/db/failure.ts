import { Prisma } from "#generated/prisma/client.js";

export interface DbFailure { code?: string; sqlState?: string; fields: readonly string[] }
type Cause = { originalCode?: string; code?: string; constraint?: { index?: string } };

// Public field names per unique index or foreign key a client can hit: column names stay out of the answer. Not listed → [].
export const CONSTRAINT_FIELDS: Readonly<Record<string, readonly string[]>> = {};

export function dbFailure(error: unknown): DbFailure | undefined {
  if (error instanceof Prisma.PrismaClientInitializationError) return { code: error.errorCode, fields: [] };
  if (!(error instanceof Prisma.PrismaClientKnownRequestError)) return undefined;
  const cause = (error.meta as { driverAdapterError?: { cause?: Cause } } | undefined)?.driverAdapterError?.cause;
  return { code: error.code, sqlState: cause?.originalCode ?? cause?.code, fields: CONSTRAINT_FIELDS[cause?.constraint?.index ?? ""] ?? [] };
}
