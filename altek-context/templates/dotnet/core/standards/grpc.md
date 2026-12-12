# gRPC

Contracts, hosting, clients, deadlines, interceptors, streaming and transport for every gRPC edge of the
solution. It is NOT the home of money or binary wire encodings
([standards/serialization.md](standards/serialization.md)), of `Result` codes
([standards/error-handling.md](standards/error-handling.md)) or of outbound retry pipelines
([standards/resilience.md](standards/resilience.md)).

## 1. Proto single source

| Rule | Value |
|---|---|
| Location | `contracts/proto/<package>.proto` at the repository root — one folder, one copy |
| Reference | `<Protobuf Include="../../contracts/proto/<package>.proto" GrpcServices="Server" />` |
| Packages | `Grpc.AspNetCore`, `Grpc.Net.ClientFactory`, `Grpc.Tools` on one version 2.84.0 (2026-09-21; `Grpc.Tools` 2026-09-14) |
| Namespace | `package <product>.v1;` + `option csharp_namespace = "{{ROOT_NAMESPACE}}.Contracts.V1";` |
| Field numbers | never reused or renumbered; removed → `reserved 7;` + `reserved "old_name";` |
| Enums | first value `<NAME>_UNSPECIFIED = 0`; inbound `_UNSPECIFIED` → `INVALID_ARGUMENT` |
| Scalars | time `google.protobuf.Timestamp`; ids `string`; money: see below |
| Breaking change | new `v2` package beside `v1` for ≥ 1 release; no field type change inside `v1` |

- Money scalars follow [standards/serialization.md](standards/serialization.md): decimal string by
  default, `DecimalValue { int64 units; sfixed32 nanos }` as the alternative; `double`/`float` never.
- Change process, in order: 1 edit the proto · 2 add or map codes in the catalog of
  [standards/error-handling.md](standards/error-handling.md) · 3 server class + Application call ·
  4 every client · 5 the RPC catalog (§9) · 6 every project including the proto builds in the same PR.

HARD RULE: one `.proto` source per contract; a copy of the file inside a project is forbidden.

## 2. Thin adapter rule

A gRPC service class is proto ↔ domain mapping plus ONE Application call; mapping lives in `Grpc/Mapping/`
as pure static methods (no IO, no clock, no DI); business logic, risk and state live behind the port.

```csharp
public sealed class OrdersGrpcService(IOrderService orders) : Orders.OrdersBase
{
    public override async Task<SubmitOrderResponse> SubmitOrder(
        SubmitOrderRequest request, ServerCallContext context)
    {
        var command = request.ToCommand();                          // Grpc/Mapping, pure
        var result = await orders.SubmitAsync(command, context.CancellationToken);
        return result.ToResponse();                                 // Result → accepted / reject_code
    }
}
```

HARD RULE: a `*Base` subclass contains no `if` on domain state, no repository or adapter call and no
`try/catch` — it maps, calls one Application method and maps back.

## 3. Status codes vs business rejects

| Situation | Transport status | Body |
|---|---|---|
| Business reject (risk, transition, duplicate) | `OK` | `accepted=false` + `reject_code` + `reject_reason` |
| Unparseable request, `_UNSPECIFIED` enum, missing field | `INVALID_ARGUMENT` | message names the field |
| Caller deadline passed | `DEADLINE_EXCEEDED` | set by the framework, never thrown by hand |
| Host stopping, dependency down | `UNAVAILABLE` | client may retry (§5) |
| Missing credentials / policy failed | `UNAUTHENTICATED` / `PERMISSION_DENIED` | no detail |
| Message above `MaxReceiveMessageSize` | `RESOURCE_EXHAUSTED` | set by the framework |
| Unexpected exception | `INTERNAL` | masked message; full detail logged with the correlation id |

`reject_code` carries the semantic `PREFIX_*` code of the `Result` unchanged (`RISK_*`, `OMS_*`, `BROKER_*`).

HARD RULE: `RpcException` is never used for a business reject; a reject is a successful response.

## 4. Deadlines and cancellation

