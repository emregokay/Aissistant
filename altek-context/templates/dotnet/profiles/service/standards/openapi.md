# OpenAPI

How the API contract document is generated, described, exposed and gated: `Microsoft.AspNetCore.OpenApi`,
endpoint metadata, transformers, XML comments, the UI, the build-time document and its CI diff. NOT here:
endpoint shapes and statuses ([standards/endpoints-and-validation.md](standards/endpoints-and-validation.md)),
JSON wire types ([standards/serialization.md](standards/serialization.md)), the XML doc-file switch
([development/documentation.md](development/documentation.md)).

## 1. Stack

| Package | Version | Role |
|---|---|---|
| `Microsoft.AspNetCore.OpenApi` | 10.0.12 (2026-09-08) | the only generator; runtime document at `/openapi/{documentName}.json` |
| `Microsoft.Extensions.ApiDescription.Server` | runtime-aligned 10.0.x (exact pin unverified) | build-time document (§5) |
| `Scalar.AspNetCore` | 2.17.10 (2026-09-25) | UI at `/scalar`, Development only (§4) |

- The document version is pinned: `OpenApiVersion = OpenApiSpecVersion.OpenApi3_1`, the .NET 10 default —
  .NET 11 previews default to 3.2, so the pin keeps an SDK upgrade from changing the contract silently.
- One document per live major version: `AddOpenApi("v1")`; a second major adds `AddOpenApi("v2")` and every
  version group then sets `WithGroupName("v<n>")` — an endpoint without a group name lands in every document
  ([architecture/request-pipeline.md](architecture/request-pipeline.md) §6).

HARD RULE: exactly one generator — `AddSwaggerGen(`, NSwag's `AddOpenApiDocument(` and `.WithOpenApi(`
(deprecated in .NET 10 as ASPDEPR002, a build error under `TreatWarningsAsErrors`) are forbidden.

## 2. Registration and transformers

```csharp
builder.Services.AddOpenApi("v1", o =>                                   // Program.cs
{
    o.OpenApiVersion = OpenApiSpecVersion.OpenApi3_1;
    o.AddDocumentTransformer<ApiInfoTransformer>();
    o.AddOperationTransformer<ServerErrorResponseTransformer>();
    o.AddSchemaTransformer<DecimalFormatTransformer>();
});
```

| Transformer (`internal sealed`) | Kind | Does |
|---|---|---|
| `ApiInfoTransformer` | document | `Info` = `{{PROJECT_NAME}}`, `v1`, `{{ONE_LINE_DESCRIPTION}}`; clears `Servers` (host = environment data) |
| `ServerErrorResponseTransformer` | operation | adds `500` → `application/problem+json` with the `ProblemDetails` schema |
| `DecimalFormatTransformer` | schema | `format: "decimal"` on every `decimal` member |
<!-- IF:auth.enabled -->
| `BearerSecuritySchemeTransformer` | document | registers the schemes found in `IAuthenticationSchemeProvider` |
| `AuthorizeOperationTransformer` | operation | security requirement + 401/403 problems; skipped for `AllowAnonymous` endpoints |
<!-- /IF -->

- Order is fixed by kind: schema transformers run as schemas register, then operation transformers, then
  document transformers; within a kind in registration order; every document runs its own set.
- Transformers are DI-activated (`Add*Transformer<T>()`); a per-endpoint tweak uses
  `AddOpenApiOperationTransformer` on that endpoint.

HARD RULE: a transformer reads no clock, environment name, machine name, request host or IO — the build-time
document is byte-identical on every machine.

## 3. Operation metadata

| Element | Source | Rule |
|---|---|---|
| operationId | `WithName("<UseCase>")` | every endpoint; globally unique; the endpoint file name without `Endpoint` |
| summary | `/// <summary>` on the named handler method | one sentence; `WithSummary` only where no method exists |
| description, parameters | `<remarks>`, `<param>`, `<response code="…">` on the same method | optional |
| tag | `WithTags("<Area>")` on the area group | exactly one per operation |
| success response | the `Results<…>` return type | inferred from `TypedResults`; never a bare `IResult` |
| failure responses | `.ProducesProblem(status)` per failure status; `.ProducesValidationProblem()` on validated input | every status the endpoint returns |
| deprecation | `AddOpenApiOperationTransformer((op, ctx, ct) => { op.Deprecated = true; return Task.CompletedTask; })` | from deprecation until removal |

- XML comments reach the document when the Host generates its doc file
  ([development/documentation.md](development/documentation.md)) and only from named handler methods — a
  lambda handler documents nothing.
- `ExcludeFromDescription()` with a `// why:` is for infrastructure endpoints only.

HARD RULE: no undocumented endpoint — the integration test `Document_EveryApiEndpoint_IsDocumented` loads
`/openapi/v1.json` through `WebApplicationFactory<Program>` and fails when a route endpoint with HTTP-method
metadata lacks its path, `operationId`, `summary`, one tag or a 2xx response; exempt are
`ExcludeFromDescription()` endpoints and `/openapi`, `/scalar`, `/alive`, `/health`.
<!-- IF:dotnet.grpc -->
- gRPC JSON-transcoded routes are exempt as well: their contract is the `.proto`
  ([standards/grpc.md](standards/grpc.md)).
