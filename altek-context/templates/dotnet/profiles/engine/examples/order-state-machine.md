# Order state machine — reference implementation

Copy-ready order machine — enums, transition table, `Order` and its gate, idempotent OMS submit, tests. Code,
not rules: [domain/order-lifecycle.md](domain/order-lifecycle.md) owns statuses, rows, fill checks and codes,
[standards/state-machines-and-results.md](standards/state-machines-and-results.md) the gate contract; a row
changes in the lifecycle doc, `OrderTransitions` and `s_expected` in one PR. `Result`, `Edge<T>`, `EdgeKind`,
`ClientOrderId`, `OrderRequest`, `Codes.Oms*`, `IRiskRule`, `RiskContext` come from their owners unchanged.

## 1. Domain

```csharp
// src/{{ROOT_NAMESPACE}}.Domain/Orders/OrderEnums.cs — status values fixed by domain/order-lifecycle.md §2
namespace {{ROOT_NAMESPACE}}.Domain.Orders;

public enum OrderStatus : byte
{
    PendingNew = 0, New = 1, PartiallyFilled = 2, Filled = 3, PendingCancel = 4,
    Canceled = 5, Rejected = 6, Expired = 7, Unknown = 8,
}
public enum OrderTrigger : byte                // a fact or a decision; its data picks the variant
{
    Acknowledged = 0, Refused = 1, OutcomeUnknown = 2, PartialFill = 3, FinalFill = 4, CancelAccepted = 5,
    CancelConfirmed = 6, CancelRefusedWithFills = 7, CancelRefusedAfterAck = 8, CancelRefusedBeforeAck = 9,
    VenueExpired = 10, SessionLost = 11, ReportedWorking = 12, ReportedPartial = 13,
}
```

```csharp
// src/{{ROOT_NAMESPACE}}.Domain/Orders/OrderTransitions.cs — the rows and Ignore rows of order-lifecycle §2
using static {{ROOT_NAMESPACE}}.Domain.Orders.OrderStatus;
using static {{ROOT_NAMESPACE}}.Domain.Orders.OrderTrigger;
using static {{ROOT_NAMESPACE}}.Domain.StateMachines.EdgeKind;

namespace {{ROOT_NAMESPACE}}.Domain.Orders;

public static class OrderTransitions                         // the only place a pair is decided
{
    public static readonly FrozenDictionary<(OrderStatus From, OrderTrigger On), Edge<OrderStatus>> Table =
        Build([
            ([PendingNew], Acknowledged, New, Apply),
            ([PendingNew, Unknown], Refused, Rejected, Apply),              // BROKER_*: known not accepted
            ([PendingNew], OutcomeUnknown, Unknown, Apply),                 // a timeout is never a reject
            ([PendingNew, New, PartiallyFilled], PartialFill, PartiallyFilled, Apply),
            ([PendingCancel], PartialFill, PendingCancel, Apply),           // quantities update
            ([Unknown], PartialFill, Unknown, Apply),                       // recovered fill, report pending
            ([PendingNew, New, PartiallyFilled, PendingCancel, Unknown, Filled], FinalFill, Filled, Apply),
            ([PendingNew, New, PartiallyFilled], CancelAccepted, PendingCancel, Apply),
            ([PendingNew, New, PartiallyFilled, PendingCancel, Unknown], CancelConfirmed, Canceled, Apply),
            ([PendingCancel], CancelRefusedWithFills, PartiallyFilled, Apply),
            ([PendingCancel], CancelRefusedAfterAck, New, Apply),
            ([PendingCancel], CancelRefusedBeforeAck, PendingNew, Apply),
            ([PendingNew, New, PartiallyFilled, PendingCancel, Unknown], VenueExpired, Expired, Apply),
            ([PendingNew, New, PartiallyFilled, PendingCancel], SessionLost, Unknown, Apply),
            ([Unknown], ReportedWorking, New, Apply), ([Unknown], ReportedPartial, PartiallyFilled, Apply),
            ([Unknown], SessionLost, default, Ignore),                     // Unknown exits only by a venue fact
            ([New, PartiallyFilled, PendingCancel, Filled], Acknowledged, default, Ignore),   // late acks
            ([Canceled, Expired, Unknown], Acknowledged, default, Ignore),
            ([Filled], CancelRefusedWithFills, default, Ignore),            // a cancel racing the final fill
        ]);

    private static FrozenDictionary<(OrderStatus, OrderTrigger), Edge<OrderStatus>> Build(
        (OrderStatus[] From, OrderTrigger On, OrderStatus To, EdgeKind Kind)[] rows) =>
        rows.SelectMany(r => r.From, (r, from) => KeyValuePair.Create((from, r.On),   // once, at type init
            new Edge<OrderStatus>(r.Kind == Ignore ? from : r.To, r.Kind))).ToFrozenDictionary();
}
```

