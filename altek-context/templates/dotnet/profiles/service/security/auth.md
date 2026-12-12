# Authentication & authorization

How the service identifies callers — JWT bearer tokens from an OIDC authority, a cookie session for a
first-party browser app, ASP.NET Core Identity with passkeys for local accounts — and decides what they may
do, plus antiforgery, credentialed CORS and the Data Protection key ring. It is NOT secret storage
([security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md)), the 401/403 body shape
([standards/endpoints-and-validation.md](standards/endpoints-and-validation.md)) or the CORS policy
([standards/traffic-controls.md](standards/traffic-controls.md) §7).

## 1. Scheme decision

| Caller | Scheme | Tokens from |
|---|---|---|
| SPA, mobile app, partner, other service | JWT bearer (`AddJwtBearer`) | the OIDC / OAuth 2.0 authority |
| First-party browser app on this host | cookie session (`AddCookie` + `AddOpenIdConnect`, code flow + PKCE) | the same authority |
| Local accounts, no external identity provider (ADR) | ASP.NET Core Identity cookie + passkeys (§5) | this service |
| API clients and the browser app together | policy scheme: bearer when `Authorization` is present, else cookie | as above |

- Flows: authorization code + PKCE for users, client credentials for services; no implicit or password grant
  (OAuth 2.0 Security BCP, RFC 9700). Authority, audience and client ids bind to the validated `Auth` section
  ([standards/configuration-and-options.md](standards/configuration-and-options.md)); the
  `Microsoft.AspNetCore.Authentication.*` packages ride the runtime-aligned `10.0.x` line.

HARD RULE: the service never mints access tokens — no username/password-to-token endpoint, no shared
symmetric signing key; tokens come from the authority and are verified with its published asymmetric keys.

<!-- IF:auth.transport=bearer -->
This service is bearer-only: no cookie scheme, no antiforgery (form endpoints call `DisableAntiforgery()`)
and no credentialed CORS; adding a cookie scheme is an ADR that switches `auth.transport` to `dual`.
<!-- /IF -->

## 2. JWT bearer validation

```csharp
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer();
builder.Services.AddOptions<JwtBearerOptions>(JwtBearerDefaults.AuthenticationScheme)
    .Configure<IOptions<AuthOptions>>((o, auth) =>
    {
        o.Authority = auth.Value.Authority;          // https issuer URL; metadata and JWKS come from it
        o.Audience = auth.Value.Audience;            // this API's identifier, never a client id
        o.MapInboundClaims = false;                  // "sub", "scope" keep their issued names
        o.TokenValidationParameters.ValidAlgorithms = ["RS256", "PS256", "ES256"];
        o.TokenValidationParameters.ClockSkew = TimeSpan.FromSeconds(30);
    });
```

| Check | Source | Rule |
|---|---|---|
| Signature | JWKS from the authority's metadata | asymmetric `ValidAlgorithms` only; `RequireSignedTokens` stays `true` |
| Issuer / audience | `iss` = metadata issuer; `aud` contains `Audience` | `ValidateIssuer`, `ValidateAudience` stay `true`; one audience per API |
| Lifetime | `exp`, `nbf` | `ValidateLifetime` stays `true`; `ClockSkew` 30 s (kit default; library default 5 min) |
| Metadata transport | HTTPS | `RequireHttpsMetadata` stays `true`; `false` only for a Development authority on localhost |
| Claims | `MapInboundClaims = false` | user id = `sub`; permissions in `scope` (Microsoft Entra: `scp`) |

HARD RULE: issuer, audience, lifetime and signature validation are never disabled in any environment — no
`Validate* = false`, no `SignatureValidator` override, no unsigned token.

- Tokens travel only in the `Authorization: Bearer` header; a token in a query string or body is rejected,
  and token contents are never logged.
<!-- IF:modules.realtime -->
- WebSocket/SSE hubs are the one exception: `JwtBearerEvents.OnMessageReceived` reads `access_token` from
  the query for the hub path only, and request logging drops that query string
  ([standards/logging.md](standards/logging.md)).
<!-- /IF -->

## 3. Authorization

