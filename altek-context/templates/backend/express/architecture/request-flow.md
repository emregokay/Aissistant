# Request flow

The full lifecycle of one HTTP request, in execution order. Middleware wiring is
normative in [backend/middlewares.md](backend/middlewares.md); each step links
to its own normative doc — rules are not restated here.

## Lifecycle (public authenticated write — the maximal path)

1. **Edge hardening** — `helmet` → `cors` (credentialed) → `compression` → body
   parsers with size limits ([security/http-security.md](security/http-security.md)).
2. **requestLogger + requestContext** — `requestId` minted (or adopted from
   `X-Request-Id`), `req.context: RequestContext` built
   (`{ requestId, ip, locale, client? }`), echoed back as the `X-Request-Id` response
   header ([backend/middlewares.md](backend/middlewares.md)).
<!-- IF:backend.device_identity -->
   See [backend/identity-and-context.md](backend/identity-and-context.md).
<!-- /IF -->
3. **extractClient** — `X-App-Platform`, device hash, geo → `req.context.client`.
4. **csrfProtect** — mounted app-wide, ENFORCES only when: write method AND auth
   cookie present AND no `Bearer` header. Signed double-submit + `Sec-Fetch-Site`;
   bearer/mobile traffic is immune.
<!-- IF:auth.transport in (cookie, dual) -->
   See [security/csrf.md](security/csrf.md).
<!-- /IF -->
5. **Rate limiting** — global `baseRateLimit`, then the route's `<tier>RateLimit`
   ([security/rate-limit.md](security/rate-limit.md)).
6. **Auth** — `requiredAuth`/`optionalAuth` resolves bearer-or-cookie via
   `X-App-Platform` vs `AUTH_WEB_PLATFORMS` (never UA sniffing); sets
   `req.context.user` and `req.authVia`.
<!-- IF:auth.enabled -->
   See [security/auth.md](security/auth.md).
<!-- /IF -->
7. **Idempotency** — `idempotent()` on flagged writes only: Redis `SET NX` claim;
   replay returns the stored response with `Idempotency-Replayed: true`
   ([standards/idempotency.md](standards/idempotency.md)).
8. **validate(schema)** — Zod: `z.strictObject()` bodies, coerced query/params;
   attaches typed `req.validated` ([standards/validation.md](standards/validation.md)).
9. **Controller** — extract `req.validated` + `req.context`, call the service.
   Express 5 auto-forwards rejected promises to the error handler — no try/catch
   ([backend/controllers.md](backend/controllers.md)).
10. **Service** — wraps logic in `timeAsync("SERVICE:domain.method", …)`; multi-write
    invariants inside `withTx`; must-deliver domain events written to the outbox IN
    the same transaction; throws only `Errors.*`
    ([backend/services.md](backend/services.md),
    [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)).
11. **Repository** — receives `db: DbClient` (the tx handle when inside `withTx`);
    every query lives here ([backend/repositories.md](backend/repositories.md)).
12. **Mapper → response helper** — explicit DTO, then `success` / `created` /
    `paginated` / `noContent` — the ONLY way to respond
    ([standards/response-format.md](standards/response-format.md)).

## Error path

Any throw at any step lands in the global `errorHandler` (mounted after `notFound`):

- `AppError` → `{ error: { code, message, details? } }` with its `statusCode`;
  5xx messages masked in prod.
- Zod failure inside `validate` → `Errors.validation(details)` → 400 `VALIDATION_ERROR`.
- Non-operational errors → logged with `requestId`, reported to Sentry, returned as
  `Errors.internal()`.

Normative: [standards/error-handling.md](standards/error-handling.md).

## requestId and trace propagation

- `requestId` is born in step 2, lives on `req.context`, travels as the last `ctx`
  argument through every service call, stamps every log line, and returns to the
  client as `X-Request-Id`.
- The OpenTelemetry HTTP span opens before step 1 (auto-instrumentation) and
  propagates via AsyncLocalStorage; `timeAsync` opens a child span per service
  method; `requestId` is set as a span attribute so logs and traces join
  ([logging/observability.md](logging/observability.md)).

## Sequence diagram

```mermaid
sequenceDiagram
  participant C as Client
  participant G as Global middlewares
  participant R as Route chain
  participant CT as Controller
  participant S as Service
  participant RP as Repository
  participant DB as {{DB_ENGINE}}
  C->>G: HTTP request
  G->>G: requestContext (requestId) → csrfProtect → baseRateLimit
  G->>R: route match
  R->>R: tierRateLimit → auth → [idempotent] → validate
  R->>CT: req.validated + req.context
  CT->>S: method(input, ctx)
  S->>S: timeAsync + withTx (+ outbox row)
  S->>RP: repo.fn(db | tx, …)
  RP->>DB: query
  DB-->>RP: rows
  RP-->>S: entities
  S-->>CT: domain data
  CT-->>C: mapper → success | created | paginated
  Note over G,CT: any throw → errorHandler → { error: { code, message } }
```

See also: [architecture/architecture.md](architecture/architecture.md), [backend/middlewares.md](backend/middlewares.md),
[standards/error-handling.md](standards/error-handling.md),
<!-- IF:auth.enabled -->
[security/auth.md](security/auth.md),
<!-- /IF -->
[logging/observability.md](logging/observability.md)
