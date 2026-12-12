# Serialization

How objects become bytes at a boundary: System.Text.Json with source generation and strict options,
MessagePack or protobuf-net for internal binary, the protobuf decimal contract and wire-type versioning.
In-process money and time types: [standards/coding-style.md](standards/coding-style.md).
<!-- IF:dotnet.grpc -->
gRPC transport rules (deadlines, streaming, status codes): [standards/grpc.md](standards/grpc.md).
<!-- /IF -->

## 1. One format per boundary

| Boundary | Format | Library (NuGet, verified 2026-09-28) |
|---|---|---|
| Cold HTTP JSON, config, admin payloads | JSON | `System.Text.Json` (BCL) + `JsonSerializerContext` |
| Service-to-service contract | protobuf / gRPC, `.proto` first | `Google.Protobuf` 3.36.2 |
| Snapshots, replay journal, cache values | MessagePack | `MessagePack` 3.1.10 (source generator) |
| Code-first protobuf, no `.proto` | protobuf | `protobuf-net` 3.4.30, `protobuf-net.Grpc` 1.3.14 |

- Forbidden for new contracts: `BinaryFormatter` (removed from the runtime in .NET 9), `Newtonsoft.Json`,
  `XmlSerializer`, `DataContractSerializer`; a dependency that requires one is wrapped in an adapter.

HARD RULE: a message type crosses a given boundary in exactly one format, recorded in this table's copy
for the repo; MessagePack payloads are not protobuf-compatible and never leave the process family.

## 2. System.Text.Json contract

```csharp
[JsonSourceGenerationOptions(JsonSerializerDefaults.Web, UseStringEnumConverter = true,
    DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull)]
[JsonSerializable(typeof(OrderDto))]
[JsonSerializable(typeof(PagedResponse<OrderDto>))]
internal sealed partial class ApiJsonContext : JsonSerializerContext;
```

- `JsonSerializerDefaults.Web` (HTTP bodies): camelCase, case-insensitive, `AllowReadingFromString`;
  command DTOs add `UnmappedMemberHandling = Disallow`.
- `JsonSerializerOptions.Strict` (.NET 10; internal JSON such as config exports, journal metadata,
  admin RPC): case-sensitive, `AllowDuplicateProperties = false`, `UnmappedMemberHandling = Disallow`,
  `RespectNullableAnnotations`, `RespectRequiredConstructorParameters`.
- One `static readonly JsonSerializerOptions` per purpose (CA1869), e.g. `new(JsonSerializerOptions.Strict)
  { TypeInfoResolver = InternalJsonContext.Default }`; instances are never mutated after first use.

HARD RULE: repo-owned types are serialized through a `JsonSerializerContext` (`[JsonSerializable]`); a
`JsonSerializer.Serialize(obj)` / `Deserialize<T>(json)` call with no `JsonTypeInfo` or context is forbidden.

- One `JsonSerializerContext` per boundary assembly; `JsonSerializerIsReflectionEnabledByDefault=false`
  is set in `Directory.Build.props` for every project marked `IsAotCompatible` and for engine hosts.
- Enums are strings: `JsonStringEnumConverter<TEnum>` (the generic form is the only AOT-safe one) via
  `[JsonConverter]` on the enum type; `[JsonStringEnumMemberName]` renames a member without renaming code;
  an unknown value fails deserialization (400 at the HTTP edge).
- `MaxDepth` stays at the default 64 for untrusted input; `AllowTrailingCommas` and comments stay off.
- Polymorphism only through `[JsonPolymorphic]` + an explicit `[JsonDerivedType]` allow-list; type names
  from the payload are never resolved to CLR types.
- `SerializeAsync(Stream, …)` skips the source-generated fast path; large collections stream as
  `IAsyncEnumerable<T>`, hot writers use `Utf8JsonWriter` over `IBufferWriter<byte>`.

| .NET type | Wire form | Rule |
|---|---|---|
| `decimal` | string in public APIs | `JsonNumberHandling` `WriteAsString \| AllowReadingFromString` |
| `DateTimeOffset` | RFC 3339, `Z` or offset, ≤ 7 fraction digits | `DateTime` in a DTO is forbidden |
| `DateOnly` / `TimeOnly` | `yyyy-MM-dd` / `HH:mm:ss` | calendar values only |
| `TimeSpan` | not used | integer with the unit in the name (`timeoutMs`) |
| identifiers | string (`Guid` v7, ULID, venue id) | never a JSON number |
| `byte[]` | base64 string (default) | > 64 KiB payloads go binary, not JSON |

