# API Client

One fetch-based client. `src/lib/api/client.ts` is the ONLY HTTP layer.

HARD RULE: `src/lib/api/client.ts` is the only file that calls `fetch` (or XHR).
Pages, components, hooks, and stores never issue HTTP directly.
HARD RULE: no service-class layer. Domain request fns live in
`features/<domain>/api.ts` as plain functions calling `api.*`; query factories
([standards/data-fetching.md](standards/data-fetching.md)) may also call `api.*` directly.

## Public surface

```ts
// src/lib/api/client.ts — public contract (sketch)
import { env } from "@/lib/env";
import type { ApiError, CursorPage, Envelope, Page } from "./types"; // shapes: standards/types-dtos-and-codegen.md

interface RequestOptions {
  params?: Record<string, unknown>;   // buildParams/omitEmptyQuery applied
  signal?: AbortSignal;               // TanStack Query's signal flows in here
  timeoutMs?: number;                 // default 15_000
  headers?: Record<string, string>;
}

async function request<T>(method: string, path: string, body?: unknown,
  opts: RequestOptions = {}): Promise<T> { /* pipeline below */ }

export const api = {
  get:   <T>(path: string, opts?: RequestOptions) => request<T>("GET", path, undefined, opts),
  post:  <T>(path: string, body?: unknown, opts?: RequestOptions) => request<T>("POST", path, body, opts),
  patch: <T>(path: string, body?: unknown, opts?: RequestOptions) => request<T>("PATCH", path, body, opts),
  put:   <T>(path: string, body?: unknown, opts?: RequestOptions) => request<T>("PUT", path, body, opts),
  del:   <T>(path: string, opts?: RequestOptions) => request<T>("DELETE", path, undefined, opts),
};
```

## Fixed request pipeline (the "interceptor")

`fetch` has no interceptor chain — `request()` IS the interceptor. Cross-cutting
behavior is added by editing `request()`, never by wrapping callers. Order is fixed:

- **URL** — `env.API_BASE_URL` + path + `buildParams(params)` via `URLSearchParams`.
  Components never read `import.meta.env`; only `src/lib/env.ts` does.
- **Headers** — `request()` builds every header, and feature code never sets one.
  `opts.headers` is merged FIRST, so the computed rows still win.

| Header | Sent on | Why |
|---|---|---|
| `accept: application/json` | every request | |
| `content-type: application/json` | only when a JSON body is sent; never on `FormData` | a JSON content type with an empty body is a 400 on the NestJS/Fastify backend variant (`FST_ERR_CTP_EMPTY_JSON_BODY`), e.g. a bodiless `POST /auth/refresh` |
| `x-request-id: crypto.randomUUID()` | every request | the backend adopts it as `requestId`, logs it and echoes it back. It is listed in the backend CORS `allowedHeaders`, but `x-trace-id` is not |
<!-- IF:auth.enabled -->
| `x-app-platform: WEB` | every request in cookie mode (the legacy bearer adapter omits it) | selects the backend cookie transport. Without it, login answers with the tokens in the JSON body and sets no cookie, so the next call is 401. Do not send it in bearer mode: `WEB` makes a cookie-enabled backend strip the tokens from the body |
| `x-csrf-token` | POST / PUT / PATCH / DELETE in cookie mode | read from the JS-readable `csrf` cookie each time a request is built, and read AGAIN for the post-refresh replay, because the cookie rotates on every refresh |
<!-- /IF -->

<!-- IF:auth.enabled -->
- **Auth** — `credentials: "include"` (httpOnly cookies carry the session); writes carry
  `x-csrf-token` (header table above). Full contract: [standards/auth-and-security.md](standards/auth-and-security.md).
<!-- /IF -->
- **Timeout** — 15 s default:
  `AbortSignal.any([opts.signal, AbortSignal.timeout(timeoutMs)].filter(Boolean))`.
<!-- IF:auth.enabled -->
- **401** — single-flight refresh, then retry the original request exactly once
  (`retried` flag) — [standards/auth-and-security.md](standards/auth-and-security.md).
<!-- /IF -->
- **Retry** — none; reads retry in TanStack Query ([standards/data-fetching.md](standards/data-fetching.md)); a
  429's `Retry-After` is parsed into `ApiError.details.retryAfterSeconds`.
- **Envelope** — 2xx unwraps `Envelope<T>` → returns `json.data`; a list body is lifted:
  `meta.pagination` → `Page<T>` (`{ rows, pagination }`), `meta.cursor` → `CursorPage<T>`
  (`{ rows, next, hasMore }`). Callers never name the envelope.
- **Errors** — everything non-2xx normalizes to a thrown `ApiError`.

## Error normalization

- Non-2xx: parse the body; throw `ApiError { code, message, details?, status, requestId }`.
  Unparseable body → `code: "http_<status>"`. Network failure → `"network_error"`;
  timeout abort → `"timeout"`; both carry `status: 0`.
- `requestId` = the response `x-request-id` header, falling back to the id this request sent
  (which is all there is for `network_error` and `timeout`).
- Rethrow an `AbortError` raised by the caller's own `signal` untouched. A cancellation is not
  a failure and must not reach monitoring or error UI. Only the timeout signal (`TimeoutError`)
  maps to `"timeout"`.
- HARD RULE: the client never throws a raw `Response`, string, or `TypeError`; the caller's
  own `AbortError` is the single pass-through. Callers rely on `err instanceof ApiError` /
  typed `Register` errors.

## Retry policy

Idempotency keys are minted per intent by the caller, never inside `request()`: [standards/write-safety.md](standards/write-safety.md).