```csharp
builder.Services.AddAuthorizationBuilder()
    .SetFallbackPolicy(new AuthorizationPolicyBuilder().RequireAuthenticatedUser().Build())
    .AddPolicy(Policies.OrdersWrite, p => p.AddRequirements(new ScopeRequirement("orders.write")));
builder.Services.AddSingleton<IAuthorizationHandler, ScopeHandler>();

var orders = api.MapGroup("/orders").RequireAuthorization(Policies.OrdersWrite);   // api = the root group
api.MapGet("/catalog", ListCatalog).AllowAnonymous();                              // explicit opt-out
```

| Rule | Value |
|---|---|
| Fallback | every endpoint without authorization metadata requires an authenticated user |
| Names | `public const string` members of one `static class Policies`, registered in one Host extension |
| Scopes | `ScopeRequirement` + a handler splitting the space-delimited `scope` claim; `RequireClaim("scope", x)` compares the whole string and fails on multi-scope tokens |
| Combination | requirements of one policy are AND; handlers of one requirement are OR |
| Records | per-record checks call `IAuthorizationService.AuthorizeAsync(user, resource, requirement)` right after the load; 404 instead of 403 when the caller must not learn that the record exists |

- Unauthenticated → 401 with `WWW-Authenticate`; authenticated but denied → 403. API endpoints never
  redirect to a login page (the .NET 10 default for API endpoints under cookie auth); body shape:
  [standards/endpoints-and-validation.md](standards/endpoints-and-validation.md).
- Every named policy has allow, 401 and 403 integration tests through the test auth scheme
  ([quality/testing-integration.md](quality/testing-integration.md)); the OpenAPI document declares the
  scheme and each operation's policy ([standards/openapi.md](standards/openapi.md)).
- Auth changes are reviewed against OWASP ASVS 5.0.0 (2025-05), Level 2 when money or personal data is held.
<!-- IF:auth.rbac -->
- Permissions are `public const string` members of `static class Permissions`, one policy each; the
  role → permission map lives in the authority's token claims, never in endpoint code.
<!-- /IF -->
<!-- IF:dotnet.grpc -->
- gRPC services use the same schemes and policies (`MapGrpcService<T>().RequireAuthorization(...)`);
  transport identity and privileged RPCs follow [standards/grpc.md](standards/grpc.md) §8.
<!-- /IF -->

HARD RULE: the fallback policy requires an authenticated user; anonymous access is granted per endpoint with
`AllowAnonymous()`, never by leaving a group without metadata.

HARD RULE: authorization is a named policy — `[Authorize(Roles = "...")]`, `RequireRole("...")` and
ad-hoc claim checks in handlers are forbidden.

## 4. CORS with credentials

The policy itself (origins, methods, headers, exposed headers) is owned by
[standards/traffic-controls.md](standards/traffic-controls.md) §7; authentication adds two rules:

- A bearer client sends its token in `Authorization`, which the policy's `WithHeaders` lists; bearer calls
  never need `AllowCredentials()`.
- `AllowCredentials()` only for the cookie flow, on the exact origins of the first-party browser app.

HARD RULE: `AllowCredentials()` never combines with `AllowAnyOrigin()` or `SetIsOriginAllowed(_ => true)`
(the latter reflects any origin with credentials).

<!-- IF:auth.transport=cookie or auth.transport=dual -->
## 5. Cookies, antiforgery and Data Protection

| Every cookie the service issues | Value |
|---|---|
| Name | `__Host-` prefix (forces `Secure`, `Path=/`, no `Domain`) |
| `HttpOnly` / `SecurePolicy` | `true` / `CookieSecurePolicy.Always` |
| `SameSite` | `Lax` with OIDC redirects; `Strict` when no cross-site entry point exists |

- Antiforgery: `AddAntiforgery(o => o.HeaderName = "X-XSRF-TOKEN")` + `UseAntiforgery()`. Form endpoints are
  validated automatically (.NET 8+); JSON endpoints on POST/PUT/PATCH/DELETE reached with the cookie run an
  endpoint filter calling `IAntiforgery.IsRequestValidAsync` (400 on failure). The SPA reads the request
  token (`GetAndStoreTokens`) from the `__Host-XSRF-TOKEN` cookie — the one cookie without `HttpOnly` — and
  sends it as `X-XSRF-TOKEN`, a header the CORS policy lists.