- Internal (process-family) JSON keeps `decimal` as a number; `double`/`float` never carry money in JSON.

## 3. Internal binary: MessagePack and protobuf-net

```csharp
[MessagePackObject]
public sealed record OrderSnapshot(
    [property: Key(0)] int SchemaVersion,
    [property: Key(1)] string ClientOrderId,
    [property: Key(2)] decimal Quantity,   // reserved: 3 (removed 2026-04, was Price as double)
    [property: Key(4)] long VenueTimestampUnixNs);
```

| Rule | MessagePack 3.x | protobuf-net 3.4.x |
|---|---|---|
| Member identity | `[Key(n)]` integers only | `[ProtoMember(n)]` explicit numbers |
| Resolver | source generator, no contractless resolver | build-time serializers (AOT) |
| Untrusted bytes | `MessagePackSecurity.UntrustedData` | length limits at the transport |
| Forbidden | Typeless API, string keys | `ImplicitFields.AllPublic`, `DynamicType` |
| Buffers | `IBufferWriter<byte>` / `ReadOnlySequence<byte>` | same; no `byte[]` round-trips |

- MessagePack resolvers are generated (`[GeneratedMessagePackResolver]` on a partial class), never
  contractless; protobuf-net uses `protobuf-net.BuildTools` so serializers exist at build time.
- Persisted records (journal, snapshot, cache) carry `SchemaVersion` at key 0; readers switch on it and
  reject versions they do not know with a `Result` failure, never a silent default.
- LZ4 block compression (`MessagePackCompression.Lz4BlockArray`) is on for persisted snapshots and off for
  in-memory hops; the choice is part of the record's contract, not a per-call option.
<!-- IF:dotnet.profile=engine -->
- Buffer ownership and pooling for serializers follow
  [standards/memory-and-allocation.md](standards/memory-and-allocation.md); serialization inside a
  per-event handler is hot-path code ([architecture/hot-path.md](architecture/hot-path.md)).
<!-- /IF -->

## 4. Protobuf contracts and decimal

- `.proto` files live once under `contracts/proto/` and are referenced with `<Protobuf Include="…">`;
  copying a `.proto` into a project folder is forbidden. Package names carry the major (`package orders.v1;`).
- Every enum starts with `<NAME>_UNSPECIFIED = 0`; it is never a valid business value.
- Time crosses as `google.protobuf.Timestamp`, durations as `google.protobuf.Duration`; Unix-epoch
  integers only where a documented existing contract already uses them.

| Money encoding | Proto field | When |
|---|---|---|
| Decimal string (default) | `string price = 1;` invariant culture | new contracts; any non-.NET peer |
| `DecimalValue` (alternative) | `int64 units = 1; sfixed32 nanos = 2;` | see bullet below |
| `double` / `float` | — | never for money or quantity |

- Decimal string: full 28–29 digit `decimal` range; parse with `NumberStyles.AllowLeadingSign | AllowDecimalPoint` and
  `CultureInfo.InvariantCulture`, format with `ToString(CultureInfo.InvariantCulture)`. `NumberStyles.Number` also allows
  group separators: `"1,5"` parses to `15`, a tenfold order. A test pins `"1,5"` to `INVALID_ARGUMENT`.
- `DecimalValue`: `nanos` is 10⁻⁹ of a unit and carries the sign of `units`; range
  ±9 223 372 036 854 775 807.999999999 (9 decimal places). Allowed on a .NET↔.NET link after a measured
  allocation win, or when the peer schema already uses it; the conversion has a round-trip property test
  over the full 9-dp range ([quality/testing.md](quality/testing.md)).

HARD RULE: money and quantity never cross a wire as `double`/`float`; a `decimal` string is parsed and
formatted with `CultureInfo.InvariantCulture` only.

```csharp
public readonly record struct DecimalValue(long Units, int Nanos)   // 1 unit = 10^9 nanos, same sign
{
    private const decimal NanoFactor = 1_000_000_000m;
    public static implicit operator decimal(DecimalValue v) => v.Units + v.Nanos / NanoFactor; // exact
    public static Result<DecimalValue> TryFrom(decimal d)          // lossy input fails, never truncates
    {
        decimal nanos = d % 1m * NanoFactor;
        return nanos == decimal.Truncate(nanos) && d >= long.MinValue && d <= long.MaxValue
            ? Result<DecimalValue>.Success(new(decimal.ToInt64(decimal.Truncate(d)), (int)nanos))
            : Result<DecimalValue>.Failure(Codes.WireDecimalInvalid, "more than 9 decimals or out of range");
    }
}
```