```csharp
// src/{{ROOT_NAMESPACE}}.Domain/Orders/OrderMessages.cs — OrderCause = the gate's Cause + fact fields
namespace {{ROOT_NAMESPACE}}.Domain.Orders;

public readonly record struct OrderCause(long Seq, DateTimeOffset Ts, string? VenueOrderId = null,
    string ExecId = "", decimal LastQty = 0m, decimal LastPx = 0m, decimal CumQty = 0m, string? Code = null);
public readonly record struct OrderSnapshot(long OrderId, ClientOrderId ClientOrderId, OrderStatus Status,
    decimal Quantity, decimal CumQty, decimal CumNotional, string? VenueOrderId, string? RejectCode, int Version);
public readonly record struct OrderTransitioned(OrderSnapshot Snapshot, OrderStatus? From,
    OrderTrigger? On, string? Code, long CauseSeq, DateTimeOffset Ts);   // From, On: null on creation
```

```csharp
// src/{{ROOT_NAMESPACE}}.Domain/Orders/Order.cs
namespace {{ROOT_NAMESPACE}}.Domain.Orders;

public sealed class Order(long orderId, OrderRequest request, OrderStatus created, string? rejectCode)
{
    private static readonly Result s_invalid = Result.Failure(Codes.OmsInvalidTransition, "no table row");
    private static readonly Result s_fillInvalid = Result.Failure(Codes.OmsFillInvalid, "LastQty <= 0");
    private static readonly Result s_fillGap = Result.Failure(Codes.OmsFillGap, "CumQty != local + LastQty");
    private static readonly Result s_overfill = Result.Failure(Codes.OmsOverfill, "CumQty > Quantity");

    private readonly HashSet<string> _execIds = new(StringComparer.Ordinal);   // journaled with the order

    public long OrderId { get; } = orderId;
    public OrderRequest Request { get; } = request;
    public OrderStatus Status { get; private set; } = created;                // PendingNew or Rejected
    public decimal CumQty { get; private set; }
    public decimal CumNotional { get; private set; }
    public string? VenueOrderId { get; private set; }
    public string? RejectCode { get; private set; } = rejectCode;             // RISK_* or BROKER_*
    public int Version { get; private set; }

    public Result TryTransition(OrderTrigger on, in OrderCause cause, out OrderTransitioned? applied)
    {
        applied = null;
        bool fill = on is OrderTrigger.PartialFill or OrderTrigger.FinalFill;
        if (fill && _execIds.Contains(cause.ExecId))
        {
            return Result.Success();                              // a repeated ExecId: no change, no event
        }
        if (fill && (cause.LastQty <= 0m || cause.CumQty != CumQty + cause.LastQty))
        {
            return cause.LastQty <= 0m ? s_fillInvalid : s_fillGap;   // not applied; the order reconciles
        }
        if (!OrderTransitions.Table.TryGetValue((Status, on), out Edge<OrderStatus> edge))
        {
            return s_invalid;                                     // unchanged; the owner logs it
        }
        VenueOrderId ??= cause.VenueOrderId;                      // a late ack (Ignore) stores the id only
        if (edge.Kind == EdgeKind.Ignore)
        {
            return Result.Success();
        }
        OrderStatus from = Status;
        if (fill)
        {
            (CumQty, CumNotional) = (cause.CumQty, CumNotional + cause.LastQty * cause.LastPx);
            _execIds.Add(cause.ExecId);
        }
        RejectCode = on == OrderTrigger.Refused ? cause.Code : RejectCode;
        (Status, Version) = (edge.To, Version + 1);
        applied = new OrderTransitioned(ToSnapshot(), from, on, cause.Code, cause.Seq, cause.Ts);
        return CumQty > Request.Quantity ? s_overfill : Result.Success();      // overfill: applied, flagged
    }

    public OrderSnapshot ToSnapshot() => new(OrderId, Request.ClientOrderId, Status, Request.Quantity, CumQty,
        CumNotional, VenueOrderId, RejectCode, Version);
}
```