<!-- /IF -->

## 4. Exposure

| Surface | Development | Every other environment |
|---|---|---|
| `/openapi/v1.json` | `app.MapOpenApi()` | not mapped; with an ADR, only on the management listener ([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §5), matched on `Connection.LocalPort`, never by `RequireHost` |
| `/scalar` | `app.MapScalarApiReference()` | not mapped |
| `docs/openapi/*.json` | — | the published, reviewed contract (§5) |

- The UI endpoint carries its own security-headers policy, `.WithSecurityHeadersPolicy("docs-ui")`, whose CSP
  allows the UI's own scripts and styles; the API policy's `default-src 'none'` would block them
  ([standards/traffic-controls.md](standards/traffic-controls.md) §6).
- Scalar options never prefill credentials: prefilled values are visible in the browser.

HARD RULE: the UI is never mapped outside Development, and the document is never served on the public
listener.

## 5. Build-time document and CI gate

```xml
<!-- src/{{ROOT_NAMESPACE}}.Host/{{ROOT_NAMESPACE}}.Host.csproj -->
<PropertyGroup>
  <OpenApiDocumentsDirectory>../../artifacts/openapi</OpenApiDocumentsDirectory>
  <OpenApiGenerateDocumentsOptions>--openapi-version OpenApi3_1</OpenApiGenerateDocumentsOptions>
</PropertyGroup>
<ItemGroup>
  <PackageReference Include="Microsoft.Extensions.ApiDescription.Server" PrivateAssets="all" />
</ItemGroup>
```

- `OpenApiDocumentsDirectory` resolves relative to the csproj; the package version is pinned in
  `Directory.Packages.props`.
- Every Host build runs the entry point with a mock server and writes
  `artifacts/openapi/{{ROOT_NAMESPACE}}.Host.json` (a second document: `…Host_v2.json`); JSON only —
  build-time YAML is not supported.
- Start-up code that needs live infrastructure or deployment secrets is skipped while
  `Assembly.GetEntryAssembly()?.GetName().Name == "GetDocument.Insider"`; registrations never open
  connections.
<!-- IF:dotnet.aspire -->
- `builder.AddServiceDefaults()` sits behind that guard, as in the Microsoft example.
<!-- /IF -->
- `docs/openapi/` holds the committed, reviewed copy; the author copies `artifacts/openapi/*.json` there in
  the commit that changes an endpoint.
- CI, after the build: `git diff --no-index --exit-code docs/openapi artifacts/openapi`
  ([build/ci-pipeline.md](build/ci-pipeline.md)).
- A `docs/openapi/` diff is reviewed as a contract change: a removed or renamed operation, member or enum
  value, or a tightened type, is breaking and ships as the next major version.

HARD RULE: an endpoint change and its regenerated `docs/openapi/*.json` land in the same commit, and the CI
diff gate is never skipped or made non-blocking.

## Anti-patterns

- `AddSwaggerGen(`, `AddOpenApiDocument(`, `.WithOpenApi(` — one generator; metadata or a transformer.
- `MapScalarApiReference(` outside `if (app.Environment.IsDevelopment())`; `MapOpenApi()` on a public port
  or restricted by `RequireHost(`.
- A lambda handler on an API endpoint — a named method, so its XML comments reach the document.
- An endpoint without `.WithName(`; two endpoints sharing one name.
- A bare `IResult` return type without `Produces<` — `Results<…>` built from `TypedResults`.
- `DateTime`, `Environment.`, `IHttpContextAccessor` or `document.Servers.Add(` inside a transformer.
- Prefilled credentials in Scalar options (`AddApiKeyAuthentication(`, `AddAuthorizationCodeFlow(`).
- A hand-edited `docs/openapi/*.json`; `continue-on-error: true` on the diff step.

## Sources

- Generate OpenAPI documents — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/openapi/aspnetcore-openapi
- What's new in ASP.NET Core in .NET 10 (OpenAPI 3.1, XML comments) — https://learn.microsoft.com/en-us/aspnet/core/release-notes/aspnetcore-10.0
- Scalar for ASP.NET Core — https://scalar.com/scalar/scalar-api-references/integrations/net-aspnet-core/integration
- ASP.NET Core integration tests — https://learn.microsoft.com/en-us/aspnet/core/test/integration-tests
- NetEscapades.AspNetCore.SecurityHeaders (per-endpoint policies) — https://github.com/andrewlock/NetEscapades.AspNetCore.SecurityHeaders
- RFC 9457, Problem Details for HTTP APIs — https://www.rfc-editor.org/rfc/rfc9457.html

See also: [standards/endpoints-and-validation.md](standards/endpoints-and-validation.md) ·
[architecture/request-pipeline.md](architecture/request-pipeline.md) ·
[standards/serialization.md](standards/serialization.md) ·
[development/documentation.md](development/documentation.md) · [build/ci-pipeline.md](build/ci-pipeline.md) ·
[quality/testing-integration.md](quality/testing-integration.md)
