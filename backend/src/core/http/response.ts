export interface Envelope<T> { data: T; meta?: Record<string, unknown> }
export interface PaginationMeta { page: number; limit: number; total: number; totalPages: number; hasNext: boolean; hasPrev: boolean }
export interface Paginated<T> { data: T[]; meta: { pagination: PaginationMeta } }
export interface CursorPaginated<T> { data: T[]; meta: { cursor: { next: string | null; hasMore: boolean } } }

export function success<T>(data: T, meta?: Record<string, unknown>): Envelope<T> {
  return meta && Object.keys(meta).length > 0 ? { data, meta } : { data };   // never `meta: {}`
}
export function created<T>(data: T): Envelope<T> { return { data }; }        // pair with @HttpCode(201)
export function noContent(): undefined { return undefined; }                   // pair with @HttpCode(204): no body, not `{}`

export function paginated<T>(input: { data: T[]; page: number; limit: number; total: number }): Paginated<T> {
  const { data, page, limit, total } = input;
  const totalPages = Math.max(1, Math.ceil(total / limit));     // the last three fields are DERIVED here
  return {
    data,                                                        // data IS the array — never data.rows
    meta: { pagination: { page, limit, total, totalPages, hasNext: page < totalPages, hasPrev: page > 1 } },
  };
}

// Append-only resources (audit_logs, security_events, job_runs): never offset pages.
export function cursorPage<T>(input: { data: T[]; next: string | null }): CursorPaginated<T> {
  return { data: input.data, meta: { cursor: { next: input.next, hasMore: input.next !== null } } };
}