## 2. OMS owner

```csharp
// src/{{ROOT_NAMESPACE}}.Application/Orders/HotPath/OrderBook.cs — Apply and Cancel follow the table below
namespace {{ROOT_NAMESPACE}}.Application.Orders.HotPath;

internal sealed class OrderBook(IRiskRule[] rules, RiskContext risk, int capacity)  // OMS stage thread only
{
    private static readonly Result s_conflict = Result.Failure(Codes.OmsClientIdConflict, "other fields");
    private readonly Dictionary<ClientOrderId, Order> _orders = new(capacity);            // the id table
    private long _lastOrderId;                                                 // restored from the snapshot

    [HotPath]
    public Result Submit(in OrderRequest request, long seq, out OrderSnapshot stored,
        out OrderTransitioned? created)
    {
        created = null;
        if (_orders.TryGetValue(request.ClientOrderId, out Order? known))      // never a second submit
        {
            stored = known.ToSnapshot();
            return (request with { Ts = known.Request.Ts }) == known.Request ? Result.Success() : s_conflict;
        }
        Result verdict = Result.Success();
        for (int i = 0; i < rules.Length && verdict.IsSuccess; i++)           // catalog order; first reject
        {
            verdict = rules[i].Evaluate(in request, risk);
        }
        var order = new Order(++_lastOrderId, request,
            verdict.IsSuccess ? OrderStatus.PendingNew : OrderStatus.Rejected, verdict.Code);
        _orders.Add(request.ClientOrderId, order);  // rejected ids stay; accepted: commit risk counters here
        stored = order.ToSnapshot();
        created = new OrderTransitioned(stored, From: null, On: null, verdict.Code, seq, request.Ts);
        return verdict;
    }
}
```

| Fact ([domain/execution-adapters.md](domain/execution-adapters.md) §3) | Trigger passed to `order.TryTransition` |
|---|---|
| `Acknowledged` · `Rejected` or a not-sent `SubmitAsync` failure · `AckOverdue` | `Acknowledged` · `Refused` · `OutcomeUnknown` |
| `Filled` · `Expired` · `SessionChanged` away from `Live` (per working order) | `PartialFill` while the venue `CumQty` < `Quantity`, else `FinalFill` · `VenueExpired` · `SessionLost` |
| `Cancelled` (also venue-initiated) · `CancelRejected` | `CancelConfirmed` · `CancelRefusedWithFills` if `CumQty` > 0, else `…AfterAck` once acked, else `…BeforeAck` |
| `StatusReport` for an `Unknown` order, after its recovered fills | working: `ReportedWorking` (`CumQty` = 0) or `ReportedPartial`; canceled · rejected or `BROKER_ORDER_NOT_FOUND` · expired: `CancelConfirmed` · `Refused` · `VenueExpired` |

The stage loop journals `created`, then calls `IExecutionPort.SubmitAsync` for a `PendingNew` only. `Apply`
maps each fact by the table, holds the machine's one `.TryTransition(` call and logs failures (state-machines
§5); an `OMS_OVERFILL` still sets `applied`: publish it, log `Critical`, trip the kill switch (pre-trade-risk
§5). `Cancel` answers order-lifecycle §6 from the status, else calls the same gate with `CancelAccepted`.

## 3. Tests