| Call kind | Deadline | Rule |
|---|---|---|
| Unary command (submit, cancel, start, stop) | 5 s | `deadline:` on every call |
| Unary query | 2 s | `deadline:` on every call |
| Privileged operator RPC (stop, reset, limits) | ≤ 5 s | + `request_id` (UUID) + `reason` (1–256 chars) |
| Server or bidirectional stream | none | lifetime = the `CancellationToken`; keep-alive pings (§5) |
| Client call inside a server method | inherited | `EnableCallContextPropagation()`; smallest deadline wins |

The deadline is UTC and comes from `TimeProvider`: `timeProvider.GetUtcNow().AddSeconds(5).UtcDateTime`.

HARD RULE: no default deadline exists; a client call without `deadline:` is a defect.

HARD RULE: server methods pass `context.CancellationToken` to every awaited call.

## 5. Channels and clients

| Rule | Value |
|---|---|
| Registration | `AddGrpcClient<T>(…)` in the Host only; clients transient, one channel per address |
| Per-call channels | `GrpcChannel.ForAddress(` outside Host registration is forbidden |
| Concurrency | server `MaxStreamsPerConnection` stays 100; client `EnableMultipleHttp2Connections = true` |
| Keep-alive (long streams) | `KeepAlivePingDelay = 60 s`, `KeepAlivePingTimeout = 30 s` |
| Message size | `MaxReceiveMessageSize` explicit (default 4 MB) and `MaxSendMessageSize` set, both sides |
| Retries | `MethodConfig.RetryPolicy` on idempotent RPCs only; `MaxAttempts` 5; `UNAVAILABLE` only |
| Resilience handler | per [standards/resilience.md](standards/resilience.md) §1; never combined with `RetryPolicy` |
| Bytes | `UnsafeByteOperations.UnsafeWrap` / `ByteString.Memory`; no `ToByteArray()` on hot paths |

## 6. Interceptors

Server interceptors are registered once in `AddGrpc(o => o.Interceptors.Add<T>())` as DI singletons
(per-request instantiation is the default and is forbidden); client interceptors are channel-scoped.

| Order | Interceptor | Contract |
|---|---|---|
| 1 | Correlation | metadata `x-correlation-id`; missing → `Guid.CreateVersion7()`; scope `CorrelationId` |
| 2 | Exception boundary | the ONLY `catch (Exception)` of the gRPC layer; logs; rethrows masked `INTERNAL` |
| 3 | Audit (privileged RPCs) | one `Information` event {peer, operator, request_id, reason, outcome} |

Clients forward `x-correlation-id` from the current scope; `traceparent` comes from the instrumentation in
[standards/observability.md](standards/observability.md), never from hand-written metadata.

HARD RULE: every RPC carries `x-correlation-id`; every log line inside the call carries it as a property.

## 7. Unary vs streaming

| Traffic | Shape | Rule |
|---|---|---|
| Request with one answer | unary | default |
| Events fanned out to a client (ticks, order events, health) | server streaming | one stream per topic |
| Continuous two-way traffic (commands in, events out) | bidirectional | replaces hot unary loops |
| Payload ≥ 85,000 B | chunked streaming | LOH avoidance; > 768 KB also tunes `InitialStreamWindowSize` |

- One writer loop per stream (`WriteAsync` on a call stream is not thread-safe), fed by a `Channel<T>`;
  a stream ends with `CompleteAsync()`, never with an exception, and is disposed with `using`.
- A server stream reads from a bounded channel with a declared full mode — feed values `DropOldest`,
  commands and events `Wait` — so a slow consumer can only ever lose feed values.

<!-- IF:dotnet.profile=engine -->
- Hot event delivery is bidirectional streaming, never one unary call per event; the stream reader is part
  of the hot path ([architecture/hot-path.md](architecture/hot-path.md)). Full modes:
  [architecture/engine-pipeline.md](architecture/engine-pipeline.md) §3; capacities:
  [standards/concurrency-and-channels.md](standards/concurrency-and-channels.md).
