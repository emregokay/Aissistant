import { ApiError } from "@altek/ui/lib/problem";

/** Minimal version of the client in standards/api-client.md: the only file that calls fetch. */
export interface PaginationMeta {
  page: number;
  limit: number;
  total: number;
  totalPages: number;
  hasNext: boolean;
  hasPrev: boolean;
}

export interface Page<T> {
  rows: T[];
  pagination: PaginationMeta;
}

export interface RequestOptions {
  params?: Record<string, string | number | boolean | undefined | null>;
  signal?: AbortSignal | undefined;
}

async function request<T>(method: string, path: string, body?: unknown, options: RequestOptions = {}): Promise<T> {
  const query = new URLSearchParams();
  for (const [key, value] of Object.entries(options.params ?? {})) {
    if (value !== undefined && value !== null && value !== "") query.set(key, String(value));
  }
  const qs = query.size > 0 ? `?${query}` : "";
  const init: RequestInit = { method, headers: { accept: "application/json" } };
  if (options.signal) init.signal = options.signal;
  if (body !== undefined) {
    init.headers = { accept: "application/json", "content-type": "application/json" };
    init.body = JSON.stringify(body);
  }
  let response: Response;
  try {
    response = await fetch(`/api${path}${qs}`, init);
  } catch (error) {
    if (error instanceof DOMException && error.name === "AbortError") throw error;
    throw new ApiError({ status: 0, code: "NETWORK" });
  }
  const json = (await response.json().catch(() => null)) as {
    data?: unknown;
    meta?: { pagination?: PaginationMeta };
    error?: { code?: string; message?: string; details?: unknown; requestId?: string };
  } | null;
  if (!response.ok) {
    throw new ApiError({
      status: response.status,
      code: json?.error?.code ?? `HTTP_${response.status}`,
      serverMessage: json?.error?.message ?? null,
      details: json?.error?.details,
      requestId: json?.error?.requestId ?? response.headers.get("x-request-id"),
    });
  }
  if (json?.meta?.pagination) return { rows: json.data, pagination: json.meta.pagination } as T;
  return json?.data as T;
}

export const api = {
  get: <T>(path: string, options?: RequestOptions) => request<T>("GET", path, undefined, options),
  post: <T>(path: string, body?: unknown, options?: RequestOptions) => request<T>("POST", path, body, options),
  patch: <T>(path: string, body?: unknown, options?: RequestOptions) => request<T>("PATCH", path, body, options),
  del: <T>(path: string, options?: RequestOptions) => request<T>("DELETE", path, undefined, options),
};
