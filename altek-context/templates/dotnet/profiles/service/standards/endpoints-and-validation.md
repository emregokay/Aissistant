# Endpoints and validation

The HTTP contract of every endpoint: routes, verbs and statuses, binding and validation, the RFC 9457 problem
body, the exception handler, 401/403, collection paging and conditional requests — the HTTP half of
[standards/error-handling.md](standards/error-handling.md) §6. NOT here: middleware order, groups and
versioning ([architecture/request-pipeline.md](architecture/request-pipeline.md)), JSON options and wire
types ([standards/serialization.md](standards/serialization.md)).

## 1. Routes and verbs

| Operation | Verb and path | Success |
|---|---|---|
| List | `GET /<resources>` | 200 `PagedResponse<T>` (§6); an empty page is 200 with `items: []` |
| Read | `GET /<resources>/{id}` with a typed constraint (`{id:guid}`) | 200 with the resource |
| Create | `POST /<resources>` | 201, body = the resource, `Location` from `TypedResults.CreatedAtRoute` |
| Replace / partial update | `PUT` / `PATCH /<resources>/{id}` | 200 with the resource; `PUT` never creates |
| Delete | `DELETE /<resources>/{id}` | 204; a repeated delete is 404 |
| Action (non-CRUD state change) | `POST /<resources>/{id}/<verb>` (`/orders/{id}/cancel`) | 200 with the new state, or 204 |
| Long-running work | `POST` | 202 + `Location` of a status resource |

- Paths sit under `{{API_BASE}}{{API_VERSION_PREFIX}}`: lowercase kebab-case plural nouns, no trailing slash,
  one sub-resource level (`/orders/{id}/lines`); deeper data is a top-level resource filtered by parent id.
- Query names are camelCase; `limit`, `cursor`, `page`, `sortBy`, `sortOrder` are reserved (§6). Bodies are
  `application/json` (else 415); `multipart/form-data` only on upload endpoints.
- A single resource is returned bare — no `{ "data": … }` wrapper; collections always use §6.
- `POST`/`PATCH` endpoints that move money or send messages accept `Idempotency-Key`; its semantics and
  numbers live in [standards/resilience.md](standards/resilience.md) §3.

## 2. Binding and validation

| Stage | Where | Mechanism | Failure |
|---|---|---|---|
| Bind | framework | route constraints, JSON body, `[AsParameters]` query record | 400 or 415 problem |
| Shape | request record in the Host | DataAnnotations + `IValidatableObject`, run by `AddValidation()` before the handler | 400 + `errors` |
| State rules | Application use case (validator or handler) | `Result` failure `*_INVALID` / `*_CONFLICT` | §4 status |

- Request types (`<UseCase>Request`, `<UseCase>Query`) are `sealed record`s in `Host/Endpoints/<Area>/`;
  the endpoint maps them to the Application command (`request.ToCommand()`).
- `AddValidation()` (`Microsoft.Extensions.Validation`, .NET 10) generates validation metadata ONLY for
  types declared in the assembly that calls it; a record from another project is silently not validated —
  no exception, no log line.

HARD RULE: every record bound from a body or query is declared in the Host project, and
`builder.Services.AddValidation()` is called in Host `Program.cs`.

- Every `string` member carries `[StringLength(n)]`, every collection `[Length(min, max)]`, every number
  `[Range]` — nothing unbounded crosses the edge.
- Order: property attributes → type attributes → `IValidatableObject.Validate`, which runs only when the
  properties pass; nested failures report paths such as `Lines[0].Quantity`.