- Data Protection encrypts cookies, antiforgery and Identity tokens. With > 1 instance:
  `AddDataProtection().SetApplicationName("{{SOLUTION_NAME}}")` + `PersistKeysTo*` (Redis with persistence
  on, `PersistKeysToDbContext<T>`, blob storage) + `ProtectKeysWith*` (certificate, Key Vault). Keys live
  90 days (default; minimum 7) and are never deleted; a revoked key needs a restart of every instance.

HARD RULE: every state-changing endpoint reachable with a cookie validates antiforgery; bearer-only form
endpoints disable it explicitly (`DisableAntiforgery()`), and an antiforgery token never replaces a policy.

HARD RULE: explicit key persistence (`PersistKeysTo*`) is always paired with `ProtectKeysWith*` — explicit
persistence turns off the default encryption at rest.

## 6. Local accounts: Identity and passkeys

- ASP.NET Core Identity only when no external identity provider fits (ADR); it issues cookies for its own
  UI, never access tokens for third parties.
- Passkeys (WebAuthn/FIDO2, built into Identity in .NET 10) are the primary, phishing-resistant sign-in:
  `IdentityPasskeyOptions.ServerDomain` = the registrable domain, and `UserVerificationRequirement` requires
  user verification.
<!-- IF:dotnet.data=efcore -->
- Identity stores live in the solution's `DbContext` and ship through its migrations
  ([data/ef-core.md](data/ef-core.md)).
<!-- /IF -->
<!-- /IF -->

## Anti-patterns

- `ValidateAudience = false`, `ValidateIssuer = false`, `ValidateLifetime = false` — never disabled.
- `new SymmetricSecurityKey(`, `CreateToken(`, `WriteToken(` in the service — the authority issues tokens.
- `RequireHttpsMetadata = false` outside Development; `IdentityModelEventSource.ShowPII = true` shipped.
- `[Authorize(Roles = "`, `.RequireRole("`, `User.IsInRole(` in handlers — named policies.
- `RequireClaim("scope", ` — a whole-string compare; use the scope requirement.
- A group with neither `RequireAuthorization(` nor `AllowAnonymous()` while no fallback policy is set.
- `LoginPath` redirects answering API routes; `access_token` read from the query outside the hub path.
- `AllowAnyOrigin().AllowCredentials()`; `SetIsOriginAllowed(_ => true)` next to `AllowCredentials()`.
- `PersistKeysTo` without `ProtectKeysWith`; no `SetApplicationName` on a multi-instance service.
- A cookie without the `__Host-` prefix, `Secure` or `HttpOnly` (the XSRF request-token cookie excepted);
  `SameSiteMode.None` without an ADR.

## Sources

- ASP.NET Core security — [JWT bearer](https://learn.microsoft.com/en-us/aspnet/core/security/authentication/configure-jwt-bearer-authentication) · [policies](https://learn.microsoft.com/en-us/aspnet/core/security/authorization/policies) ·
  [antiforgery](https://learn.microsoft.com/en-us/aspnet/core/security/anti-request-forgery) · [CORS](https://learn.microsoft.com/en-us/aspnet/core/security/cors) · [passkeys](https://learn.microsoft.com/en-us/aspnet/core/security/authentication/passkeys/)
- Data Protection — [configuration](https://learn.microsoft.com/en-us/aspnet/core/security/data-protection/configuration/overview) · [key management](https://learn.microsoft.com/en-us/aspnet/core/security/data-protection/implementation/key-management) ·
  [key storage providers](https://learn.microsoft.com/en-us/aspnet/core/security/data-protection/implementation/key-storage-providers)
- [What's new in ASP.NET Core in .NET 10](https://learn.microsoft.com/en-us/aspnet/core/release-notes/aspnetcore-10.0) · [OWASP .NET Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/DotNet_Security_Cheat_Sheet.html) ·
  [OWASP ASVS](https://owasp.org/www-project-application-security-verification-standard/)

See also: [security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) ·
[standards/endpoints-and-validation.md](standards/endpoints-and-validation.md) ·
[standards/traffic-controls.md](standards/traffic-controls.md) ·
[quality/testing-integration.md](quality/testing-integration.md)