`request()` sends once. Read retries (transient statuses, `Retry-After`) are the `QueryClient`
defaults in [standards/data-fetching.md](standards/data-fetching.md) — the only retry owner.

HARD RULE: writes are never auto-retried; unbounded retry loops are forbidden.

## Query param helpers

```ts
export function omitEmptyQuery<T extends Record<string, unknown>>(obj: T): Partial<T>;
// drops "", null, undefined, and the "all" sentinel

// `sortBy` and `sortOrder` are the API's names: it drops an unknown param without an error, so `sort=` answers an unsorted list.
export function buildParams({ page = 1, limit = {{DEFAULT_PAGE_SIZE}}, sortBy, sortOrder, q, ...filters } = {}) {
  return omitEmptyQuery({ page, limit, sortBy, sortOrder, q, ...filters });
}
```

URLs are built by the client from `path` + `params` — string-concatenated query
strings in pages are forbidden.

## Uploads with progress

`fetch` cannot report upload progress cross-browser (request streams are
Chromium-only), so the client exports an XHR-based escape hatch:

```ts
export function apiUpload<T>(path: string, form: FormData,
  opts?: { onProgress?: (pct: number) => void; signal?: AbortSignal }): Promise<T>;
```

Same base URL, credentials, the header set above (minus `content-type`), envelope unwrap,
and `ApiError` normalization as `request()`. Never set `content-type` on `FormData` — the
browser writes the multipart boundary. `onProgress` feeds the `FileUpload` component.

<!-- IF:modules.uploads -->
## Large files: presigned direct upload (backend Path B)

Files over 5 MB never pass through the API. `POST /uploads/intents` returns a presigned PUT,
the browser PUTs the bytes to storage, and `POST /uploads/:id/complete` hands the upload over.
Verification runs asynchronously (`UPLOADED` → `READY` | `REJECTED`). A domain entity
references an upload only after `READY`.

```ts
// src/lib/api/client.ts — next to apiUpload; putToStorage is the second XHR escape hatch
export interface PresignedUpload { url: string; method?: "PUT"; headers?: Readonly<Record<string, string>> }
export function putToStorage(intent: PresignedUpload, body: Blob,
  opts?: { onProgress?: (pct: number) => void; signal?: AbortSignal }): Promise<void>;
export function waitUntilReady(uploadId: string,
  opts?: { signal?: AbortSignal; timeoutMs?: number }): Promise<void>; // default 180_000
```

| Decision | Reason |
|---|---|
| XHR, not `fetch` | upload progress; a 40 MB file behind a spinner looks like a frozen tab |
| `withCredentials = false`; no `x-csrf-token` / `x-request-id` / `x-app-platform` on a cross-origin URL | the signature is the grant; credentials or unsigned custom headers fail the bucket's CORS preflight |
| headers copied exactly from `intent.headers`; skip headers the browser forbids (`content-length`, `host`, `origin`) | S3 refuses a `Content-Type` that differs from the signature |
| never retried automatically | a half-sent body cannot resume; the user retries per file ([standards/widget-catalog.md](standards/widget-catalog.md) §5) |
| `signal` already aborted → reject at once | `xhr.abort()` before `send()` fires no event, so the promise would stay pending forever |
| progress only while `lengthComputable`; a final `onProgress(100)` on 2xx | the bar never jumps backwards |
| non-2xx → `ApiError` through the same normalization (S3's XML body → `http_<status>`); dropped connection → `network_error` | one error type for every caller |

- `waitUntilReady` polls `GET /uploads/:id` with a backoff from 600 ms to 3 s. `REJECTED`
  throws `ApiError` with the server's code; the timeout throws
  `ApiError { code: "upload_not_ready" }` and deletes nothing. Both codes go in
  `src/lib/api/error-messages.ts`.
- Add the storage origin to CSP.
<!-- IF:auth.enabled -->
  See [standards/auth-and-security.md](standards/auth-and-security.md) §CSP.
<!-- /IF -->
<!-- /IF -->

## Axios alternative (3 lines)

If the project standardizes on Axios: ONE instance inside this same file, with
interceptors implementing this exact pipeline (timeout 15 s, CSRF, the header table, 401
single-flight, envelope → `ApiError`). Everything else in this doc
applies unchanged; a second instance is forbidden.

## Anti-patterns

- `fetch(` / `axios` imports outside `src/lib/api/` — greppable, reject in review.
- A `services/` folder of class-based service singletons (legacy layout) — `src/lib/api/` is the only HTTP layer.
- `api.get("/x?page=" + page)` — string-concat query strings.
- Manual `content-type` on `FormData` uploads, or `content-type` on a request with no body.
- A custom request header missing from the backend CORS `allowedHeaders` (e.g. `x-trace-id`).
- Retrying a POST, or any retry loop without a max-attempts bound.
- Reading `import.meta.env` outside `src/lib/env.ts`.
<!-- IF:auth.enabled -->
- Storing access/refresh tokens in `localStorage` — cookie-first; the legacy fallback
  is documented only in [standards/auth-and-security.md](standards/auth-and-security.md).
- A cookie read named `csrf_token` — the cookie is `csrf`.
- A cookie-mode client that never sends `x-app-platform`.
<!-- /IF -->
<!-- IF:modules.uploads -->
- `withCredentials = true` or `x-csrf-token` on a presigned URL.
- Retrying a presigned PUT.
<!-- /IF -->

See also: [standards/data-fetching.md](standards/data-fetching.md) ·
[standards/types-dtos-and-codegen.md](standards/types-dtos-and-codegen.md) ·
[standards/errors-and-monitoring.md](standards/errors-and-monitoring.md)<!-- IF:auth.enabled --> ·
[standards/auth-and-security.md](standards/auth-and-security.md)<!-- /IF -->