- Validation code does no IO (the .NET 10 path is synchronous); rules that need stored state are stage 3.
- .NET 10 ignores validation attributes on a nullable value-type handler parameter (`int? limit`,
  dotnet/aspnetcore #67033): optional numbers are non-nullable `[AsParameters]` members with a default.
- `DisableValidation()` only on `PATCH` endpoints, with `// why:`.
- Variant, with an ADR, when attributes cannot express the rules: `FluentValidation` 12.1.1 (2025-12-03,
  Apache-2.0). An `internal sealed` `<UseCase>RequestValidator` sits beside the endpoint, registered
  transient; one generic `ValidationFilter<T>` (`IEndpointFilter`) calls `ValidateAsync` with
  `RequestAborted` and returns `TypedResults.ValidationProblem(result.ToDictionary())` on failure. A request
  type has attributes OR a validator, never both; `FluentValidation.AspNetCore` auto-validation is
  deprecated and forbidden.
<!-- IF:dotnet.http=controllers -->
- Controllers validate through MVC model validation: `[ApiController]` answers invalid model state with 400
  `ValidationProblemDetails`; `AddValidation()` does not apply to MVC; results use the §4 mapping.
<!-- /IF -->

HARD RULE: every endpoint that binds a body or query record has an integration test that sends one invalid
member and asserts 400 with that member in `errors`
([quality/testing-integration.md](quality/testing-integration.md)) — missing validation fails silently.

## 3. Problem details (RFC 9457)

| Member | Value |
|---|---|
| `type` | `Result` failure: `ResultHttpMapping.ProblemTypeBase` + the code verbatim (`…/problems/ACCOUNT_CONFLICT`); the base is the absolute `https://<docs-host>/problems/` once the API has a docs host, until then the full-path relative `{{API_BASE}}/problems/` (RFC 9457 §3.1.1); framework problems keep the framework link |
| `title` | the reason phrase of `status` — constant per `type`, never instance data |
| `status` | the response status |
| `detail` | `Result.Reason`; a generic sentence on 5xx; never `ex.Message`, secrets or personal data; clients never parse it |
| `instance` | the request path, without the query string |
| `code` | on EVERY problem: the `Result` code, else the edge code of the status (below) |
| `traceId` | on every problem: the framework default, the request activity's W3C id (`00-<trace-id>-<span-id>-<flags>`) — its trace id keys the log lines |
| `errors` | validation problems only: member path → messages |

Edge codes form the status → code table of the HTTP edge's `Codes` class (`Host/Http/Codes.cs`:
`ForStatus(status)`, `StatusOf(code)`; catalog rules of
[standards/error-handling.md](standards/error-handling.md) §3): 400 `REQUEST_INVALID` ·
401 `AUTH_REQUIRED` · 403 `ACCESS_DENIED` · 404 `ROUTE_NOT_FOUND` · 405 `METHOD_NOT_ALLOWED` ·
413 `PAYLOAD_TOO_LARGE` · 415 `MEDIA_TYPE_UNSUPPORTED` · 428 `PRECONDITION_REQUIRED` ·
429 `RATE_LIMIT_EXCEEDED` · 500 `SERVER_INTERNAL` · 504 `REQUEST_TIMEOUT`; any other 4xx
`REQUEST_FAILED`, any other 5xx `SERVER_INTERNAL`.

```csharp
builder.Services.AddProblemDetails(o => o.CustomizeProblemDetails = ctx =>
{
    ctx.ProblemDetails.Instance ??= ctx.HttpContext.Request.Path.Value;          // never the query string
    ctx.ProblemDetails.Extensions.TryAdd("code", Codes.ForStatus(ctx.ProblemDetails.Status)); // edge code
    if (ctx.ProblemDetails.Status == 503) { ctx.HttpContext.Response.Headers.RetryAfter = "5"; } // §4
});
builder.Services.AddExceptionHandler<ProblemExceptionHandler>();                // §5
```

HARD RULE: every 4xx and 5xx body is `application/problem+json` written by the framework
(`IProblemDetailsService`) or by `TypedResults.Problem`/`ValidationProblem`; hand-built error JSON and text
bodies are forbidden. Clients ignore unknown members (RFC 9457 §3.2): extensions are added, never renamed.

## 4. `Result` → status

| `Result` code | Status | Note |
|---|---|---|
| `*_INVALID` | 400 | |
| `*_NOT_FOUND`, including a resource the caller may not see | 404 | never 403 for another owner's resource |
| `*_CONFLICT` | 409 | 412 when the request carried `If-Match` (§7) |
| `*_LIMIT_EXCEEDED` | 422 | a business limit, never throttling |
| `*_UNAVAILABLE` | 503 | `Retry-After: 5` (seconds, kit default), set by the §3 customization |
| `*_INTERNAL` | 500 | masked, as every 5xx |
| an edge code of §3 | its status | exact rows win over suffix rows: `RATE_LIMIT_EXCEEDED` is 429 |

```csharp
// src/{{ROOT_NAMESPACE}}.Host/Http/ResultHttpMapping.cs — contract of the only Result → HTTP mapping
internal static class ResultHttpMapping
{
    public const string ProblemTypeBase = "{{API_BASE}}/problems/";  // or https://<docs-host>/problems/
    public static int StatusFor(string code);              // Codes.StatusOf(code), then suffixes, else 500
    public static ProblemHttpResult ToProblem(this Result failure, bool preconditionSent = false);
}                                                          // plus the Result<T> overload
```

- The use-case handler logs a failure once at `Warning`
  ([examples/result-and-options.md](examples/result-and-options.md)); endpoints and the mapping never log.