```csharp
// tests/{{ROOT_NAMESPACE}}.Domain.Tests/Orders/OrderTests.cs — plus the three `using static` lines of §1
public sealed class OrderTests
{
    private static readonly OrderRequest s_request = new OrderRequestBuilder().WithQuantity(10m).Build();
    private static readonly OrderCause s_fill = new(1, DateTimeOffset.UnixEpoch, "v-1", "x-1", 1m, 100m, 1m);

    // Typed from order-lifecycle §2–§3, one per pair, never read from code; also the SampleModelBased model.
    private static readonly Dictionary<(OrderStatus, OrderTrigger), Edge<OrderStatus>> s_expected = new()
    {
        [(PendingNew, Acknowledged)] = A(New), [(PendingNew, Refused)] = A(Rejected),
        [(Unknown, Refused)] = A(Rejected), [(PendingNew, OutcomeUnknown)] = A(Unknown),
        [(PendingNew, PartialFill)] = A(PartiallyFilled), [(New, PartialFill)] = A(PartiallyFilled),
        [(PartiallyFilled, PartialFill)] = A(PartiallyFilled),
        [(PendingCancel, PartialFill)] = A(PendingCancel), [(Unknown, PartialFill)] = A(Unknown),
        [(PendingNew, FinalFill)] = A(Filled), [(New, FinalFill)] = A(Filled),
        [(PartiallyFilled, FinalFill)] = A(Filled), [(PendingCancel, FinalFill)] = A(Filled),
        [(Unknown, FinalFill)] = A(Filled), [(Filled, FinalFill)] = A(Filled),
        [(PendingNew, CancelAccepted)] = A(PendingCancel), [(New, CancelAccepted)] = A(PendingCancel),
        [(PartiallyFilled, CancelAccepted)] = A(PendingCancel), [(PendingNew, CancelConfirmed)] = A(Canceled),
        [(New, CancelConfirmed)] = A(Canceled), [(PartiallyFilled, CancelConfirmed)] = A(Canceled),
        [(PendingCancel, CancelConfirmed)] = A(Canceled), [(Unknown, CancelConfirmed)] = A(Canceled),
        [(PendingCancel, CancelRefusedWithFills)] = A(PartiallyFilled),
        [(PendingCancel, CancelRefusedAfterAck)] = A(New),
        [(PendingCancel, CancelRefusedBeforeAck)] = A(PendingNew), [(PendingNew, VenueExpired)] = A(Expired),
        [(New, VenueExpired)] = A(Expired), [(PartiallyFilled, VenueExpired)] = A(Expired),
        [(PendingCancel, VenueExpired)] = A(Expired), [(Unknown, VenueExpired)] = A(Expired),
        [(PendingNew, SessionLost)] = A(Unknown), [(New, SessionLost)] = A(Unknown),
        [(PartiallyFilled, SessionLost)] = A(Unknown), [(PendingCancel, SessionLost)] = A(Unknown),
        [(Unknown, ReportedWorking)] = A(New), [(Unknown, ReportedPartial)] = A(PartiallyFilled),
        [(Unknown, SessionLost)] = I(Unknown), [(New, Acknowledged)] = I(New),
        [(PartiallyFilled, Acknowledged)] = I(PartiallyFilled),
        [(PendingCancel, Acknowledged)] = I(PendingCancel), [(Filled, Acknowledged)] = I(Filled),
        [(Canceled, Acknowledged)] = I(Canceled), [(Expired, Acknowledged)] = I(Expired),
        [(Unknown, Acknowledged)] = I(Unknown), [(Filled, CancelRefusedWithFills)] = I(Filled),
    };

    // Every (status, trigger) pair: a new enum member fails as invalid until s_expected classifies it.
    public static IEnumerable<(OrderStatus, OrderTrigger, string?, OrderStatus, bool)> Pairs =>
        from s in Enum.GetValues<OrderStatus>() from t in Enum.GetValues<OrderTrigger>()
        let e = s_expected.GetValueOrDefault((s, t))
        select (s, t, e.Kind == 0 ? Codes.OmsInvalidTransition : null,
            e.Kind == 0 ? s : e.To, e.Kind == Apply);

    [Theory, MemberData(nameof(Pairs))]
    public void TryTransition_EveryPair_DoesWhatTheLifecycleSays(
        OrderStatus from, OrderTrigger on, string? code, OrderStatus to, bool emits)
    {
        var order = new Order(1, s_request, from, rejectCode: null);

        Result result = order.TryTransition(on, in s_fill, out OrderTransitioned? applied);

        (result.Code, order.Status, applied.HasValue).Should().Be((code, to, emits));
    }

    [Theory]                                                   // x-0 filled 4 of 10 before any ack
    [InlineData("x-1", 6, 10, FinalFill, null, Filled)]
    [InlineData("x-0", 4, 4, PartialFill, null, PartiallyFilled)]                  // repeated ExecId
    [InlineData("x-2", 2, 7, PartialFill, Codes.OmsFillGap, PartiallyFilled)]      // 4 + 2 is not 7
    [InlineData("x-3", 0, 4, PartialFill, Codes.OmsFillInvalid, PartiallyFilled)]
    [InlineData("x-4", 8, 12, FinalFill, Codes.OmsOverfill, Filled)]               // applied, then flagged
    public void TryTransition_FillAfterAFillBeforeTheAck_RunsTheFillChecks(
        string execId, int lastQty, int cumQty, OrderTrigger on, string? code, OrderStatus status)
    {
        var order = new Order(1, s_request, PendingNew, rejectCode: null);
        order.TryTransition(PartialFill, s_fill with { ExecId = "x-0", LastQty = 4m, CumQty = 4m }, out _)
            .IsSuccess.Should().BeTrue();
        OrderCause fill = s_fill with { ExecId = execId, LastQty = lastQty, CumQty = cumQty };

        Result result = order.TryTransition(on, in fill, out _);

        (result.Code, order.Status).Should().Be((code, status));
    }

    private static Edge<OrderStatus> A(OrderStatus to) => new(to, Apply);
    private static Edge<OrderStatus> I(OrderStatus same) => new(same, Ignore);
}
```