<!-- /IF -->
<!-- IF:dotnet.profile=service -->
- JSON transcoding (`AddJsonTranscoding()`, `google.api.http`) covers unary and server-streaming RPCs only,
  on an `Http1AndHttp2` + TLS endpoint; the REST contract stays with
  [standards/endpoints-and-validation.md](standards/endpoints-and-validation.md).
<!-- /IF -->

## 8. Transport

| Placement | Transport | Peer identity |
|---|---|---|
| Same host | Unix socket (UDS), HTTP/2, no TLS; mode 0660 in a systemd `RuntimeDirectory=` | OS user/group |
| Other hosts, one trust zone | TLS 1.3 mTLS, private CA, leaf cert ≤ 90 d | certificate → claims |
| Cross zone / internet | TLS 1.3 mTLS + `CallCredentials` bearer token | both |

- Server: `ListenUnixSocket(path, o => o.Protocols = HttpProtocols.Http2)`; client: `SocketsHttpHandler`
  with a `ConnectCallback` that connects a `UnixDomainSocketEndPoint`; address `http://localhost`.
- Socket paths under `/tmp` and `chmod go+w` are forbidden outside Development.
- Privileged RPCs carry `[Authorize("<policy>")]` on the method AND
  `MapGrpcService<T>().RequireAuthorization()`; `CallCredentials` travel over TLS only —
  `UnsafeUseInsecureChannelCallCredentials` is forbidden.

HARD RULE: plaintext TCP (`http://` with `Protocols = Http2` and no `UseHttps`) is forbidden outside
`localhost` development; same-host traffic uses the socket, other hosts use TLS 1.3.

## 9. RPC catalog (mirror of `contracts/proto/`)

| RPC | Kind | Application call | Deadline | Idempotent |
|---|---|---|---|---|
| `SubmitOrder` | unary | `IOrderService.SubmitAsync` | 5 s | yes, by client order id |
| `StreamOrderEvents` | server stream | order event channel reader | none | n/a |

Every RPC in the proto has a row and every row has a proto RPC; a mismatch fails review.

## Anti-patterns

- `GrpcChannel.ForAddress(` outside `Program.cs` registration — one shared channel per address.
- `client.XAsync(request)` without `deadline:` — every call sets one (§4).
- `throw new RpcException(new Status(StatusCode.` for a `RISK_*` / `OMS_*` code — return `accepted=false`.
- `catch (Exception)` inside a `*GrpcService` — the exception interceptor owns it.
- `<Protobuf Include="Protos/` (a copied proto) — reference `contracts/proto/`.
- `double price` / `float quantity` in a `.proto`; an enum without `_UNSPECIFIED = 0`.
- `ListenUnixSocket("/tmp/`; `UnsafeUseInsecureChannelCallCredentials = true`; `http://` between hosts.
- `RequestStream.WriteAsync` from two tasks; `Interceptors.Add<T>()` for a scoped or transient type.

## Sources

- Deadlines and cancellation — https://learn.microsoft.com/en-us/aspnet/core/grpc/deadlines-cancellation
- Performance best practices — https://learn.microsoft.com/en-us/aspnet/core/grpc/performance
- gRPC client factory — https://learn.microsoft.com/en-us/aspnet/core/grpc/clientfactory
- gRPC interceptors — https://learn.microsoft.com/en-us/aspnet/core/grpc/interceptors
- gRPC configuration — https://learn.microsoft.com/en-us/aspnet/core/grpc/configuration
- gRPC authentication and authorization — https://learn.microsoft.com/en-us/aspnet/core/grpc/authn-and-authz
- gRPC over Unix domain sockets — https://learn.microsoft.com/en-us/aspnet/core/grpc/interprocess-uds
- Kestrel endpoints — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/servers/kestrel/endpoints
- gRPC JSON transcoding — https://learn.microsoft.com/en-us/aspnet/core/grpc/json-transcoding
- Protobuf messages for .NET (decimals) — https://learn.microsoft.com/en-us/aspnet/core/grpc/protobuf

See also: [standards/serialization.md](standards/serialization.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/resilience.md](standards/resilience.md) · [standards/logging.md](standards/logging.md) ·
[standards/observability.md](standards/observability.md) ·
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md)