HARD RULE: the status of a `Result` failure comes only from `ResultHttpMapping`; the unit test
`StatusFor_EveryCatalogCode_ReturnsMappedStatus` fails on a catalog code without an exact or suffix row.

## 5. Exceptions, 401 and 403

- `ProblemExceptionHandler` (`internal sealed`, `Host/Http/`) implements `IExceptionHandler`; it runs only
  because `UseExceptionHandler()` is in the pipeline. It logs the exception ONCE at `Error` through a
  `[LoggerMessage]` method — .NET 10 no longer emits the middleware's own diagnostics for an exception a
  handler reports as handled — writes a 500 problem through `IProblemDetailsService` and returns `true`.
- An `OperationCanceledException` while `RequestAborted` is cancelled is a client abort: no `Error` log.
- 401 and 403 are problem bodies, never 302 redirects. Since .NET 10 cookie authentication answers API
  endpoints (JSON bodies, `TypedResults`) with 401/403; an `OnRedirectToLogin` or `OnRedirectToAccessDenied`
  override that redirects is forbidden.

HARD RULE: no response carries a stack trace, an exception message or an exception type name, in any
environment; the developer exception page is never the error path.

## 6. Collections

| Query member | Rule |
|---|---|
| `limit` | default `{{DEFAULT_PAGE_SIZE}}`, `[Range(1, {{MAX_PAGE_SIZE}})]` |
| `cursor` | opaque base64url of the last row's (sort key, id); valid only with the sort that issued it; tampered → 400 |
| `sortBy` / `sortOrder` | `sortBy` from a per-endpoint enum allow-list; `sortOrder` `asc` or `desc`; ties broken by id |
| filters | exact camelCase member names; ranges as `<member>From` / `<member>To` |
| `page` | offset mode only — random-access UIs, `page` ≤ 100; keyset is the default because offset reads every skipped row and skips or repeats rows under concurrent writes |

```csharp
public sealed record PagedResponse<T>(IReadOnlyList<T> Items, string? NextCursor, int Limit,
    int? Page = null, long? TotalCount = null);   // Items never null; NextCursor null on the last page;
                                                  // Page and TotalCount (same-filter count) offset mode only
```

HARD RULE: every collection endpoint is paged with `limit` ≤ {{MAX_PAGE_SIZE}}; an endpoint that returns an
unbounded list is a defect.

## 7. Conditional requests

| Request | Response |
|---|---|
| `GET` of a resource with a concurrency token | strong `ETag: "<version>"` |
| a write to that resource without `If-Match` | 428 `PRECONDITION_REQUIRED` from `IfMatchFilter` on its write endpoints |
| a weak `W/…` tag, or a version other than the stored one | 412 — the filter rejects weak tags; the use case's `*_CONFLICT` maps with `preconditionSent: true` |

## Anti-patterns

- `Results.BadRequest(result.Reason)`, `Results.Json(new { error =` — `result.ToProblem()`.
- `throw new NotFoundException(` / `throw new ValidationException(` for an expected outcome — a `Result`.
- `MapPost(…, (CreateOrderCommand command` — bind a Host request record, then `ToCommand()`.
- A request record `string` member without `[StringLength(`; a list member without `[Length(`.
- `int? limit` or `[Required] int?` as handler parameters — an `[AsParameters]` member with a default.
- `AddFluentValidationAutoValidation(`; attributes and a validator on the same request type.
- `Task<List<` or `IEnumerable<` returned by a collection endpoint — `PagedResponse<T>`.
- `ex.Message`, `ex.ToString()` or an exception's `GetType().Name` in `detail`.

## Sources

- RFC 9457, Problem Details for HTTP APIs — https://www.rfc-editor.org/rfc/rfc9457.html
- RFC 9110, conditional requests (If-Match) — https://www.rfc-editor.org/rfc/rfc9110.html#name-if-match
- Handle errors in ASP.NET Core APIs — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/error-handling
- What's new in ASP.NET Core in .NET 10 (validation, API 401/403) — https://learn.microsoft.com/en-us/aspnet/core/release-notes/aspnetcore-10.0
- FluentValidation ASP.NET Core integration — https://docs.fluentvalidation.net/en/latest/aspnet.html
- EF Core pagination, keyset versus offset — https://learn.microsoft.com/en-us/ef/core/querying/pagination
- ASP.NET Core integration tests — https://learn.microsoft.com/en-us/aspnet/core/test/integration-tests

See also: [architecture/request-pipeline.md](architecture/request-pipeline.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/serialization.md](standards/serialization.md) · [standards/openapi.md](standards/openapi.md) ·
[standards/traffic-controls.md](standards/traffic-controls.md) ·
[quality/testing-integration.md](quality/testing-integration.md)