```csharp
// tests/{{ROOT_NAMESPACE}}.Application.Tests/Orders/HotPath/OrderBookTests.cs
public sealed class OrderBookTests
{
    private readonly IRiskRule _rule = Substitute.For<IRiskRule>();
    private readonly OrderRequest _buy = new OrderRequestBuilder().WithQuantity(10m).Build();
    private readonly OrderBook _book;
    private readonly OrderSnapshot _first;

    public OrderBookTests()                                             // shared Arrange: the first request
    {
        _rule.Evaluate(Arg.Any<OrderRequest>(), Arg.Any<RiskContext>()).Returns(Result.Success());
        _book = new OrderBook([_rule], new RiskContextBuilder().Build(), capacity: 16);
        _book.Submit(in _buy, seq: 1, out _first, out _).IsSuccess.Should().BeTrue();
    }

    [Fact]
    public void Submit_DuplicateClientOrderId_ReturnsStoredSnapshotAndNothingToSubmit()
    {
        Result result = _book.Submit(in _buy, seq: 2, out OrderSnapshot again, out OrderTransitioned? created);

        (result.IsSuccess, again, created.HasValue).Should().Be((true, _first, false));
        _rule.Received(1).Evaluate(Arg.Any<OrderRequest>(), Arg.Any<RiskContext>());   // the chain ran once
    }

    [Fact]
    public void Submit_SameIdOtherFields_FailsWithClientIdConflict()
    {
        Result result = _book.Submit(_buy with { Quantity = 20m }, seq: 2, out _,
            out OrderTransitioned? created);

        (result.Code, created.HasValue).Should().Be((Codes.OmsClientIdConflict, false));
    }
}
```

## Anti-patterns

- `order.TryTransition(` outside `OrderBook.Apply`, or its `Result` dropped — one call site, logged.
- `s_expected` filled from `OrderTransitions.Table` or by a loop — type every pair.
- `CumQty = evt.CumQty` in the owner — the gate applies a fill after the `ExecId` and gap checks.
- `request == known.Request` — compare with `Ts` excluded; a retry carries a new ingress stamp.

## Sources

- FrozenDictionary — https://learn.microsoft.com/en-us/dotnet/api/system.collections.frozen.frozendictionary · Records (value equality, `with`) — https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/types/records
- xUnit.net v3, what's new (tuple data rows) — https://xunit.net/docs/getting-started/v3/whats-new · Stripe, Idempotent requests — https://docs.stripe.com/api/idempotent_requests

See also: [domain/order-lifecycle.md](domain/order-lifecycle.md) ·
[domain/pre-trade-risk.md](domain/pre-trade-risk.md) · [quality/testing.md](quality/testing.md)