## 5. Versioning of wire types

| Change | JSON | MessagePack / protobuf |
|---|---|---|
| Add an optional field | allowed; readers ignore or default | new key/number; readers default |
| Remove a field | stop writing, keep reading for 1 release | number/key becomes `reserved`, never reused |
| Rename | `[JsonPropertyName]` keeps the wire name | free: the number is the identity |
| Type/unit/meaning change | new name; old kept 1 release | new number; old reserved |
| Required → optional | allowed | allowed |
| Optional → required, enum renumber | forbidden | forbidden |
| Add an enum value | allowed; readers handle unknown by contract | same; `_UNSPECIFIED` stays 0 |

HARD RULE: field numbers and `[Key(n)]` values are append-only and never reused; a removed number is
listed as `reserved` (proto) or as a comment on the contract type (MessagePack) with the removal date.

- Every contract has a golden file per version (`Verify` snapshot of a canonical instance) committed
  under the test project ([quality/testing-integration.md](quality/testing-integration.md)); a PR that
  changes a wire type updates the golden file and the CHANGELOG in the same commit.
- Live HTTP contracts version by URL prefix (`{{API_VERSION_PREFIX}}`), proto contracts by package
  (`v1`, `v2`), persisted binary records by `SchemaVersion`; a reader supports the current and the
  previous version at minimum.

## Anti-patterns

- `JsonSerializer.Serialize(` / `Deserialize<` without a `JsonTypeInfo`/context argument.
- `new JsonSerializerOptions(` inside a method body — CA1869; one `static readonly` instance.
- `new JsonStringEnumConverter()` (non-generic, reflection) — `JsonStringEnumConverter<T>`.
- `double Price` / `float` in a `.proto` or DTO; `decimal.Parse(` / `.ToString()` on a wire value without
  `CultureInfo.InvariantCulture`; `DecimalValue` without `sfixed32 nanos`.
- `implicit operator DecimalValue(decimal` — truncates past 9 dp silently; use `DecimalValue.TryFrom`.
- `[Key("` string keys, `ContractlessStandardResolver`, `TypelessContractlessStandardResolver`,
  `MessagePackSerializer.Typeless`; `ImplicitFields.AllPublic` in protobuf-net contracts.
- `BinaryFormatter`, `[Serializable]` for a wire type, `TypeNameHandling.` other than `None`.
- `DateTime ` or `TimeSpan ` properties on a DTO record.
- Reusing a `reserved` number; renumbering existing `[Key(` / `[ProtoMember(` values.
- `[JsonPolymorphic]` without `[JsonDerivedType]`; `$type` accepted from untrusted input.
- A `.proto` copied into `src/**` instead of `<Protobuf Include="../../contracts/proto/…">`.

## Sources

- System.Text.Json source generation —
  https://learn.microsoft.com/en-us/dotnet/standard/serialization/system-text-json/source-generation
- System.Text.Json: instantiate options, Web defaults —
  https://learn.microsoft.com/en-us/dotnet/standard/serialization/system-text-json/configure-options
- System.Text.Json: property names and enums as strings —
  https://learn.microsoft.com/en-us/dotnet/standard/serialization/system-text-json/customize-properties
- System.Text.Json: numbers in quotes —
  https://learn.microsoft.com/en-us/dotnet/standard/serialization/system-text-json/invalid-json
- System.Text.Json DateTime/DateTimeOffset support —
  https://learn.microsoft.com/en-us/dotnet/standard/datetime/system-text-json-support
- What's new in .NET libraries for .NET 10 (`Strict`, duplicate properties) —
  https://learn.microsoft.com/en-us/dotnet/core/whats-new/dotnet-10/libraries
- Protobuf messages for .NET (Decimals) — https://learn.microsoft.com/en-us/aspnet/core/grpc/protobuf
- MessagePack-CSharp — https://github.com/MessagePack-CSharp/MessagePack-CSharp
- protobuf-net — https://github.com/protobuf-net/protobuf-net
- System.Decimal struct — https://learn.microsoft.com/en-us/dotnet/api/system.decimal

See also: [standards/coding-style.md](standards/coding-style.md) ·
[standards/error-handling.md](standards/error-handling.md) · [quality/testing.md](quality/testing.md) ·
[quality/testing-integration.md](quality/testing-integration.md)
